using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

/// <summary>Panel en vivo (inicio) y buscador global de socios y personal.</summary>
[ApiController]
[Route("api")]
public class PanelController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly MembresiaService _membresias;

    public PanelController(VillaGymContext db, MembresiaService membresias)
    {
        _db = db;
        _membresias = membresias;
    }

    /// <summary>Indicadores, gráficos y listas del panel. La app lo consulta cada 15 s.</summary>
    [HttpGet("panel")]
    public async Task<IActionResult> Panel()
    {
        var ahora = Reloj.Ahora;
        var hoy = DateOnly.FromDateTime(ahora);
        var ayer = hoy.AddDays(-1);
        var desde14 = hoy.AddDays(-13);
        var en7 = hoy.AddDays(7);
        var cuentaId = User.CuentaId();
        var esAdmin = User.EsAdmin();

        var porDia = await _db.AsistenciasUsuarios.Where(a => a.Fecha >= desde14)
            .GroupBy(a => a.Fecha).Select(g => new { Fecha = g.Key, Total = g.Count() }).ToListAsync();
        var dias = Enumerable.Range(0, 14).Select(i => desde14.AddDays(i)).ToList();

        var porHora = await _db.AsistenciasUsuarios.Where(a => a.Fecha == hoy)
            .GroupBy(a => a.FechaHoraEntrada.Hour).Select(g => new { Hora = g.Key, Total = g.Count() }).ToListAsync();

        var reportesEstado = await _db.ReportesMantenimiento
            .GroupBy(r => r.Estado).Select(g => new { Estado = g.Key, Total = g.Count() }).ToListAsync();

        var personalCategoria = await _db.Personal.Where(p => p.Estado == "activo")
            .GroupBy(p => p.Categoria!.Nombre).Select(g => new { Categoria = g.Key, Total = g.Count() })
            .OrderBy(x => x.Categoria).ToListAsync();

        var entradasHoy = porDia.FirstOrDefault(x => x.Fecha == hoy)?.Total ?? 0;
        var entradasAyer = porDia.FirstOrDefault(x => x.Fecha == ayer)?.Total ?? 0;

        var ultimas = await _db.AsistenciasUsuarios.Where(a => a.Fecha == hoy)
            .OrderByDescending(a => a.FechaHoraEntrada).ThenByDescending(a => a.Id).Take(15)
            .Select(a => new
            {
                a.Id, a.UsuarioId, Nombre = a.Usuario!.Nombres + " " + a.Usuario.Apellidos,
                FotoId = a.Usuario.FotoPerfilId, a.NumeroEntrada, Hora = a.FechaHoraEntrada,
            })
            .ToListAsync();

        var enTurno = await _db.JornadasPersonal.Where(j => j.FechaHoraSalida == null)
            .OrderBy(j => j.FechaHoraEntrada)
            .Select(j => new
            {
                j.PersonalId, Nombre = j.Personal!.Nombres + " " + j.Personal.Apellidos,
                Categoria = j.Personal.Categoria!.Nombre, FotoId = j.Personal.FotoPerfilId, Desde = j.FechaHoraEntrada,
            })
            .ToListAsync();

        var reportes = await _db.ReportesMantenimiento.Where(r => r.Estado != "cerrado")
            .OrderBy(r => r.Prioridad == "alta" ? 1 : r.Prioridad == "media" ? 2 : 3).ThenBy(r => r.FechaReporte)
            .Take(6)
            .Select(r => new { r.Id, r.Codigo, r.Titulo, r.Prioridad, r.Estado, r.Area, r.FechaReporte })
            .ToListAsync();

        double? promedio = await _db.EvaluacionesPersonal.AnyAsync()
            ? await _db.EvaluacionesPersonal.AverageAsync(e => (double)e.Puntuacion) : null;

        return Ok(new
        {
            Hora = ahora,
            Indicadores = new
            {
                EntradasHoy = entradasHoy,
                EntradasAyer = entradasAyer,
                SociosActivos = await _db.Usuarios.CountAsync(u => u.Estado == "activo"),
                SociosTotal = await _db.Usuarios.CountAsync(),
                Vencidos = await _membresias.Vencidos(hoy).CountAsync(),
                PorVencer = await _db.Usuarios.CountAsync(u => u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy)
                                                             && u.Inscripciones.Max(i => i.FechaFin) <= en7),
                EnTurno = enTurno.Count,
                PersonalActivo = await _db.Personal.CountAsync(p => p.Estado == "activo"),
                FallasPendientes = await _db.ReportesMantenimiento.CountAsync(r => r.Estado != "cerrado"),
                FallasAlta = await _db.ReportesMantenimiento.CountAsync(r => r.Estado != "cerrado" && r.Prioridad == "alta"),
                // La nota del equipo es un dato de evaluaciones: solo la ve el administrador
                PromedioEquipo = esAdmin && promedio.HasValue ? Math.Round(promedio.Value, 2) : (double?)null,
                Evaluaciones = esAdmin ? await _db.EvaluacionesPersonal.CountAsync() : 0,
                AvisosSinLeer = await _db.Notificaciones.CountAsync(n => n.AdministradorId == cuentaId && !n.Leida),
                LimiteHoy = await _db.AsistenciasUsuarios.CountAsync(a => a.Fecha == hoy && a.NumeroEntrada == AsistenciaService.MaxPorDia),
            },
            Graficos = new
            {
                EntradasPorDia = dias.Select(d => new { Fecha = d, Total = porDia.FirstOrDefault(x => x.Fecha == d)?.Total ?? 0 }),
                EntradasPorHora = Enumerable.Range(5, 18).Select(h => new { Hora = h, Total = porHora.FirstOrDefault(x => x.Hora == h)?.Total ?? 0 }),
                FallasPorEstado = Valores.EstadosReporte.Select(e => new { Estado = e, Total = reportesEstado.FirstOrDefault(x => x.Estado == e)?.Total ?? 0 }),
                PersonalPorCategoria = personalCategoria,
            },
            EntradasHoy = ultimas,
            EnTurno = enTurno,
            Fallas = reportes,
        });
    }

    /// <summary>Busca socios y personal por nombre o código (barra superior y entrada rápida).</summary>
    [HttpGet("buscar")]
    public async Task<IActionResult> Buscar(string? q, bool soloSocios = false)
    {
        var t = (q ?? "").Trim();
        if (t.Length < 2) return Ok(Array.Empty<object>());
        var hoy = Reloj.Hoy;

        var socios = await _db.Usuarios
            .Where(u => u.Codigo.Contains(t) || u.Nombres.Contains(t) || u.Apellidos.Contains(t) || (u.Nombres + " " + u.Apellidos).Contains(t))
            .OrderBy(u => u.Apellidos).Take(8)
            .Select(u => new
            {
                Tipo = "socio", u.Id, Nombre = u.Nombres + " " + u.Apellidos, u.Codigo, u.Estado, FotoId = u.FotoPerfilId,
                AlDia = u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy),
                EntradasHoy = u.Asistencias.Count(a => a.Fecha == hoy),
                Detalle = "",
            })
            .ToListAsync();
        var resultado = socios.Select(s => (object)(s with
        {
            Detalle = s.AlDia ? $"{s.EntradasHoy}/3 entradas hoy" : "Mensualidad vencida",
        })).ToList();
        if (soloSocios) return Ok(resultado);

        var personal = await _db.Personal
            .Where(p => p.Codigo.Contains(t) || p.Nombres.Contains(t) || p.Apellidos.Contains(t) || (p.Nombres + " " + p.Apellidos).Contains(t))
            .OrderBy(p => p.Apellidos).Take(6)
            .Select(p => new
            {
                Tipo = "personal", p.Id, Nombre = p.Nombres + " " + p.Apellidos, p.Codigo, p.Estado, FotoId = p.FotoPerfilId,
                AlDia = true, EntradasHoy = 0, Detalle = p.Categoria!.Nombre,
            })
            .ToListAsync();
        resultado.AddRange(personal);
        return Ok(resultado);
    }

    /// <summary>Listas fijas que usa la app en los formularios.</summary>
    [HttpGet("catalogos")]
    public async Task<IActionResult> Catalogos() => Ok(new
    {
        CategoriasPersonal = await _db.CategoriasPersonal.Where(c => c.Activa).OrderBy(c => c.Nombre)
            .Select(c => new { c.Id, c.Nombre, c.Descripcion }).ToListAsync(),
        Aspectos = await _db.AspectosEvaluacion.Where(a => a.Activo).OrderBy(a => a.Nombre)
            .Select(a => new { a.Id, a.Nombre }).ToListAsync(),
        PlanesActivos = await _db.Planes.Where(p => p.Activo).OrderBy(p => p.Meses).ThenBy(p => p.Precio)
            .Select(p => new { p.Id, p.Nombre, p.Meses, p.Precio, p.Descripcion }).ToListAsync(),
        PersonalActivo = await _db.Personal.Where(p => p.Estado == "activo").OrderBy(p => p.Apellidos)
            .Select(p => new { p.Id, Nombre = p.Nombres + " " + p.Apellidos, Categoria = p.Categoria!.Nombre }).ToListAsync(),
        CategoriasCaja = Caja.Categorias.Select(c => new { c.Clave, c.Tipo, c.Nombre, c.Color, Manual = Caja.Manual(c.Clave) }),
        MetodosPago = Caja.Metodos,
        Prioridades = Valores.Prioridades,
        EstadosReporte = Valores.EstadosReporte,
    });
}
