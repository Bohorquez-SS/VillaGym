using Microsoft.AspNetCore.Mvc.Filters;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;

namespace VillaGym.Api.Servicios;

/// <summary>
/// Estado de la app del socio según su mensualidad:
/// - al_dia / por_vencer (vence en 7 días o menos): app completa.
/// - gracia: venció hace poco; la app sigue completa los días de gracia configurados.
/// - restringido / sin_plan: solo mensualidad, pagos, carnet e historial de medidas.
/// </summary>
public record EstadoAcceso(
    string Estado,
    bool Completo,
    DateOnly? Vence,
    int? DiasParaVencer,       // negativo si ya venció
    int DiasGracia,
    DateOnly? FinGracia,
    int? DiasGraciaRestantes,  // solo en gracia: días que quedan con la app completa
    string Mensaje);

public class AccesoSocioService
{
    public const string ClaveDiasGracia = "dias_gracia";
    public const int DiasGraciaPorDefecto = 5;
    public const int DiasAviso = 7;

    private readonly VillaGymContext _db;
    public AccesoSocioService(VillaGymContext db) => _db = db;

    /// <summary>Días de gracia configurados por el administrador (0 a 30).</summary>
    public async Task<int> DiasGraciaAsync()
    {
        var valor = await _db.Configuracion.AsNoTracking()
            .Where(c => c.Clave == ClaveDiasGracia).Select(c => c.Valor).FirstOrDefaultAsync();
        return int.TryParse(valor, out var d) && d is >= 0 and <= 30 ? d : DiasGraciaPorDefecto;
    }

    public async Task<EstadoAcceso> EstadoAsync(int usuarioId)
    {
        var vence = await _db.Inscripciones.Where(i => i.UsuarioId == usuarioId).MaxAsync(i => (DateOnly?)i.FechaFin);
        return Calcular(vence, await DiasGraciaAsync(), Reloj.Hoy);
    }

    /// <summary>Regla pura (sin base de datos), para poder razonarla y probarla.</summary>
    public static EstadoAcceso Calcular(DateOnly? vence, int diasGracia, DateOnly hoy)
    {
        if (vence is null)
            return new("sin_plan", false, null, null, diasGracia, null, null,
                "Aún no tienes un plan activo. Inscríbete en recepción para usar la app completa.");

        var dias = vence.Value.DayNumber - hoy.DayNumber;
        var finGracia = vence.Value.AddDays(diasGracia);
        if (dias > DiasAviso)
            return new("al_dia", true, vence, dias, diasGracia, finGracia, null, $"Tu plan está al día hasta el {vence.Value:dd/MM/yyyy}.");
        if (dias >= 0)
            return new("por_vencer", true, vence, dias, diasGracia, finGracia, null,
                dias == 0 ? "Tu plan vence hoy. Renuévalo para seguir entrenando."
                          : $"Tu plan vence {(dias == 1 ? "mañana" : $"en {dias} días")}. Renuévalo a tiempo.");

        var restantes = finGracia.DayNumber - hoy.DayNumber;
        if (restantes >= 0)
            return new("gracia", true, vence, dias, diasGracia, finGracia, restantes,
                restantes == 0
                    ? "Tu plan venció. Hoy es el último día con la app completa: renuévalo para no perder tus rutinas."
                    : $"Tu plan venció. Te {(restantes == 1 ? "queda 1 día" : $"quedan {restantes} días")} con la app completa; renuévalo para no perder tus rutinas.");

        return new("restringido", false, vence, dias, diasGracia, finGracia, null,
            "Tu mensualidad venció. Renueva para ver tus rutinas y tu seguimiento.");
    }
}

/// <summary>
/// Acción solo para socios con la app completa (al día o en días de gracia).
/// Si no, responde 403 con codigo «acceso_restringido» y la app pasa a modo restringido.
/// </summary>
[AttributeUsage(AttributeTargets.Method | AttributeTargets.Class)]
public class RequiereAccesoCompletoAttribute : Attribute, IAsyncActionFilter
{
    public const string Codigo = "acceso_restringido";

    public async Task OnActionExecutionAsync(ActionExecutingContext ctx, ActionExecutionDelegate siguiente)
    {
        var acceso = ctx.HttpContext.RequestServices.GetRequiredService<AccesoSocioService>();
        var estado = await acceso.EstadoAsync(ctx.HttpContext.User.PersonaId());
        if (!estado.Completo)
            throw new ReglaException(
                estado.Estado == "sin_plan"
                    ? "Aún no tienes un plan activo. Inscríbete en recepción para ver tus rutinas."
                    : "Tu mensualidad venció. Renueva para ver tus rutinas.",
                StatusCodes.Status403Forbidden, Codigo);
        await siguiente();
    }
}
