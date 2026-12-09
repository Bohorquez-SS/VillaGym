using System.ComponentModel.DataAnnotations.Schema;

namespace VillaGym.Api.Modelos;

// Tablas de la app del socio y de los instructores (script 11_app_socio.sql).

/// <summary>Quién usa la app: el socio o un instructor (coach). Va en el claim «tipo».</summary>
public static class TiposCuenta
{
    public const string Personal = "personal";      // administradores y recepción (web)
    public const string Socio = "socio";
    public const string Instructor = "instructor";
}

/// <summary>Roles de la app (claim «role»), aparte de administrador y recepción.</summary>
public static class RolesApp
{
    public const string Socio = "socio";
    public const string Instructor = "instructor";
}

[Table("configuracion")]
public class Configuracion
{
    [Column("clave")] public string Clave { get; set; } = "";
    [Column("valor")] public string Valor { get; set; } = "";
    [Column("descripcion")] public string? Descripcion { get; set; }
    [Column("fecha_cambio")] public DateTime FechaCambio { get; set; }
    [Column("cambiado_por")] public int? CambiadoPor { get; set; }
}

/// <summary>Campos comunes de las cuentas de la app (bloqueo por intentos).</summary>
public interface ICuentaApp
{
    int Id { get; }
    string HashContrasena { get; set; }
    bool Activo { get; }
    byte IntentosFallidos { get; set; }
    DateTime? BloqueadoHasta { get; set; }
    DateTime? UltimoAcceso { get; set; }
}

[Table("cuentas_socio")]
public class CuentaSocio : ICuentaApp
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("hash_contrasena")] public string HashContrasena { get; set; } = "";
    [Column("activo")] public bool Activo { get; set; } = true;
    [Column("debe_cambiar")] public bool DebeCambiar { get; set; } = true;
    [Column("intentos_fallidos")] public byte IntentosFallidos { get; set; }
    [Column("bloqueado_hasta")] public DateTime? BloqueadoHasta { get; set; }
    [Column("ultimo_acceso")] public DateTime? UltimoAcceso { get; set; }
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("creada_por")] public int? CreadaPor { get; set; }

    [ForeignKey(nameof(UsuarioId))] public Usuario? Usuario { get; set; }
}

[Table("cuentas_instructor")]
public class CuentaInstructor : ICuentaApp
{
    [Column("id")] public int Id { get; set; }
    [Column("personal_id")] public int PersonalId { get; set; }
    [Column("usuario")] public string NombreUsuario { get; set; } = "";
    [Column("hash_contrasena")] public string HashContrasena { get; set; } = "";
    [Column("activo")] public bool Activo { get; set; } = true;
    [Column("intentos_fallidos")] public byte IntentosFallidos { get; set; }
    [Column("bloqueado_hasta")] public DateTime? BloqueadoHasta { get; set; }
    [Column("ultimo_acceso")] public DateTime? UltimoAcceso { get; set; }
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("creada_por")] public int? CreadaPor { get; set; }

    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
}

/// <summary>Refresh token de la app (sesiones_socio o sesiones_instructor). Solo su hash.</summary>
public interface ISesionApp
{
    int Id { get; set; }
    int CuentaId { get; set; }
    string TokenHash { get; set; }
    DateTime FechaCreacion { get; set; }
    DateTime FechaExpiracion { get; set; }
    DateTime? FechaRevocacion { get; set; }
    string? Dispositivo { get; set; }
}

[Table("sesiones_socio")]
public class SesionSocio : ISesionApp
{
    [Column("id")] public int Id { get; set; }
    [Column("cuenta_id")] public int CuentaId { get; set; }
    [Column("token_hash")] public string TokenHash { get; set; } = "";
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("fecha_expiracion")] public DateTime FechaExpiracion { get; set; }
    [Column("fecha_revocacion")] public DateTime? FechaRevocacion { get; set; }
    [Column("dispositivo")] public string? Dispositivo { get; set; }
}

[Table("sesiones_instructor")]
public class SesionInstructor : ISesionApp
{
    [Column("id")] public int Id { get; set; }
    [Column("cuenta_id")] public int CuentaId { get; set; }
    [Column("token_hash")] public string TokenHash { get; set; } = "";
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("fecha_expiracion")] public DateTime FechaExpiracion { get; set; }
    [Column("fecha_revocacion")] public DateTime? FechaRevocacion { get; set; }
    [Column("dispositivo")] public string? Dispositivo { get; set; }
}

[Table("mediciones_socio")]
public class MedicionSocio
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("fecha")] public DateOnly Fecha { get; set; }
    [Column("peso_kg")] public decimal PesoKg { get; set; }
    [Column("talla_cm")] public decimal? TallaCm { get; set; }
    [Column("grasa_pct")] public decimal? GrasaPct { get; set; }
    [Column("pecho_cm")] public decimal? PechoCm { get; set; }
    [Column("cintura_cm")] public decimal? CinturaCm { get; set; }
    [Column("cadera_cm")] public decimal? CaderaCm { get; set; }
    [Column("brazo_cm")] public decimal? BrazoCm { get; set; }
    [Column("pierna_cm")] public decimal? PiernaCm { get; set; }
    [Column("nota")] public string? Nota { get; set; }
    [Column("origen")] public string Origen { get; set; } = "socio";
    [Column("personal_id")] public int? PersonalId { get; set; }
    [Column("fecha_registro")] public DateTime FechaRegistro { get; set; }
    /// <summary>Columna calculada por SQL Server (peso / talla²).</summary>
    [Column("imc")] public decimal? Imc { get; set; }

    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
}

[Table("ejercicios")]
public class Ejercicio
{
    [Column("id")] public int Id { get; set; }
    [Column("nombre")] public string Nombre { get; set; } = "";
    [Column("grupo_muscular")] public string GrupoMuscular { get; set; } = "";
    [Column("descripcion")] public string? Descripcion { get; set; }
    [Column("activo")] public bool Activo { get; set; } = true;
}

[Table("rutinas")]
public class Rutina
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("personal_id")] public int PersonalId { get; set; }
    [Column("nombre")] public string Nombre { get; set; } = "";
    [Column("objetivo")] public string Objetivo { get; set; } = "";
    [Column("indicaciones")] public string? Indicaciones { get; set; }
    [Column("dias")] public byte Dias { get; set; }
    [Column("activa")] public bool Activa { get; set; } = true;
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }

    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
    public List<RutinaEjercicio> Ejercicios { get; set; } = new();
    public List<RutinaCompletada> Completadas { get; set; } = new();
}

[Table("rutina_ejercicios")]
public class RutinaEjercicio
{
    [Column("id")] public int Id { get; set; }
    [Column("rutina_id")] public int RutinaId { get; set; }
    [Column("dia")] public byte Dia { get; set; }
    [Column("orden")] public byte Orden { get; set; }
    [Column("ejercicio_id")] public int EjercicioId { get; set; }
    [Column("series")] public byte Series { get; set; }
    [Column("repeticiones")] public string Repeticiones { get; set; } = "";
    [Column("peso_kg")] public decimal? PesoKg { get; set; }
    [Column("descanso_seg")] public short? DescansoSeg { get; set; }
    [Column("nota")] public string? Nota { get; set; }

    [ForeignKey(nameof(RutinaId))] public Rutina? Rutina { get; set; }
    [ForeignKey(nameof(EjercicioId))] public Ejercicio? Ejercicio { get; set; }
}

[Table("rutinas_completadas")]
public class RutinaCompletada
{
    [Column("id")] public int Id { get; set; }
    [Column("rutina_id")] public int RutinaId { get; set; }
    [Column("dia")] public byte Dia { get; set; }
    [Column("fecha")] public DateOnly Fecha { get; set; }
    [Column("sensacion")] public byte? Sensacion { get; set; }
    [Column("fecha_registro")] public DateTime FechaRegistro { get; set; }

    [ForeignKey(nameof(RutinaId))] public Rutina? Rutina { get; set; }
}

[Table("metas_socio")]
public class MetaSocio
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("tipo")] public string Tipo { get; set; } = "";
    [Column("valor_inicial")] public decimal ValorInicial { get; set; }
    [Column("valor_objetivo")] public decimal ValorObjetivo { get; set; }
    [Column("fecha_limite")] public DateOnly? FechaLimite { get; set; }
    [Column("estado")] public string Estado { get; set; } = "activa";
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
}
