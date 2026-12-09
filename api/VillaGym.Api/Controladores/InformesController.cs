using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Controladores;

/// <summary>
/// Reporte mensual (solo administrador): finanzas, socios y mensualidades, asistencia,
/// personal y mantenimiento de un mes. La app lo muestra y lo imprime o guarda en PDF.
/// </summary>
[ApiController]
[Route("api/informes")]
[Authorize(Roles = Roles.Administrador)]
public class InformesController : ControllerBase
{
    private readonly VillaGymContext _db;
    public InformesController(VillaGymContext db) => _db = db;

    /// <param name="mes">Mes en formato aaaa-mm (por defecto, el mes en curso).</param>
    [HttpGet("mensual")]
    public async Task<IActionResult> Mensual(string? mes)
    {
        var hoy = Reloj.Hoy;
        var inicio = DateOnly.TryParseExact(mes + "-01", "yyyy-MM-dd", out var m) ? m : Reloj.InicioMes(hoy);
        if (inicio > hoy) inicio = Reloj.InicioMes(hoy);
        var fin = inicio.AddMonths(1).AddDays(-1);
        var enCurso = fin >= hoy;
        var hasta = enCurso ? hoy : fin;
        var desdeDt = inicio.ToDateTime(TimeOnly.MinValue);
        var hastaDt = hasta.AddDays(1).ToDateTime(TimeOnly.MinValue);   // exclusivo

        // ---------- Finanzas ----------
        var movs = _db.Movimientos.Where(x => x.Fecha >= inicio && x.Fecha <= hasta);
        var validos = movs.Where(x => !x.Anulado);
        var ingresos = await validos.Where(x => x.Tipo == "ingreso").SumAsync(x => (decimal?)x.Monto) ?? 0;
        var egresos = await validos.Where(x => x.Tipo == "egreso").SumAsync(x => (decimal?)x.Monto) ?? 0;
        var antInicio = inicio.AddMonths(-1);
        var antHasta = inicio.AddDays(-1);
        var anterior = _db.Movimientos.Where(x => !x.Anulado && x.Fecha >= antInicio && x.Fecha <= antHasta);
        var porCategoria = (await validos
                .GroupBy(x => new { x.Tipo, x.Categoria })
                .Select(g => new { g.Key.Tipo, g.Key.Categoria, Cantidad = g.Count(), Total = g.Sum(x => x.Monto) })
                .ToListAsync())
            .OrderBy(x => x.Tipo == "egreso").ThenByDescending(x => x.Total)
            .Select(x => new { x.Tipo, x.Categoria, Caja.Info(x.Categoria).Nombre, x.Cantidad, x.Total });

        // ---------- Socios y mensualidades (los pagos anulados no cuentan) ----------
        var pagos = _db.Inscripciones.Where(i => i.FechaRegistro >= desdeDt && i.FechaRegistro < hastaDt);
        var porPlan = (await pagos
                .GroupBy(i => i.Plan != null ? i.Plan.Nombre : "Sin plan")
                .Select(g => new { Plan = g.Key, Cantidad = g.Count(), Total = g.Sum(i => i.Monto) })
                .ToListAsync())
            .OrderByDescending(x => x.Total);
        var noRenovaron = await _db.Usuarios
            .Where(u => u.Inscripciones.Any())
            .Select(u => new { u.Id, Nombre = u.Nombres + " " + u.Apellidos, u.Codigo, u.Telefono, Vencio = u.Inscripciones.Max(i => i.FechaFin) })
            .Where(x => x.Vencio >= inicio && x.Vencio < hasta)
            .OrderBy(x => x.Vencio)
            .ToListAsync();
        var sociosNuevos = await _db.Usuarios
            .Where(u => u.FechaRegistro >= desdeDt && u.FechaRegistro < hastaDt)
            .OrderBy(u => u.FechaRegistro)
            .Select(u => new { u.Id, Nombre = u.Nombres + " " + u.Apellidos, u.Codigo, u.FechaRegistro })
            .ToListAsync();

        // ---------- Asistencia ----------
        var entradas = _db.AsistenciasUsuarios.Where(a => a.Fecha >= inicio && a.Fecha <= hasta);
        var porDia = await entradas.GroupBy(a => a.Fecha).Select(g => new { Fecha = g.Key, Total = g.Count() }).ToListAsync();
        var porHora = await entradas.GroupBy(a => a.FechaHoraEntrada.Hour).Select(g => new { Hora = g.Key, Total = g.Count() }).ToListAsync();
        var pico = porDia.OrderByDescending(x => x.Total).FirstOrDefault();
        var horaPico = porHora.OrderByDescending(x => x.Total).FirstOrDefault();
        var constantes = await entradas
            .GroupBy(a => new { a.UsuarioId, a.Usuario!.Nombres, a.Usuario.Apellidos, a.Usuario.Codigo })
            .Select(g => new { Nombre = g.Key.Nombres + " " + g.Key.Apellidos, g.Key.Codigo, Total = g.Count() })
            .OrderByDescending(x => x.Total).Take(5).ToListAsync();

        // ---------- Personal ----------
        var jornadas = await _db.JornadasPersonal
            .Where(j => j.FechaHoraEntrada >= desdeDt && j.FechaHoraEntrada < hastaDt)
            .Select(j => new { j.PersonalId, j.FechaHoraEntrada, j.FechaHoraSalida }).ToListAsync();
        var sueldos = await _db.Movimientos
            .Where(x => !x.Anulado && x.Categoria == "sueldo" && x.Periodo == inicio && x.PersonalId != null)
            .GroupBy(x => x.PersonalId!.Value).Select(g => new { g.Key, Total = g.Sum(x => x.Monto) })
            .ToDictionaryAsync(x => x.Key, x => x.Total);
        var conJornada = jornadas.Select(j => j.PersonalId).Distinct().ToList();
        var empleados = await _db.Personal
            .Where(p => p.Estado == "activo" || conJornada.Contains(p.Id))
            .OrderBy(p => p.Apellidos)
            .Select(p => new { p.Id, Nombre = p.Nombres + " " + p.Apellidos, Categoria = p.Categoria!.Nombre, p.SueldoMensual })
            .ToListAsync();
        var evals = _db.EvaluacionesPersonal.Where(e => e.Fecha >= inicio && e.Fecha <= hasta);
        var cantidadEvals = await evals.CountAsync();

        // ---------- Opinión de los socios ----------
        var califs = _db.CalificacionesCoach.Where(c => c.Periodo == inicio);
        var cantidadCalifs = await califs.CountAsync();
        var califPorCoach = await califs.GroupBy(c => new { c.PersonalId, c.Personal!.Nombres, c.Personal.Apellidos })
            .Select(g => new { Coach = g.Key.Nombres + " " + g.Key.Apellidos, Cantidad = g.Count(), Promedio = g.Average(c => (double)c.Puntuacion) })
            .OrderByDescending(x => x.Promedio).ToListAsync();
        var sugs = _db.Sugerencias.Where(x => x.Fecha >= desdeDt && x.Fecha < hastaDt);
        var sugPorCategoria = await sugs.GroupBy(x => x.Categoria).Select(g => new { Categoria = g.Key, Total = g.Count() })
            .OrderByDescending(x => x.Total).ToListAsync();

        // ---------- Mantenimiento ----------
        var creados = await _db.ReportesMantenimiento.CountAsync(r => r.FechaReporte >= desdeDt && r.FechaReporte < hastaDt);
        var cerrados = await _db.ReportesMantenimiento.CountAsync(r => r.FechaCierre >= desdeDt && r.FechaCierre < hastaDt);
        var abiertosAlCierre = await _db.ReportesMantenimiento.CountAsync(r =>
            r.FechaReporte < hastaDt && (r.FechaCierre == null || r.FechaCierre >= hastaDt));
        var reportesMes = await _db.ReportesMantenimiento
            .Where(r => r.FechaReporte >= desdeDt && r.FechaReporte < hastaDt)
            .OrderBy(r => r.FechaReporte)
            .Select(r => new { r.Codigo, r.Titulo, r.Prioridad, r.Estado, r.FechaReporte, r.FechaCierre })
            .ToListAsync();

        return Ok(new
        {
            Mes = inicio,
            Hasta = hasta,
            EnCurso = enCurso,
            Generado = Reloj.Ahora,
            GeneradoPor = User.Identity?.Name,
            Finanzas = new
            {
                Ingresos = ingresos,
                Egresos = egresos,
                Balance = ingresos - egresos,
                IngresosAnterior = await anterior.Where(x => x.Tipo == "ingreso").SumAsync(x => (decimal?)x.Monto) ?? 0,
                EgresosAnterior = await anterior.Where(x => x.Tipo == "egreso").SumAsync(x => (decimal?)x.Monto) ?? 0,
                Anulados = await movs.CountAsync(x => x.Anulado),
                PorCategoria = porCategoria,
            },
            Socios = new
            {
                Nuevos = sociosNuevos,
                Pagos = await pagos.CountAsync(),
                Cobrado = await pagos.SumAsync(i => (decimal?)i.Monto) ?? 0,
                PorPlan = porPlan,
                AlDiaAlCierre = await _db.Inscripciones.Where(i => i.FechaInicio <= hasta && i.FechaFin >= hasta)
                    .Select(i => i.UsuarioId).Distinct().CountAsync(),
                NoRenovaron = noRenovaron,
            },
            Asistencia = new
            {
                Entradas = porDia.Sum(x => x.Total),
                SociosDistintos = await entradas.Select(a => a.UsuarioId).Distinct().CountAsync(),
                DiasConEntradas = porDia.Count,
                PorDia = Enumerable.Range(0, hasta.DayNumber - inicio.DayNumber + 1)
                    .Select(i => inicio.AddDays(i))
                    .Select(dia => new { Fecha = dia, Total = porDia.FirstOrDefault(x => x.Fecha == dia)?.Total ?? 0 }),
                PorHora = porHora.OrderBy(x => x.Hora),
                DiaPico = pico is null ? null : new { pico.Fecha, pico.Total },
                HoraPico = horaPico is null ? null : new { horaPico.Hora, horaPico.Total },
                MasConstantes = constantes,
            },
            Personal = new
            {
                Empleados = empleados.Select(p =>
                {
                    var js = jornadas.Where(j => j.PersonalId == p.Id).ToList();
                    var horas = js.Where(j => j.FechaHoraSalida.HasValue).Sum(j => (j.FechaHoraSalida!.Value - j.FechaHoraEntrada).TotalHours);
                    return new
                    {
                        p.Nombre, p.Categoria, Jornadas = js.Count, Horas = Math.Round(horas, 1),
                        p.SueldoMensual, SueldoPagado = sueldos.TryGetValue(p.Id, out var s) ? (decimal?)s : null,
                    };
                }),
                TotalSueldos = sueldos.Values.Sum(),
                Evaluaciones = cantidadEvals,
                PromedioEvaluaciones = cantidadEvals > 0 ? Math.Round(await evals.AverageAsync(e => (double)e.Puntuacion), 2) : (double?)null,
                CalificacionesSocios = cantidadCalifs,
                PromedioSocios = cantidadCalifs > 0 ? Math.Round(await califs.AverageAsync(c => (double)c.Puntuacion), 2) : (double?)null,
                CalificacionPorCoach = califPorCoach.Select(x => new { x.Coach, x.Cantidad, Promedio = Math.Round(x.Promedio, 2) }),
            },
            Sugerencias = new
            {
                Recibidas = await sugs.CountAsync(),
                Respondidas = await sugs.CountAsync(x => x.Estado == "respondida"),
                Anonimas = await sugs.CountAsync(x => x.Anonima),
                AMantenimiento = await sugs.CountAsync(x => x.ReporteId != null),
                PorCategoria = sugPorCategoria.Select(x => new
                {
                    x.Categoria, Nombre = ValoresOpinion.Categorias.GetValueOrDefault(x.Categoria, x.Categoria), x.Total,
                }),
            },
            Mantenimiento = new
            {
                Creados = creados,
                Cerrados = cerrados,
                AbiertosAlCierre = abiertosAlCierre,
                Reportes = reportesMes,
            },
        });
    }
}
