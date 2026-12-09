using System.ComponentModel.DataAnnotations.Schema;

namespace VillaGym.Api.Modelos;

// Entidades mapeadas a las tablas de villagym_db (database-first, sin migraciones de EF).
// Los nombres de tablas y columnas coinciden con los scripts de database/.

[Table("administradores")]
public class Administrador
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario")] public string NombreUsuario { get; set; } = "";
    [Column("nombre_completo")] public string NombreCompleto { get; set; } = "";
    [Column("email")] public string Email { get; set; } = "";
    [Column("hash_contrasena")] public string HashContrasena { get; set; } = "";
    [Column("activo")] public bool Activo { get; set; } = true;
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("rol")] public string Rol { get; set; } = Roles.Recepcion;
    [Column("intentos_fallidos")] public byte IntentosFallidos { get; set; }
    [Column("bloqueado_hasta")] public DateTime? BloqueadoHasta { get; set; }
    [Column("ultimo_acceso")] public DateTime? UltimoAcceso { get; set; }
}

/// <summary>Roles de las cuentas del sistema (chk_admin_rol).</summary>
public static class Roles
{
    public const string Administrador = "administrador";
    public const string Recepcion = "recepcion";
    public static readonly string[] Todos = { Administrador, Recepcion };
    public static string Nombre(string rol) => rol == Administrador ? "Administrador" : "Recepción";
}

/// <summary>Refresh token de la API (tabla sesiones_api, script 09). Solo se guarda su hash.</summary>
[Table("sesiones_api")]
public class SesionApi
{
    [Column("id")] public int Id { get; set; }
    [Column("administrador_id")] public int AdministradorId { get; set; }
    [Column("token_hash")] public string TokenHash { get; set; } = "";
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("fecha_expiracion")] public DateTime FechaExpiracion { get; set; }
    [Column("fecha_revocacion")] public DateTime? FechaRevocacion { get; set; }
    [Column("dispositivo")] public string? Dispositivo { get; set; }

    [ForeignKey(nameof(AdministradorId))] public Administrador? Administrador { get; set; }
}

[Table("archivos")]
public class Archivo
{
    [Column("id")] public int Id { get; set; }
    [Column("nombre_original")] public string NombreOriginal { get; set; } = "";
    [Column("nombre_guardado")] public string NombreGuardado { get; set; } = "";
    [Column("ruta_relativa")] public string RutaRelativa { get; set; } = "";
    [Column("tipo_mime")] public string TipoMime { get; set; } = "";
    [Column("tamano_bytes")] public int TamanoBytes { get; set; }
    [Column("categoria")] public string Categoria { get; set; } = "";
    [Column("subido_por")] public int SubidoPor { get; set; }
    [Column("fecha_subida")] public DateTime FechaSubida { get; set; }
}

[Table("usuarios")]
public class Usuario
{
    [Column("id")] public int Id { get; set; }
    [Column("codigo")] public string Codigo { get; set; } = "";
    [Column("nombres")] public string Nombres { get; set; } = "";
    [Column("apellidos")] public string Apellidos { get; set; } = "";
    [Column("telefono")] public string? Telefono { get; set; }
    [Column("email")] public string? Email { get; set; }
    [Column("fecha_nacimiento")] public DateOnly? FechaNacimiento { get; set; }
    [Column("estado")] public string Estado { get; set; } = "activo";
    [Column("foto_perfil_id")] public int? FotoPerfilId { get; set; }
    [Column("registrado_por")] public int RegistradoPor { get; set; }
    [Column("fecha_registro")] public DateTime FechaRegistro { get; set; }

    [ForeignKey(nameof(FotoPerfilId))] public Archivo? FotoPerfil { get; set; }
    [ForeignKey(nameof(RegistradoPor))] public Administrador? RegistradoPorAdmin { get; set; }
    public List<AsistenciaUsuario> Asistencias { get; set; } = new();
    public List<Inscripcion> Inscripciones { get; set; } = new();

    [NotMapped] public string NombreCompleto => $"{Nombres} {Apellidos}";
}

/// <summary>Plan de membresía: cuántos meses cubre y cuánto cuesta.</summary>
[Table("planes")]
public class Plan
{
    [Column("id")] public int Id { get; set; }
    [Column("nombre")] public string Nombre { get; set; } = "";
    [Column("meses")] public byte Meses { get; set; }
    [Column("precio")] public decimal Precio { get; set; }
    [Column("descripcion")] public string? Descripcion { get; set; }
    [Column("activo")] public bool Activo { get; set; } = true;
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
}

/// <summary>Pago de mensualidad: cubre de fecha_inicio a fecha_fin (N meses).</summary>
[Table("inscripciones")]
public class Inscripcion
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("fecha_inicio")] public DateOnly FechaInicio { get; set; }
    [Column("fecha_fin")] public DateOnly FechaFin { get; set; }
    [Column("meses")] public byte Meses { get; set; }
    [Column("monto")] public decimal Monto { get; set; }
    [Column("registrado_por")] public int RegistradoPor { get; set; }
    [Column("fecha_registro")] public DateTime FechaRegistro { get; set; }
    [Column("anulada")] public bool Anulada { get; set; }
    [Column("plan_id")] public int? PlanId { get; set; }

    [ForeignKey(nameof(UsuarioId))] public Usuario? Usuario { get; set; }
    [ForeignKey(nameof(PlanId))] public Plan? Plan { get; set; }
    [ForeignKey(nameof(RegistradoPor))] public Administrador? RegistradoPorAdmin { get; set; }
}

[Table("categorias_personal")]
public class CategoriaPersonal
{
    [Column("id")] public int Id { get; set; }
    [Column("nombre")] public string Nombre { get; set; } = "";
    [Column("descripcion")] public string? Descripcion { get; set; }
    [Column("activa")] public bool Activa { get; set; } = true;
}

[Table("personal")]
public class Personal
{
    [Column("id")] public int Id { get; set; }
    [Column("codigo")] public string Codigo { get; set; } = "";
    [Column("nombres")] public string Nombres { get; set; } = "";
    [Column("apellidos")] public string Apellidos { get; set; } = "";
    [Column("categoria_id")] public int CategoriaId { get; set; }
    [Column("telefono")] public string? Telefono { get; set; }
    [Column("email")] public string? Email { get; set; }
    [Column("fecha_ingreso")] public DateOnly FechaIngreso { get; set; }
    [Column("estado")] public string Estado { get; set; } = "activo";
    [Column("foto_perfil_id")] public int? FotoPerfilId { get; set; }
    [Column("sueldo_mensual")] public decimal? SueldoMensual { get; set; }

    [ForeignKey(nameof(CategoriaId))] public CategoriaPersonal? Categoria { get; set; }
    [ForeignKey(nameof(FotoPerfilId))] public Archivo? FotoPerfil { get; set; }
    public List<CertificadoPersonal> Certificados { get; set; } = new();
    public List<JornadaPersonal> Jornadas { get; set; } = new();
    public List<EvaluacionPersonal> Evaluaciones { get; set; } = new();

    [NotMapped] public string NombreCompleto => $"{Nombres} {Apellidos}";
}

[Table("certificados_personal")]
public class CertificadoPersonal
{
    [Column("id")] public int Id { get; set; }
    [Column("personal_id")] public int PersonalId { get; set; }
    [Column("titulo")] public string Titulo { get; set; } = "";
    [Column("institucion")] public string Institucion { get; set; } = "";
    [Column("fecha_emision")] public DateOnly FechaEmision { get; set; }
    [Column("archivo_id")] public int ArchivoId { get; set; }

    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
    [ForeignKey(nameof(ArchivoId))] public Archivo? Archivo { get; set; }
}

[Table("asistencias_usuarios")]
public class AsistenciaUsuario
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("fecha")] public DateOnly Fecha { get; set; }
    [Column("numero_entrada")] public byte NumeroEntrada { get; set; }
    [Column("fecha_hora_entrada")] public DateTime FechaHoraEntrada { get; set; }
    [Column("registrado_por")] public int RegistradoPor { get; set; }

    [ForeignKey(nameof(UsuarioId))] public Usuario? Usuario { get; set; }
    [ForeignKey(nameof(RegistradoPor))] public Administrador? RegistradoPorAdmin { get; set; }
}

[Table("jornadas_personal")]
public class JornadaPersonal
{
    [Column("id")] public int Id { get; set; }
    [Column("personal_id")] public int PersonalId { get; set; }
    [Column("fecha_hora_entrada")] public DateTime FechaHoraEntrada { get; set; }
    [Column("fecha_hora_salida")] public DateTime? FechaHoraSalida { get; set; }
    [Column("registrado_entrada_por")] public int RegistradoEntradaPor { get; set; }
    [Column("registrado_salida_por")] public int? RegistradoSalidaPor { get; set; }

    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
    [ForeignKey(nameof(RegistradoEntradaPor))] public Administrador? AdminEntrada { get; set; }
    [ForeignKey(nameof(RegistradoSalidaPor))] public Administrador? AdminSalida { get; set; }
}

[Table("aspectos_evaluacion")]
public class AspectoEvaluacion
{
    [Column("id")] public int Id { get; set; }
    [Column("nombre")] public string Nombre { get; set; } = "";
    [Column("activo")] public bool Activo { get; set; } = true;
}

[Table("evaluaciones_personal")]
public class EvaluacionPersonal
{
    [Column("id")] public int Id { get; set; }
    [Column("personal_id")] public int PersonalId { get; set; }
    [Column("administrador_id")] public int AdministradorId { get; set; }
    [Column("aspecto_id")] public int AspectoId { get; set; }
    [Column("puntuacion")] public byte Puntuacion { get; set; }
    [Column("comentario")] public string Comentario { get; set; } = "";
    [Column("fecha")] public DateOnly Fecha { get; set; }

    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
    [ForeignKey(nameof(AdministradorId))] public Administrador? Administrador { get; set; }
    [ForeignKey(nameof(AspectoId))] public AspectoEvaluacion? Aspecto { get; set; }
}

[Table("reportes_mantenimiento")]
public class ReporteMantenimiento
{
    [Column("id")] public int Id { get; set; }
    [Column("codigo")] public string Codigo { get; set; } = "";
    [Column("titulo")] public string Titulo { get; set; } = "";
    [Column("descripcion")] public string Descripcion { get; set; } = "";
    [Column("area")] public string Area { get; set; } = "";
    [Column("equipo")] public string? Equipo { get; set; }
    [Column("prioridad")] public string Prioridad { get; set; } = "media";
    [Column("estado")] public string Estado { get; set; } = "abierto";
    [Column("reportado_por")] public int ReportadoPor { get; set; }
    [Column("asignado_a")] public int? AsignadoA { get; set; }
    [Column("fecha_reporte")] public DateTime FechaReporte { get; set; }
    [Column("fecha_cierre")] public DateTime? FechaCierre { get; set; }

    public Personal? Reportante { get; set; }
    public Personal? Asignado { get; set; }
    public List<AdjuntoReporte> Adjuntos { get; set; } = new();
}

[Table("adjuntos_reporte")]
public class AdjuntoReporte
{
    [Column("reporte_id")] public int ReporteId { get; set; }
    [Column("archivo_id")] public int ArchivoId { get; set; }
    [Column("descripcion")] public string? Descripcion { get; set; }

    [ForeignKey(nameof(ReporteId))] public ReporteMantenimiento? Reporte { get; set; }
    [ForeignKey(nameof(ArchivoId))] public Archivo? Archivo { get; set; }
}

[Table("notificaciones")]
public class Notificacion
{
    [Column("id")] public int Id { get; set; }
    [Column("administrador_id")] public int AdministradorId { get; set; }
    [Column("tipo_evento")] public string TipoEvento { get; set; } = "";
    [Column("tabla_origen")] public string TablaOrigen { get; set; } = "";
    [Column("registro_origen_id")] public int RegistroOrigenId { get; set; }
    [Column("mensaje")] public string Mensaje { get; set; } = "";
    [Column("fecha_hora")] public DateTime FechaHora { get; set; }
    [Column("leida")] public bool Leida { get; set; }
}

/// <summary>Movimiento del libro de caja: todo lo que entra (ingreso) o sale (egreso).</summary>
[Table("movimientos")]
public class Movimiento
{
    [Column("id")] public int Id { get; set; }
    [Column("tipo")] public string Tipo { get; set; } = "ingreso";
    [Column("categoria")] public string Categoria { get; set; } = "";
    [Column("concepto")] public string Concepto { get; set; } = "";
    [Column("monto")] public decimal Monto { get; set; }
    [Column("fecha")] public DateOnly Fecha { get; set; }
    [Column("metodo_pago")] public string MetodoPago { get; set; } = "efectivo";
    [Column("personal_id")] public int? PersonalId { get; set; }
    [Column("periodo")] public DateOnly? Periodo { get; set; }
    [Column("inscripcion_id")] public int? InscripcionId { get; set; }
    [Column("registrado_por")] public int RegistradoPor { get; set; }
    [Column("fecha_registro")] public DateTime FechaRegistro { get; set; }
    [Column("anulado")] public bool Anulado { get; set; }
    [Column("anulado_por")] public int? AnuladoPor { get; set; }
    [Column("fecha_anulacion")] public DateTime? FechaAnulacion { get; set; }
    [Column("motivo_anulacion")] public string? MotivoAnulacion { get; set; }

    [ForeignKey(nameof(AnuladoPor))] public Administrador? AnuladoPorAdmin { get; set; }
    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
    [ForeignKey(nameof(InscripcionId))] public Inscripcion? Inscripcion { get; set; }
    [ForeignKey(nameof(RegistradoPor))] public Administrador? RegistradoPorAdmin { get; set; }
}

/// <summary>Categorías y métodos de pago permitidos por los CHECK de movimientos.</summary>
public static class Caja
{
    public record Cat(string Clave, string Tipo, string Nombre, string Color);

    public static readonly Cat[] Categorias =
    {
        new("mensualidad",   "ingreso", "Mensualidades",     "#FF2E88"),
        new("venta",         "ingreso", "Ventas",            "#00C2A8"),
        new("otro_ingreso",  "ingreso", "Otros ingresos",    "#8B5CF6"),
        new("sueldo",        "egreso",  "Sueldos",           "#160B33"),
        new("alquiler",      "egreso",  "Alquiler",          "#F43F5E"),
        new("servicios",     "egreso",  "Servicios básicos", "#F5B700"),
        new("mantenimiento", "egreso",  "Mantenimiento",     "#8B5CF6"),
        new("compras",       "egreso",  "Compras",           "#00C2A8"),
        new("otro_gasto",    "egreso",  "Otros gastos",      "#6B6585"),
    };
    public static readonly string[] Metodos = { "efectivo", "qr", "transferencia", "tarjeta" };

    public static Cat Info(string clave) => Categorias.FirstOrDefault(c => c.Clave == clave) ?? Categorias[^1];
    public static bool Valida(string tipo, string categoria) => Categorias.Any(c => c.Clave == categoria && c.Tipo == tipo);
    /// <summary>Las mensualidades y los sueldos se registran desde su propia pantalla.</summary>
    public static bool Manual(string categoria) => categoria is not ("mensualidad" or "sueldo");
}

/// <summary>Valores permitidos por los CHECK de la base.</summary>
public static class Valores
{
    public static readonly string[] Estados = { "activo", "inactivo" };
    public static readonly string[] Prioridades = { "baja", "media", "alta" };
    public static readonly string[] EstadosReporte = { "abierto", "en_proceso", "cerrado" };

    public const string FotoUsuario = "foto_usuario";
    public const string FotoPersonal = "foto_personal";
    public const string Certificado = "certificado";
    public const string AdjuntoReporte = "adjunto_reporte";
}
