using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Controladores;

public record ResponderSugerenciaDto(
    [Required(ErrorMessage = "Escribe la respuesta."),
     StringLength(1000, MinimumLength = 2, ErrorMessage = "La respuesta admite hasta 1000 letras.")] string Respuesta);

/// <summary>
/// Opinión de los socios para el administrador: buzón de sugerencias y calificaciones
/// de los coaches. Las sugerencias anónimas nunca muestran al socio.
/// </summary>
[ApiController]
[Authorize(Roles = Roles.Administrador)]
public class OpinionController : ControllerBase
{
    private readonly VillaGymContext _db;
    public OpinionController(VillaGymContext db) => _db = db;

    // ===================== Buzón de sugerencias =====================

    [HttpGet("api/sugerencias")]
    public async Task<IActionResult> Sugerencias(string? estado, string? categoria, string? buscar, [FromQuery] ParametrosPagina p)
    {
        var q = _db.Sugerencias.AsQueryable();
        if (estado == "pendientes") q = q.Where(s => s.Estado != "respondida");
        else if (ValoresOpinion.Estados.Contains(estado)) q = q.Where(s => s.Estado == estado);
        if (categoria is not null && ValoresOpinion.Categorias.ContainsKey(categoria)) q = q.Where(s => s.Categoria == categoria);
        if (buscar.Opcional() is { } b)
            q = q.Where(s => s.Mensaje.Contains(b) || (!s.Anonima && (s.Usuario!.Nombres + " " + s.Usuario.Apellidos).Contains(b)));

        var pagina = await q
            .OrderBy(s => s.Estado == "nueva" ? 1 : s.Estado == "leida" ? 2 : 3)
            .ThenByDescending(s => s.Fecha)
            .Select(s => new
            {
                s.Id, s.Categoria, s.Mensaje, s.Anonima, s.Estado, s.Fecha, s.FechaRespuesta,
                Socio = s.Anonima ? null : s.Usuario!.Nombres + " " + s.Usuario.Apellidos,
                Codigo = s.Anonima ? null : s.Usuario!.Codigo,
                ReporteCodigo = s.Reporte != null ? s.Reporte.Codigo : null,
            })
            .PaginarAsync(p);

        var inicioMes = Reloj.InicioMes(Reloj.Hoy).ToDateTime(TimeOnly.MinValue);
        pagina.Resumen = new
        {
            Nuevas = await _db.Sugerencias.CountAsync(s => s.Estado == "nueva"),
            Leidas = await _db.Sugerencias.CountAsync(s => s.Estado == "leida"),
            Respondidas = await _db.Sugerencias.CountAsync(s => s.Estado == "respondida"),
            EsteMes = await _db.Sugerencias.CountAsync(s => s.Fecha >= inicioMes),
            Categorias = ValoresOpinion.Categorias.Select(c => new { Valor = c.Key, Nombre = c.Value }),
        };
        return Ok(pagina);
    }

    /// <summary>Detalle de una sugerencia. Abrirla la marca como leída.</summary>
    [HttpGet("api/sugerencias/{id:int}")]
    public async Task<IActionResult> Sugerencia(int id)
    {
        await _db.Sugerencias.Where(s => s.Id == id && s.Estado == "nueva")
            .ExecuteUpdateAsync(x => x.SetProperty(s => s.Estado, "leida"));
        var r = await _db.Sugerencias.AsNoTracking().Where(s => s.Id == id)
            .Select(s => new
            {
                s.Id, s.Categoria, s.Mensaje, s.Anonima, s.Estado, s.Fecha, s.Respuesta, s.FechaRespuesta,
                RespondidaPor = s.Administrador != null ? s.Administrador.NombreCompleto : null,
                UsuarioId = s.Anonima ? (int?)null : s.UsuarioId,
                Socio = s.Anonima ? null : s.Usuario!.Nombres + " " + s.Usuario.Apellidos,
                Codigo = s.Anonima ? null : s.Usuario!.Codigo,
                FotoId = s.Anonima ? null : s.Usuario!.FotoPerfilId,
                s.ReporteId,
                ReporteCodigo = s.Reporte != null ? s.Reporte.Codigo : null,
                ReporteEstado = s.Reporte != null ? s.Reporte.Estado : null,
            })
            .FirstOrDefaultAsync();
        return r is null ? throw ReglaException.NoEncontrado("La sugerencia") : Ok(r);
    }

    /// <summary>Responde (o corrige la respuesta). El socio la ve en su app.</summary>
    [HttpPost("api/sugerencias/{id:int}/responder")]
    public async Task<IActionResult> Responder(int id, ResponderSugerenciaDto dto)
    {
        var s = await _db.Sugerencias.FindAsync(id) ?? throw ReglaException.NoEncontrado("La sugerencia");
        var corrige = s.Estado == "respondida";
        s.Respuesta = dto.Respuesta.Trim();
        s.RespondidaPor = User.CuentaId();
        s.FechaRespuesta = Reloj.Ahora;
        s.Estado = "respondida";
        s.RespuestaVista = false;
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = corrige ? "Respuesta actualizada; el socio la verá en su app." : "Respuesta enviada; el socio la verá en su app." });
    }

    // ===================== Calificaciones de los coaches =====================

    /// <summary>
    /// Ranking de coaches de un mes (yyyy-MM, por defecto el actual) con el mes anterior
    /// y el promedio de la evaluación interna, para compararlos.
    /// </summary>
    [HttpGet("api/calificaciones-coach")]
    public async Task<IActionResult> Calificaciones(string? mes)
    {
        var periodo = Reloj.InicioMes(Reloj.Hoy);
        if (mes is not null)
        {
            if (!DateOnly.TryParseExact(mes + "-01", "yyyy-MM-dd", out var m)) throw new ReglaException("Mes no válido.");
            periodo = m;
        }
        var anterior = periodo.AddMonths(-1);

        var delMes = await _db.CalificacionesCoach.Where(c => c.Periodo == periodo || c.Periodo == anterior)
            .GroupBy(c => new { c.PersonalId, c.Periodo })
            .Select(g => new { g.Key.PersonalId, g.Key.Periodo, Cantidad = g.Count(), Promedio = g.Average(c => (double)c.Puntuacion) })
            .ToListAsync();
        var ids = delMes.Select(x => x.PersonalId).Distinct().ToList();
        var coaches = await _db.Personal.AsNoTracking().Where(p => ids.Contains(p.Id))
            .Select(p => new
            {
                p.Id, p.Codigo, Nombre = p.Nombres + " " + p.Apellidos, Categoria = p.Categoria!.Nombre, FotoId = p.FotoPerfilId,
                Interna = p.Evaluaciones.Any() ? p.Evaluaciones.Average(e => (double)e.Puntuacion) : (double?)null,
                Total = _db.CalificacionesCoach.Count(c => c.PersonalId == p.Id),
                PromedioTotal = _db.CalificacionesCoach.Where(c => c.PersonalId == p.Id).Average(c => (double?)c.Puntuacion),
            })
            .ToListAsync();

        var ranking = coaches.Select(c =>
            {
                var actual = delMes.FirstOrDefault(x => x.PersonalId == c.Id && x.Periodo == periodo);
                var previo = delMes.FirstOrDefault(x => x.PersonalId == c.Id && x.Periodo == anterior);
                return new
                {
                    c.Id, c.Codigo, c.Nombre, c.Categoria, c.FotoId,
                    Cantidad = actual?.Cantidad ?? 0,
                    Promedio = actual is null ? (double?)null : Math.Round(actual.Promedio, 2),
                    CantidadAnterior = previo?.Cantidad ?? 0,
                    PromedioAnterior = previo is null ? (double?)null : Math.Round(previo.Promedio, 2),
                    PromedioInterno = c.Interna is null ? (double?)null : Math.Round(c.Interna.Value, 2),
                    c.Total,
                    PromedioTotal = c.PromedioTotal is null ? (double?)null : Math.Round(c.PromedioTotal.Value, 2),
                };
            })
            .OrderByDescending(c => c.Cantidad > 0).ThenByDescending(c => c.Promedio ?? c.PromedioAnterior).ThenBy(c => c.Nombre)
            .ToList();

        var comentarios = await _db.CalificacionesCoach.AsNoTracking()
            .Where(c => c.Periodo == periodo)
            .OrderBy(c => c.Puntuacion).ThenByDescending(c => c.FechaCambio ?? c.FechaCreacion)
            .Select(c => new
            {
                c.Id, c.PersonalId, Coach = c.Personal!.Nombres + " " + c.Personal.Apellidos,
                c.UsuarioId, Socio = c.Usuario!.Nombres + " " + c.Usuario.Apellidos, c.Usuario.Codigo,
                c.Puntuacion, c.Comentario, Fecha = c.FechaCambio ?? c.FechaCreacion,
            })
            .ToListAsync();

        return Ok(new
        {
            Periodo = periodo,
            Cantidad = comentarios.Count,
            Promedio = comentarios.Count > 0 ? Math.Round(comentarios.Average(c => (double)c.Puntuacion), 2) : (double?)null,
            Coaches = ranking,
            Calificaciones = comentarios,
        });
    }
}
