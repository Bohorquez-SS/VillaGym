using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

/// <summary>
/// Socios con la mensualidad vencida o por vencer. La reactivación se hace con
/// POST /api/usuarios/{id}/renovar eligiendo el plan.
/// </summary>
[ApiController]
[Route("api/mensualidades")]
public class MensualidadesController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly MembresiaService _membresias;

    public MensualidadesController(VillaGymContext db, MembresiaService membresias)
    {
        _db = db;
        _membresias = membresias;
    }

    /// <summary>Indicadores: vencidos, vencen esta semana, al día y cobrado este mes.</summary>
    [HttpGet("resumen")]
    public async Task<IActionResult> Resumen()
    {
        await _membresias.ActualizarEstadosAsync();
        var hoy = Reloj.Hoy;
        var en7 = hoy.AddDays(7);
        var inicioMes = Reloj.InicioMes(hoy).ToDateTime(TimeOnly.MinValue);
        var alDia = _db.Usuarios.Where(u => u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy));
        var pagosMes = _db.Inscripciones.Where(i => i.FechaRegistro >= inicioMes);

        return Ok(new
        {
            Vencidos = await _membresias.Vencidos(hoy).CountAsync(),
            VencenSemana = await alDia.CountAsync(u => u.Inscripciones.Max(i => i.FechaFin) <= en7),
            AlDia = await alDia.CountAsync(),
            CobradoMes = await pagosMes.SumAsync(i => (decimal?)i.Monto) ?? 0,
            PagosMes = await pagosMes.CountAsync(),
            PlanesActivos = await _db.Planes.CountAsync(p => p.Activo),
        });
    }

    /// <summary>Socios sin un pago que cubra hoy, los vencidos más recientes primero (paginado).</summary>
    [HttpGet("vencidos")]
    public async Task<IActionResult> Vencidos(string? buscar, [FromQuery] ParametrosPagina p)
    {
        var hoy = Reloj.Hoy;
        var q = _membresias.Vencidos(hoy);
        if (buscar.Opcional() is { } b)
            q = q.Where(u => u.Codigo.Contains(b) || u.Nombres.Contains(b) || u.Apellidos.Contains(b)
                             || (u.Nombres + " " + u.Apellidos).Contains(b) || (u.Telefono != null && u.Telefono.Contains(b)));

        var pagina = await q
            .Select(u => new
            {
                u.Id, u.Codigo, Nombre = u.Nombres + " " + u.Apellidos, u.Nombres, u.Telefono, u.Estado, FotoId = u.FotoPerfilId,
                Vence = u.Inscripciones.Max(i => (DateOnly?)i.FechaFin),
                UltimoPago = u.Inscripciones.OrderByDescending(i => i.FechaRegistro)
                    .Select(i => new { Fecha = i.FechaRegistro, i.Monto, Plan = i.Plan != null ? i.Plan.Nombre : null, i.PlanId })
                    .FirstOrDefault(),
            })
            .OrderBy(x => x.Vence == null).ThenByDescending(x => x.Vence).ThenBy(x => x.Nombre)
            .PaginarAsync(p);

        return Ok(new Paginado<object>
        {
            Pagina = pagina.Pagina,
            Tamano = pagina.Tamano,
            Total = pagina.Total,
            Items = pagina.Items.Select(x => (object)new
            {
                x.Id, x.Codigo, x.Nombre, x.Telefono, x.Estado, x.FotoId, x.Vence,
                DiasVencido = x.Vence is null ? (int?)null : hoy.DayNumber - x.Vence.Value.DayNumber,
                x.UltimoPago,
                WhatsApp = WhatsApp.Enlace(x.Telefono, x.Nombres, x.Vence),
            }).ToList(),
        });
    }

    /// <summary>Socios al día cuyo último pago termina en los próximos 7 días (paginado).</summary>
    [HttpGet("por-vencer")]
    public async Task<IActionResult> PorVencer([FromQuery] ParametrosPagina p)
    {
        var hoy = Reloj.Hoy;
        var en7 = hoy.AddDays(7);
        var pagina = await _db.Usuarios
            .Where(u => u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy)
                        && u.Inscripciones.Max(i => i.FechaFin) <= en7)
            .Select(u => new
            {
                u.Id, u.Codigo, Nombre = u.Nombres + " " + u.Apellidos, u.Nombres, u.Telefono, FotoId = u.FotoPerfilId,
                Vence = u.Inscripciones.Max(i => i.FechaFin),
                UltimoPlanId = u.Inscripciones.OrderByDescending(i => i.FechaFin).Select(i => i.PlanId).FirstOrDefault(),
            })
            .OrderBy(x => x.Vence).ThenBy(x => x.Nombre)
            .PaginarAsync(p);

        return Ok(new Paginado<object>
        {
            Pagina = pagina.Pagina,
            Tamano = pagina.Tamano,
            Total = pagina.Total,
            Items = pagina.Items.Select(x => (object)new
            {
                x.Id, x.Codigo, x.Nombre, x.Telefono, x.FotoId, x.Vence, x.UltimoPlanId,
                Dias = x.Vence.DayNumber - hoy.DayNumber,
                WhatsApp = WhatsApp.Enlace(x.Telefono, x.Nombres, x.Vence),
            }).ToList(),
        });
    }
}
