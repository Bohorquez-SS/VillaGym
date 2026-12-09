using System.ComponentModel.DataAnnotations.Schema;

namespace VillaGym.Api.Modelos;

// Opinión de los socios (script 12_opinion_socios.sql).

[Table("calificaciones_coach")]
public class CalificacionCoach
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("personal_id")] public int PersonalId { get; set; }
    /// <summary>Primer día del mes calificado (chk_calif_periodo).</summary>
    [Column("periodo")] public DateOnly Periodo { get; set; }
    [Column("puntuacion")] public byte Puntuacion { get; set; }
    [Column("comentario")] public string? Comentario { get; set; }
    [Column("fecha_creacion")] public DateTime FechaCreacion { get; set; }
    [Column("fecha_cambio")] public DateTime? FechaCambio { get; set; }

    [ForeignKey(nameof(UsuarioId))] public Usuario? Usuario { get; set; }
    [ForeignKey(nameof(PersonalId))] public Personal? Personal { get; set; }
}

[Table("sugerencias")]
public class Sugerencia
{
    [Column("id")] public int Id { get; set; }
    [Column("usuario_id")] public int UsuarioId { get; set; }
    [Column("categoria")] public string Categoria { get; set; } = "";
    [Column("mensaje")] public string Mensaje { get; set; } = "";
    /// <summary>Si es anónima la API no muestra al socio (la base lo guarda igual).</summary>
    [Column("anonima")] public bool Anonima { get; set; }
    [Column("estado")] public string Estado { get; set; } = "nueva";
    [Column("fecha")] public DateTime Fecha { get; set; }
    [Column("respuesta")] public string? Respuesta { get; set; }
    [Column("respondida_por")] public int? RespondidaPor { get; set; }
    [Column("fecha_respuesta")] public DateTime? FechaRespuesta { get; set; }
    [Column("respuesta_vista")] public bool RespuestaVista { get; set; }
    [Column("reporte_id")] public int? ReporteId { get; set; }

    [ForeignKey(nameof(UsuarioId))] public Usuario? Usuario { get; set; }
    [ForeignKey(nameof(RespondidaPor))] public Administrador? Administrador { get; set; }
    [ForeignKey(nameof(ReporteId))] public ReporteMantenimiento? Reporte { get; set; }
}

/// <summary>Valores permitidos por los CHECK de sugerencias.</summary>
public static class ValoresOpinion
{
    public static readonly Dictionary<string, string> Categorias = new()
    {
        ["instalaciones"] = "Instalaciones",
        ["maquinas"] = "Máquinas",
        ["limpieza"] = "Limpieza",
        ["horarios"] = "Horarios",
        ["atencion"] = "Atención",
        ["coaches"] = "Coaches",
        ["otro"] = "Otro",
    };
    public static readonly string[] Estados = ["nueva", "leida", "respondida"];
}
