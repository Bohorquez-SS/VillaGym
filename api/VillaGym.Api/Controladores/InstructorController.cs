using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record EjercicioRutinaDto(
    [Range(1, 7, ErrorMessage = "Día no válido.")] byte Dia,
    int EjercicioId,
    [Range(1, 20, ErrorMessage = "Las series deben ser de 1 a 20.")] byte Series,
    [Required(ErrorMessage = "Escribe las repeticiones.")][MaxLength(20)] string Repeticiones,
    [Range(0, 500, ErrorMessage = "El peso debe estar entre 0 y 500 kg.")] decimal? PesoKg,
    [Range(0, 900, ErrorMessage = "El descanso debe ser de 0 a 900 segundos.")] short? DescansoSeg,
    [MaxLength(200)] string? Nota);

public record NuevaRutinaDto(
    [Required(ErrorMessage = "Escribe el nombre de la rutina.")][MaxLength(100)] string Nombre,
    [Required(ErrorMessage = "Elige el objetivo.")][MaxLength(40)] string Objetivo,
    [MaxLength(500)] string? Indicaciones,
    [Range(1, 7, ErrorMessage = "La rutina debe tener de 1 a 7 días.")] byte Dias,
    List<EjercicioRutinaDto> Ejercicios);

public record NuevoEjercicioDto(
    [Required(ErrorMessage = "Escribe el nombre.")][MaxLength(100)] string Nombre,
    [Required(ErrorMessage = "Elige el grupo muscular.")][MaxLength(40)] string GrupoMuscular,
    [MaxLength(300)] string? Descripcion);

/// <summary>
/// App del instructor (coach): busca socios, registra mediciones oficiales y asigna rutinas.
/// Asignar una rutina nueva archiva la anterior (un socio tiene una sola rutina activa).
/// </summary>
[ApiController]
[Route("api/instructor")]
[Authorize(Roles = RolesApp.Instructor)]
public class InstructorController : ControllerBase
{
    public static readonly string[] Objetivos = { "Hipertrofia", "Fuerza", "Pérdida de grasa", "Resistencia", "Tonificación", "Salud general" };
    public static readonly string[] Grupos = { "Piernas", "Pecho", "Espalda", "Hombros", "Brazos", "Core", "Cardio", "Funcional" };

    private readonly VillaGymContext _db;
    private readonly AccesoSocioService _acceso;
    private readonly SeguimientoService _seguimiento;
    private readonly ArchivoService _archivos;

    public InstructorController(VillaGymContext db, AccesoSocioService acceso, SeguimientoService seguimiento, ArchivoService archivos)
    {
        _db = db;
        _acceso = acceso;
        _seguimiento = seguimiento;
        _archivos = archivos;
    }

    private int PersonalId => User.PersonaId();

    /// <summary>Resumen del instructor: sus socios con rutina y las últimas mediciones que hizo.</summary>
    [HttpGet("inicio")]
    public async Task<IActionResult> Inicio()
    {
        var hoy = Reloj.Hoy;
        var lunes = hoy.AddDays(-(((int)hoy.DayOfWeek + 6) % 7));
        return Ok(new
        {
            RutinasActivas = await _db.Rutinas.CountAsync(r => r.PersonalId == PersonalId && r.Activa),
            MedicionesSemana = await _db.MedicionesSocio.CountAsync(m => m.PersonalId == PersonalId && m.Fecha >= lunes),
            EntrenaronHoy = await _db.RutinasCompletadas.CountAsync(c => c.Rutina!.PersonalId == PersonalId && c.Rutina.Activa && c.Fecha == hoy),
            Recientes = await _db.MedicionesSocio.AsNoTracking().Where(m => m.PersonalId == PersonalId)
                .OrderByDescending(m => m.FechaRegistro).Take(8)
                .Join(_db.Usuarios, m => m.UsuarioId, u => u.Id, (m, u) => new
                {
                    m.Id, m.Fecha, m.PesoKg, m.Imc, UsuarioId = u.Id, u.Codigo, Nombre = u.Nombres + " " + u.Apellidos, FotoId = u.FotoPerfilId,
                })
                .ToListAsync(),
            Objetivos,
            Grupos,
            Calificacion = await CalificacionAsync(),
        });
    }

    /// <summary>
    /// Cómo lo califican los socios, sin decir quién: promedio general y del mes pasado, y
    /// comentarios solo de meses ya cerrados (con el mes, nunca con el nombre ni el día).
    /// </summary>
    private async Task<object> CalificacionAsync()
    {
        var mes = Reloj.InicioMes(Reloj.Hoy);
        var mesAnterior = mes.AddMonths(-1);
        var q = _db.CalificacionesCoach.Where(c => c.PersonalId == PersonalId);
        var cantidad = await q.CountAsync();
        var anterior = q.Where(c => c.Periodo == mesAnterior);
        return new
        {
            Cantidad = cantidad,
            Promedio = cantidad > 0 ? Math.Round(await q.AverageAsync(c => (double)c.Puntuacion), 1) : (double?)null,
            CantidadMesAnterior = await anterior.CountAsync(),
            PromedioMesAnterior = await anterior.AnyAsync() ? Math.Round(await anterior.AverageAsync(c => (double)c.Puntuacion), 1) : (double?)null,
            Comentarios = await q.Where(c => c.Periodo < mes && c.Comentario != null)
                .OrderByDescending(c => c.Periodo).ThenBy(c => c.Id).Take(5)
                .Select(c => new { c.Periodo, c.Puntuacion, c.Comentario })
                .ToListAsync(),
        };
    }

    /// <summary>Socios activos (o todos) con su rutina y última medición. Paginado.</summary>
    [HttpGet("socios")]
    public async Task<IActionResult> Socios(string? buscar, bool misSocios = false, [FromQuery] ParametrosPagina? p = null)
    {
        var q = _db.Usuarios.AsNoTracking().Where(u => u.Estado == "activo");
        if (buscar.Opcional() is { } b)
            q = q.Where(u => u.Codigo.Contains(b) || (u.Nombres + " " + u.Apellidos).Contains(b));
        if (misSocios)
            q = q.Where(u => _db.Rutinas.Any(r => r.UsuarioId == u.Id && r.Activa && r.PersonalId == PersonalId));

        return Ok(await q.OrderBy(u => u.Nombres).ThenBy(u => u.Apellidos)
            .Select(u => new
            {
                u.Id, u.Codigo, Nombre = u.Nombres + " " + u.Apellidos, FotoId = u.FotoPerfilId,
                Vence = u.Inscripciones.Max(i => (DateOnly?)i.FechaFin),
                Rutina = _db.Rutinas.Where(r => r.UsuarioId == u.Id && r.Activa)
                    .Select(r => new { r.Id, r.Nombre, Instructor = r.Personal!.Nombres, Mia = r.PersonalId == PersonalId }).FirstOrDefault(),
                UltimaMedicion = _db.MedicionesSocio.Where(m => m.UsuarioId == u.Id).Max(m => (DateOnly?)m.Fecha),
                TieneApp = _db.CuentasSocio.Any(c => c.UsuarioId == u.Id && c.Activo),
            })
            .PaginarAsync(p ?? new ParametrosPagina()));
    }

    /// <summary>Ficha de seguimiento de un socio.</summary>
    [HttpGet("socios/{id:int}")]
    public async Task<IActionResult> Socio(int id)
    {
        var u = await _db.Usuarios.AsNoTracking().FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("El socio");
        var anteriores = await _db.Rutinas.AsNoTracking().Where(r => r.UsuarioId == id && !r.Activa)
            .OrderByDescending(r => r.FechaCreacion)
            .Select(r => new { r.Id, r.Nombre, r.Objetivo, r.Dias, r.FechaCreacion, Instructor = r.Personal!.Nombres + " " + r.Personal.Apellidos, Completadas = r.Completadas.Count })
            .ToListAsync();
        var edad = u.FechaNacimiento is { } n ? (int?)((Reloj.Hoy.DayNumber - n.DayNumber) / 365.25) : null;
        return Ok(new
        {
            u.Id, u.Codigo, NombreCompleto = u.NombreCompleto, FotoId = u.FotoPerfilId, u.Telefono, Edad = edad,
            Acceso = await _acceso.EstadoAsync(id),
            Mediciones = await _seguimiento.MedicionesAsync(id),
            Rutina = await _seguimiento.RutinaActivaAsync(id),
            Anteriores = anteriores,
            Metas = await _seguimiento.MetasAsync(id),
        });
    }

    [HttpGet("socios/{id:int}/foto")]
    public async Task<IActionResult> Foto(int id)
    {
        var archivo = await _db.Usuarios.AsNoTracking().Where(u => u.Id == id).Select(u => u.FotoPerfil).FirstOrDefaultAsync();
        if (archivo is null) return NotFound();
        var ruta = _archivos.RutaFisica(archivo.RutaRelativa);
        if (!System.IO.File.Exists(ruta)) return NotFound();
        Response.Headers.CacheControl = "private, max-age=3600";
        return PhysicalFile(ruta, archivo.TipoMime);
    }

    /// <summary>Medición oficial (queda a nombre del instructor).</summary>
    [HttpPost("socios/{id:int}/mediciones")]
    public async Task<IActionResult> NuevaMedicion(int id, MedicionDto dto)
    {
        if (!await _db.Usuarios.AnyAsync(u => u.Id == id)) throw ReglaException.NoEncontrado("El socio");
        var m = await _seguimiento.RegistrarMedicionAsync(id, dto, PersonalId);
        return Ok(new { m.Id, mensaje = "Medición oficial guardada." });
    }

    /// <summary>El instructor corrige un error: borra una medición que él registró hoy.</summary>
    [HttpDelete("mediciones/{id:int}")]
    public async Task<IActionResult> BorrarMedicion(int id)
    {
        var m = await _db.MedicionesSocio.FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("La medición");
        if (m.PersonalId != PersonalId || DateOnly.FromDateTime(m.FechaRegistro) != Reloj.Hoy)
            throw new ReglaException("Solo puedes borrar las mediciones que registraste hoy.", StatusCodes.Status403Forbidden);
        _db.MedicionesSocio.Remove(m);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    [HttpGet("ejercicios")]
    public async Task<IActionResult> Ejercicios() =>
        Ok(await _db.Ejercicios.AsNoTracking().Where(e => e.Activo)
            .OrderBy(e => e.GrupoMuscular).ThenBy(e => e.Nombre)
            .Select(e => new { e.Id, e.Nombre, e.GrupoMuscular, e.Descripcion }).ToListAsync());

    [HttpPost("ejercicios")]
    public async Task<IActionResult> NuevoEjercicio(NuevoEjercicioDto dto)
    {
        if (!Grupos.Contains(dto.GrupoMuscular)) throw new ReglaException("Grupo muscular no válido.");
        var nombre = dto.Nombre.Trim();
        if (await _db.Ejercicios.AnyAsync(e => e.Nombre == nombre)) throw ReglaException.Conflicto("Ya existe un ejercicio con ese nombre.");
        var e = new Ejercicio { Nombre = nombre, GrupoMuscular = dto.GrupoMuscular, Descripcion = dto.Descripcion.Opcional() };
        _db.Ejercicios.Add(e);
        await _db.SaveChangesAsync();
        return Ok(new { e.Id, e.Nombre, e.GrupoMuscular, e.Descripcion });
    }

    /// <summary>Asigna una rutina nueva; la anterior queda archivada (transacción).</summary>
    [HttpPost("socios/{id:int}/rutinas")]
    public async Task<IActionResult> NuevaRutina(int id, NuevaRutinaDto dto)
    {
        if (!await _db.Usuarios.AnyAsync(u => u.Id == id)) throw ReglaException.NoEncontrado("El socio");
        if (dto.Ejercicios is null || dto.Ejercicios.Count == 0) throw new ReglaException("Agrega al menos un ejercicio.");
        if (dto.Ejercicios.Count > 80) throw new ReglaException("La rutina tiene demasiados ejercicios.");
        if (dto.Ejercicios.Any(e => e.Dia > dto.Dias)) throw new ReglaException($"Hay ejercicios en un día mayor a {dto.Dias}.");
        for (byte d = 1; d <= dto.Dias; d++)
            if (!dto.Ejercicios.Any(e => e.Dia == d)) throw new ReglaException($"El día {d} no tiene ejercicios.");
        var ids = dto.Ejercicios.Select(e => e.EjercicioId).Distinct().ToList();
        if (await _db.Ejercicios.CountAsync(e => ids.Contains(e.Id) && e.Activo) != ids.Count)
            throw new ReglaException("Algún ejercicio no existe en el catálogo.");

        await using var tx = await _db.Database.BeginTransactionAsync();
        await _db.Rutinas.Where(r => r.UsuarioId == id && r.Activa).ExecuteUpdateAsync(s => s.SetProperty(r => r.Activa, false));

        var rutina = new Rutina
        {
            UsuarioId = id, PersonalId = PersonalId, Nombre = dto.Nombre.Trim(), Objetivo = dto.Objetivo.Trim(),
            Indicaciones = dto.Indicaciones.Opcional(), Dias = dto.Dias, Activa = true, FechaCreacion = Reloj.Ahora,
        };
        // El orden dentro de cada día es el orden en que llegaron
        foreach (var grupo in dto.Ejercicios.GroupBy(e => e.Dia))
        {
            byte orden = 1;
            foreach (var e in grupo)
                rutina.Ejercicios.Add(new RutinaEjercicio
                {
                    Dia = e.Dia, Orden = orden++, EjercicioId = e.EjercicioId, Series = e.Series,
                    Repeticiones = e.Repeticiones.Trim().Max(20), PesoKg = e.PesoKg, DescansoSeg = e.DescansoSeg, Nota = e.Nota.Opcional(),
                });
        }
        _db.Rutinas.Add(rutina);
        await _db.SaveChangesAsync();
        await tx.CommitAsync();
        return Ok(new { rutina.Id, mensaje = "Rutina asignada. El socio ya la ve en su app." });
    }

    /// <summary>Archiva la rutina activa (el socio se queda sin rutina hasta que le asignen otra).</summary>
    [HttpPost("rutinas/{id:int}/archivar")]
    public async Task<IActionResult> Archivar(int id)
    {
        var r = await _db.Rutinas.FirstOrDefaultAsync(x => x.Id == id && x.Activa) ?? throw ReglaException.NoEncontrado("La rutina activa");
        r.Activa = false;
        await _db.SaveChangesAsync();
        return NoContent();
    }

    /// <summary>Detalle de una rutina (activa o archivada), para copiarla como base de una nueva.</summary>
    [HttpGet("rutinas/{id:int}")]
    public async Task<IActionResult> Rutina(int id)
    {
        var r = await _db.Rutinas.AsNoTracking()
            .Include(x => x.Personal)
            .Include(x => x.Ejercicios).ThenInclude(e => e.Ejercicio)
            .FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("La rutina");
        return Ok(await _seguimiento.VistaRutinaAsync(r));
    }
}
