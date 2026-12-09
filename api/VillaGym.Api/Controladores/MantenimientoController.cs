using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record ReporteDto(
    [Required(ErrorMessage = "Escribe el título."), StringLength(150, ErrorMessage = "El título admite hasta 150 letras.")] string Titulo,
    [Required(ErrorMessage = "Describe la falla."), StringLength(1000, ErrorMessage = "La descripción admite hasta 1000 letras.")] string Descripcion,
    [Required(ErrorMessage = "Indica el área."), StringLength(60)] string Area,
    [StringLength(100)] string? Equipo,
    [Required(ErrorMessage = "Elige la prioridad.")] string Prioridad,
    [Required(ErrorMessage = "Indica quién reportó la falla.")] int? ReportadoPor,
    int? AsignadoA,
    int? SugerenciaId = null);

public record ActualizarReporteDto([Required(ErrorMessage = "Elige el estado.")] string Estado, int? AsignadoA);

/// <summary>
/// Reportes de mantenimiento: fallas con prioridad, estado, responsable y evidencias
/// (fotos o PDF). Cerrar un reporte pone la fecha de cierre (chk_reporte_cierre).
/// </summary>
[ApiController]
[Route("api/mantenimiento")]
public class MantenimientoController : ControllerBase
{
    private const int MaxAdjuntosPorEnvio = 5;
    private readonly VillaGymContext _db;
    private readonly ArchivoService _archivos;
    private readonly NotificacionService _notificaciones;

    public MantenimientoController(VillaGymContext db, ArchivoService archivos, NotificacionService notificaciones)
    {
        _db = db;
        _archivos = archivos;
        _notificaciones = notificaciones;
    }

    /// <summary>Lista paginada y filtrable (estado, prioridad, texto). Pendientes y urgentes primero.</summary>
    [HttpGet]
    public async Task<IActionResult> Lista(string? estado, string? prioridad, string? buscar, [FromQuery] ParametrosPagina p)
    {
        var q = _db.ReportesMantenimiento.AsQueryable();
        if (estado == "pendientes") q = q.Where(r => r.Estado != "cerrado");
        else if (Valores.EstadosReporte.Contains(estado)) q = q.Where(r => r.Estado == estado);
        if (Valores.Prioridades.Contains(prioridad)) q = q.Where(r => r.Prioridad == prioridad);
        if (buscar.Opcional() is { } b)
            q = q.Where(r => r.Codigo.Contains(b) || r.Titulo.Contains(b) || r.Area.Contains(b) || (r.Equipo != null && r.Equipo.Contains(b)));

        var pagina = await q
            .OrderBy(r => r.Estado == "cerrado")
            .ThenBy(r => r.Prioridad == "alta" ? 1 : r.Prioridad == "media" ? 2 : 3)
            .ThenByDescending(r => r.FechaReporte)
            .Select(r => new
            {
                r.Id, r.Codigo, r.Titulo, r.Area, r.Equipo, r.Prioridad, r.Estado, r.FechaReporte, r.FechaCierre,
                ReportadoPor = r.Reportante!.Nombres + " " + r.Reportante.Apellidos,
                Responsable = r.Asignado != null ? r.Asignado.Nombres + " " + r.Asignado.Apellidos : null,
                Adjuntos = r.Adjuntos.Count,
            })
            .PaginarAsync(p);

        var todos = _db.ReportesMantenimiento;
        pagina.Resumen = new
        {
            Abiertos = await todos.CountAsync(r => r.Estado == "abierto"),
            EnProceso = await todos.CountAsync(r => r.Estado == "en_proceso"),
            AltaPendientes = await todos.CountAsync(r => r.Estado != "cerrado" && r.Prioridad == "alta"),
            Cerrados = await todos.CountAsync(r => r.Estado == "cerrado"),
        };
        return Ok(pagina);
    }

    [HttpGet("{id:int}")]
    public async Task<IActionResult> Detalle(int id)
    {
        var r = await _db.ReportesMantenimiento.AsNoTracking()
            .Where(x => x.Id == id)
            .Select(x => new
            {
                x.Id, x.Codigo, x.Titulo, x.Descripcion, x.Area, x.Equipo, x.Prioridad, x.Estado, x.FechaReporte, x.FechaCierre,
                x.ReportadoPor, ReportadoPorNombre = x.Reportante!.Nombres + " " + x.Reportante.Apellidos,
                x.AsignadoA, ResponsableNombre = x.Asignado != null ? x.Asignado.Nombres + " " + x.Asignado.Apellidos : null,
                Adjuntos = x.Adjuntos.Select(a => new
                {
                    a.ArchivoId, a.Descripcion, a.Archivo!.NombreOriginal, a.Archivo.TipoMime, a.Archivo.TamanoBytes, a.Archivo.FechaSubida,
                }).ToList(),
            })
            .FirstOrDefaultAsync();
        return r is null ? throw ReglaException.NoEncontrado("El reporte") : Ok(r);
    }

    /// <summary>Reporta una falla. El código (R-0001…) se genera solo. Las evidencias se suben aparte.</summary>
    [HttpPost]
    public async Task<IActionResult> Crear(ReporteDto dto)
    {
        if (!Valores.Prioridades.Contains(dto.Prioridad)) throw new ReglaException("Prioridad no válida.");
        if (!await _db.Personal.AnyAsync(x => x.Id == dto.ReportadoPor)) throw new ReglaException("Elige quién reportó la falla.");
        if (dto.AsignadoA is int a && !await _db.Personal.AnyAsync(x => x.Id == a)) throw new ReglaException("Elige un responsable válido.");
        Sugerencia? sugerencia = null;
        if (dto.SugerenciaId is int sid)
        {
            if (!User.EsAdmin()) throw new ReglaException("Solo el administrador convierte sugerencias en reportes.", StatusCodes.Status403Forbidden);
            sugerencia = await _db.Sugerencias.FindAsync(sid) ?? throw ReglaException.NoEncontrado("La sugerencia");
            if (sugerencia.ReporteId is not null) throw new ReglaException("Esa sugerencia ya tiene un reporte de mantenimiento.");
            if (sugerencia.Estado == "nueva") sugerencia.Estado = "leida";
        }

        var reporte = new ReporteMantenimiento
        {
            Titulo = dto.Titulo.Trim(),
            Descripcion = dto.Descripcion.Trim(),
            Area = dto.Area.Trim(),
            Equipo = dto.Equipo.Opcional(),
            Prioridad = dto.Prioridad,
            Estado = "abierto",
            ReportadoPor = dto.ReportadoPor!.Value,
            AsignadoA = dto.AsignadoA,
            FechaReporte = Reloj.Ahora,
        };
        _db.ReportesMantenimiento.Add(reporte);
        for (var intento = 1; ; intento++)
        {
            reporte.Codigo = await SiguienteCodigoAsync();
            try { await _db.SaveChangesAsync(); break; }
            catch (DbUpdateException ex) when (intento < 3 && ErroresBd.Es(ex, "uq_reporte_codigo")) { }
        }
        if (sugerencia is not null)
        {
            sugerencia.ReporteId = reporte.Id;
            await _db.SaveChangesAsync();
        }

        await _notificaciones.CrearAsync("reporte_creado", "reportes_mantenimiento", reporte.Id,
            $"Nuevo reporte {reporte.Codigo}: {reporte.Titulo} (prioridad {reporte.Prioridad}).");
        return Ok(new { reporte.Id, reporte.Codigo, mensaje = $"Reporte {reporte.Codigo} creado." });
    }

    /// <summary>Cambia el estado y el responsable. Cerrar pone la fecha de cierre; reabrir la quita.</summary>
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Actualizar(int id, ActualizarReporteDto dto)
    {
        var r = await _db.ReportesMantenimiento.FindAsync(id) ?? throw ReglaException.NoEncontrado("El reporte");
        if (!Valores.EstadosReporte.Contains(dto.Estado)) throw new ReglaException("Estado no válido.");
        if (dto.AsignadoA is int a && !await _db.Personal.AnyAsync(x => x.Id == a)) throw new ReglaException("Elige un responsable válido.");

        var seCierra = dto.Estado == "cerrado" && r.Estado != "cerrado";
        r.Estado = dto.Estado;
        r.AsignadoA = dto.AsignadoA;
        r.FechaCierre = dto.Estado == "cerrado" ? (r.FechaCierre ?? Reloj.Ahora) : null;
        await _db.SaveChangesAsync();

        if (seCierra)
            await _notificaciones.CrearAsync("reporte_cerrado", "reportes_mantenimiento", r.Id, $"Reporte {r.Codigo} cerrado: {r.Titulo}.");
        return Ok(new { mensaje = seCierra ? $"Reporte {r.Codigo} cerrado." : "Reporte actualizado." });
    }

    /// <summary>Sube evidencias (fotos o PDF, hasta 5 por envío y 5 MB cada una).</summary>
    [HttpPost("{id:int}/adjuntos")]
    [Consumes("multipart/form-data")]
    public async Task<IActionResult> Adjuntar(int id, [FromForm] List<IFormFile> archivos, [FromForm] string? descripcion)
    {
        if (!await _db.ReportesMantenimiento.AnyAsync(r => r.Id == id)) throw ReglaException.NoEncontrado("El reporte");
        archivos = archivos.Where(a => a.Length > 0).ToList();
        if (archivos.Count == 0) throw new ReglaException("Adjunta al menos una foto o PDF.");
        if (archivos.Count > MaxAdjuntosPorEnvio) throw new ReglaException($"Máximo {MaxAdjuntosPorEnvio} archivos por envío.");
        foreach (var a in archivos) _archivos.Validar(a, soloImagenes: false);

        var guardados = new List<Archivo>();
        try
        {
            foreach (var a in archivos)
            {
                var archivo = await _archivos.GuardarAsync(a, Valores.AdjuntoReporte, User.CuentaId());
                guardados.Add(archivo);
                _db.AdjuntosReporte.Add(new AdjuntoReporte { ReporteId = id, Archivo = archivo, Descripcion = descripcion.Opcional()?.Max(200) });
            }
            await _db.SaveChangesAsync();   // archivos + adjuntos en una sola transacción
        }
        catch
        {
            guardados.ForEach(_archivos.EliminarFisico);
            throw;
        }
        return Ok(new { mensaje = guardados.Count == 1 ? "Evidencia agregada." : $"{guardados.Count} evidencias agregadas." });
    }

    private async Task<string> SiguienteCodigoAsync()
    {
        var codigos = await _db.ReportesMantenimiento.Where(r => r.Codigo.StartsWith("R-")).Select(r => r.Codigo).ToListAsync();
        var mayor = codigos.Select(c => int.TryParse(c[2..], out var n) ? n : 0).DefaultIfEmpty(0).Max();
        return $"R-{mayor + 1:D4}";
    }
}
