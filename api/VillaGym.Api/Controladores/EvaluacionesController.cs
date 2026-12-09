using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record EvaluacionDto(
    [Required(ErrorMessage = "Elige el empleado.")] int? PersonalId,
    [Required(ErrorMessage = "Elige el aspecto.")] int? AspectoId,
    [Required(ErrorMessage = "Elige la puntuación."), Range(1, 5, ErrorMessage = "La puntuación debe estar entre 1 y 5.")] int? Puntuacion,
    [Required(ErrorMessage = "El comentario es obligatorio."), StringLength(500, ErrorMessage = "El comentario admite hasta 500 letras.")] string Comentario,
    [Required(ErrorMessage = "Indica la fecha.")] DateOnly? Fecha);

/// <summary>Evaluaciones del personal (1 a 5 con comentario obligatorio). Solo el administrador.</summary>
[ApiController]
[Route("api/evaluaciones")]
[Authorize(Roles = Roles.Administrador)]
public class EvaluacionesController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly NotificacionService _notificaciones;

    public EvaluacionesController(VillaGymContext db, NotificacionService notificaciones)
    {
        _db = db;
        _notificaciones = notificaciones;
    }

    /// <summary>Lista paginada (filtrable por empleado y aspecto) con promedios por empleado y por aspecto.</summary>
    [HttpGet]
    public async Task<IActionResult> Lista(int? personalId, int? aspectoId, [FromQuery] ParametrosPagina p)
    {
        var q = _db.EvaluacionesPersonal.AsQueryable();
        if (personalId.HasValue) q = q.Where(e => e.PersonalId == personalId);
        if (aspectoId.HasValue) q = q.Where(e => e.AspectoId == aspectoId);

        var pagina = await q.OrderByDescending(e => e.Fecha).ThenByDescending(e => e.Id)
            .Select(e => new
            {
                e.Id, e.PersonalId, Empleado = e.Personal!.Nombres + " " + e.Personal.Apellidos, FotoId = e.Personal.FotoPerfilId,
                e.AspectoId, Aspecto = e.Aspecto!.Nombre, e.Puntuacion, e.Comentario, e.Fecha, Evaluador = e.Administrador!.NombreCompleto,
            })
            .PaginarAsync(p);

        pagina.Resumen = new
        {
            Total = pagina.Total,
            Promedio = await q.AnyAsync() ? Math.Round(await q.AverageAsync(e => (double)e.Puntuacion), 2) : (double?)null,
            PorEmpleado = await q
                .GroupBy(e => new { e.PersonalId, e.Personal!.Nombres, e.Personal.Apellidos, Categoria = e.Personal.Categoria!.Nombre, e.Personal.FotoPerfilId })
                .Select(g => new
                {
                    g.Key.PersonalId, Empleado = g.Key.Nombres + " " + g.Key.Apellidos, g.Key.Categoria, FotoId = g.Key.FotoPerfilId,
                    Cantidad = g.Count(), Promedio = g.Average(e => (double)e.Puntuacion),
                })
                .OrderByDescending(x => x.Promedio).ToListAsync(),
            PorAspecto = await q
                .GroupBy(e => new { e.AspectoId, e.Aspecto!.Nombre })
                .Select(g => new { g.Key.AspectoId, Aspecto = g.Key.Nombre, Cantidad = g.Count(), Promedio = g.Average(e => (double)e.Puntuacion) })
                .OrderBy(x => x.Aspecto).ToListAsync(),
        };
        return Ok(pagina);
    }

    [HttpPost]
    public async Task<IActionResult> Crear(EvaluacionDto dto)
    {
        if (string.IsNullOrWhiteSpace(dto.Comentario)) throw new ReglaException("El comentario es obligatorio.");
        if (dto.Fecha > Reloj.Hoy) throw new ReglaException("La fecha de la evaluación no puede ser futura.");
        var empleado = await _db.Personal.FindAsync(dto.PersonalId) ?? throw ReglaException.NoEncontrado("El empleado");
        var aspecto = await _db.AspectosEvaluacion.FirstOrDefaultAsync(a => a.Id == dto.AspectoId && a.Activo)
            ?? throw new ReglaException("Elige un aspecto válido.");

        var evaluacion = new EvaluacionPersonal
        {
            PersonalId = empleado.Id,
            AspectoId = aspecto.Id,
            AdministradorId = User.CuentaId(),
            Puntuacion = (byte)dto.Puntuacion!.Value,
            Comentario = dto.Comentario.Trim(),
            Fecha = dto.Fecha!.Value,
        };
        _db.EvaluacionesPersonal.Add(evaluacion);
        await _db.SaveChangesAsync();

        await _notificaciones.CrearAsync("evaluacion_registrada", "evaluaciones_personal", evaluacion.Id,
            $"Evaluación de {empleado.NombreCompleto} en «{aspecto.Nombre}»: {evaluacion.Puntuacion}/5.");
        return Ok(new { evaluacion.Id, mensaje = $"Evaluación de {empleado.NombreCompleto} registrada." });
    }
}
