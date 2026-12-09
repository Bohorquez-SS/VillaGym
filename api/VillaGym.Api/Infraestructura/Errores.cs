using Microsoft.AspNetCore.Diagnostics;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;

namespace VillaGym.Api.Infraestructura;

/// <summary>
/// Una regla de negocio no se cumple: la API responde con el código HTTP indicado
/// y el mensaje en español, listo para mostrar al usuario.
/// </summary>
public class ReglaException : Exception
{
    public int Estado { get; }
    /// <summary>Código opcional para que la app reaccione (p. ej. «acceso_restringido»).</summary>
    public string? Codigo { get; }
    public ReglaException(string mensaje, int estado = StatusCodes.Status400BadRequest, string? codigo = null) : base(mensaje)
    {
        Estado = estado;
        Codigo = codigo;
    }

    public static ReglaException NoEncontrado(string que) => new($"{que} no existe.", StatusCodes.Status404NotFound);
    public static ReglaException Conflicto(string mensaje) => new(mensaje, StatusCodes.Status409Conflict);
}

/// <summary>Cuerpo de todas las respuestas de error de la API.</summary>
public record RespuestaError(
    string Mensaje,
    [property: System.Text.Json.Serialization.JsonIgnore(Condition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull)] string? Codigo = null,
    [property: System.Text.Json.Serialization.JsonIgnore(Condition = System.Text.Json.Serialization.JsonIgnoreCondition.WhenWritingNull)] Dictionary<string, string[]>? Errores = null);

/// <summary>
/// Traduce los errores de las restricciones de SQL Server a mensajes para el usuario.
/// La regla la aplica la base de datos y la API solo explica qué pasó.
/// </summary>
public static class ErroresBd
{
    // (texto que aparece en el error de SQL Server, mensaje, ¿es un conflicto 409?)
    private static readonly (string Clave, string Mensaje, bool Conflicto)[] Mensajes =
    {
        ("chk_numero_entrada", "El socio ya registró sus 3 entradas permitidas hoy.", true),
        ("uq_usuario_dia_entrada", "Esa entrada ya fue registrada. Inténtalo de nuevo.", true),
        ("chk_asistencia_fecha", "La fecha de la entrada no coincide con su hora.", false),
        ("uq_una_jornada_abierta", "Este empleado ya tiene una jornada abierta. Registra su salida primero.", true),
        ("chk_salida_posterior", "La salida debe ser posterior a la entrada.", false),
        ("chk_salida_registrada", "La salida debe indicar quién la registró.", false),
        ("chk_puntuacion", "La puntuación debe estar entre 1 y 5.", false),
        ("chk_comentario", "El comentario no puede estar vacío.", false),
        ("chk_archivo_tipo", "Solo se permiten archivos JPG, PNG o PDF.", false),
        ("chk_archivo_tamano", "El archivo supera los 5 MB.", false),
        ("chk_archivo_categoria", "Categoría de archivo no válida.", false),
        ("uq_usuario_codigo", "Ya existe un socio con ese código.", true),
        ("uq_usuario_foto", "Esa foto ya pertenece a otro socio.", true),
        ("uq_personal_codigo", "Ya existe un empleado con ese código.", true),
        ("uq_personal_foto", "Esa foto ya pertenece a otro empleado.", true),
        ("uq_reporte_codigo", "Ya existe un reporte con ese código.", true),
        ("chk_reporte_cierre", "Un reporte cerrado debe tener fecha de cierre (y uno abierto no).", false),
        ("chk_reporte_fechas", "La fecha de cierre no puede ser anterior a la del reporte.", false),
        ("chk_reporte_prioridad", "Prioridad no válida.", false),
        ("chk_reporte_estado", "Estado del reporte no válido.", false),
        ("chk_usuario_estado", "Estado no válido.", false),
        ("chk_personal_estado", "Estado no válido.", false),
        ("chk_personal_sueldo", "El sueldo no puede ser negativo.", false),
        ("chk_mov_anulacion", "Para anular escribe el motivo (al menos 5 letras).", false),
        ("no se borran", "Los movimientos de caja no se borran: anúlalos indicando el motivo.", true),
        ("no se modifican", "Los movimientos de caja no se modifican: anula el movimiento y registra uno nuevo.", true),
        ("ya fue anulado", "Ese movimiento ya fue anulado.", true),
        ("uq_sueldo_mes", "El sueldo de ese mes ya fue pagado a este empleado.", true),
        ("uq_mov_inscripcion", "Ese pago de mensualidad ya está en el libro de caja.", true),
        ("chk_mov_monto", "El monto debe ser mayor a 0.", false),
        ("chk_mov_categoria", "La categoría no corresponde al tipo de movimiento.", false),
        ("chk_mov_concepto", "Escribe el concepto del movimiento.", false),
        ("chk_mov_metodo", "Método de pago no válido.", false),
        ("chk_mov_sueldo", "Un sueldo debe indicar el empleado y el mes.", false),
        ("chk_mov_mensualidad", "Un ingreso de mensualidad debe estar ligado a su pago.", false),
        ("chk_inscripcion_meses", "Se pueden pagar de 1 a 24 meses.", false),
        ("chk_inscripcion_monto", "El monto no puede ser negativo.", false),
        ("chk_inscripcion_fechas", "La fecha de fin no puede ser anterior a la de inicio.", false),
        ("uq_admin_usuario", "Ya existe una cuenta con ese usuario.", true),
        ("uq_admin_email", "Ya existe una cuenta con ese correo.", true),
        ("chk_admin_email", "El correo no es válido.", false),
        ("chk_admin_rol", "Rol no válido.", false),
        ("chk_admin_intentos", "Número de intentos no válido.", false),
        ("al menos un administrador", "Debe quedar al menos un administrador activo.", true),
        ("al menos un plan", "Debe quedar al menos un plan activo.", true),
        ("uq_plan_nombre", "Ya existe un plan con ese nombre.", true),
        ("chk_plan_meses", "Un plan cubre de 1 a 24 meses.", false),
        ("chk_plan_precio", "El precio debe ser mayor a 0.", false),
        ("chk_plan_nombre", "Escribe el nombre del plan.", false),
        ("uq_categoria_nombre", "Ya existe una categoría con ese nombre.", true),
        ("uq_aspecto_nombre", "Ya existe un aspecto con ese nombre.", true),
        ("uq_csocio_usuario", "Este socio ya tiene una cuenta de la app.", true),
        ("uq_cinst_personal", "Este empleado ya tiene una cuenta de instructor.", true),
        ("uq_cinst_usuario", "Ya existe un instructor con ese usuario.", true),
        ("chk_cinst_usuario", "El usuario debe tener al menos 3 caracteres.", false),
        ("chk_medicion_peso", "El peso debe estar entre 20 y 350 kg.", false),
        ("chk_medicion_talla", "La talla debe estar entre 100 y 250 cm.", false),
        ("chk_medicion_grasa", "El porcentaje de grasa debe estar entre 2 y 70 %.", false),
        ("chk_medicion_medidas", "Alguna medida está fuera de rango. Revisa los centímetros.", false),
        ("uq_rutina_activa", "El socio ya tiene una rutina activa.", true),
        ("uq_rutina_dia_orden", "Hay dos ejercicios con el mismo orden en un día.", false),
        ("chk_rejercicio_series", "Las series deben ser de 1 a 20.", false),
        ("chk_rejercicio_peso", "El peso del ejercicio debe estar entre 0 y 500 kg.", false),
        ("chk_rejercicio_desc", "El descanso debe ser de 0 a 900 segundos.", false),
        ("uq_rcompletada", "Ya marcaste ese día de la rutina como completado hoy.", true),
        ("uq_meta_activa", "Ya tienes una meta activa de ese tipo.", true),
        ("uq_calif_socio_coach_mes", "Ya calificaste a ese coach este mes; vuelve a intentarlo para corregirla.", true),
        ("chk_calif_puntuacion", "La calificación va de 1 a 5 estrellas.", false),
        ("chk_sug_mensaje", "La sugerencia debe tener al menos 10 letras.", false),
        ("chk_sug_categoria", "Categoría no válida.", false),
        ("uq_sug_reporte", "Ese reporte ya está ligado a otra sugerencia.", true),
        ("chk_meta_valores", "La meta debe ser distinta de tu valor actual.", false),
    };

    /// <summary>Busca el error de SQL Server dentro de la excepción (EF lo envuelve).</summary>
    public static SqlException? Sql(Exception ex)
    {
        for (var e = ex; e is not null; e = e.InnerException)
            if (e is SqlException s) return s;
        return null;
    }

    public static bool EsErrorDeBd(Exception ex) => ex is DbUpdateException || Sql(ex) is not null;

    /// <summary>¿El error es la restricción indicada? (p. ej. para reintentar un código repetido)</summary>
    public static bool Es(Exception ex, string restriccion) =>
        Sql(ex)?.Message.Contains(restriccion, StringComparison.OrdinalIgnoreCase) == true;

    /// <summary>
    /// Estado HTTP y mensaje para el usuario. Las restricciones conocidas se explican
    /// con su regla; el resto lleva un código y el detalle técnico queda solo en el log.
    /// </summary>
    public static (int Estado, RespuestaError Respuesta) Traducir(Exception ex, ILogger log)
    {
        var sql = Sql(ex);
        if (sql is not null)
            foreach (var (clave, mensaje, conflicto) in Mensajes)
                if (sql.Message.Contains(clave, StringComparison.OrdinalIgnoreCase))
                    return (conflicto ? StatusCodes.Status409Conflict : StatusCodes.Status400BadRequest, new RespuestaError(mensaje));

        var codigo = Guid.NewGuid().ToString("N")[..6].ToUpperInvariant();
        log.LogError(ex, "Error {Codigo} (SQL {Numero})", codigo, sql?.Number);

        var (estado, texto) = sql?.Number switch
        {
            2627 or 2601 => (StatusCodes.Status409Conflict, "Ya existe un registro con esos datos."),
            547 => (StatusCodes.Status400BadRequest, "Los datos no cumplen una regla de la base de datos."),
            -2 => (StatusCodes.Status503ServiceUnavailable, "La base de datos tardó demasiado en responder. Inténtalo de nuevo."),
            -1 or 2 or 53 or 4060 or 18456 => (StatusCodes.Status503ServiceUnavailable, "No hay conexión con la base de datos."),
            _ => (StatusCodes.Status500InternalServerError, "Ocurrió un error inesperado."),
        };
        return (estado, new RespuestaError($"{texto} (código {codigo})", codigo));
    }
}

/// <summary>
/// Convierte cualquier excepción en una respuesta JSON { mensaje, codigo }.
/// Así la app siempre recibe un texto claro en español.
/// </summary>
public class ManejadorErrores : IExceptionHandler
{
    private readonly ILogger<ManejadorErrores> _log;
    public ManejadorErrores(ILogger<ManejadorErrores> log) => _log = log;

    public async ValueTask<bool> TryHandleAsync(HttpContext ctx, Exception ex, CancellationToken ct)
    {
        int estado;
        RespuestaError cuerpo;
        if (ex is ReglaException regla)
        {
            estado = regla.Estado;
            cuerpo = new RespuestaError(regla.Message, regla.Codigo);
        }
        else if (ex is BadHttpRequestException bad)
        {
            estado = bad.StatusCode;
            cuerpo = new RespuestaError(bad.StatusCode == 413 ? "El archivo es demasiado grande." : "La petición no es válida.");
        }
        else
        {
            (estado, cuerpo) = ErroresBd.Traducir(ex, _log);
        }

        ctx.Response.StatusCode = estado;
        await ctx.Response.WriteAsJsonAsync(cuerpo, ct);
        return true;
    }
}
