using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

/// <summary>
/// Datos de la landing pública (sin sesión). No devuelve datos personales:
/// solo conteos y, de los coaches activos, nombre, certificados y foto.
/// </summary>
[ApiController]
[Route("api/publico")]
[AllowAnonymous]
public class PublicoController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly ArchivoService _archivos;

    public PublicoController(VillaGymContext db, ArchivoService archivos)
    {
        _db = db;
        _archivos = archivos;
    }

    /// <summary>«El gimnasio ahora»: ingresos hoy, en la última hora y personal en turno.</summary>
    [HttpGet("estado")]
    public async Task<IActionResult> Estado()
    {
        var ahora = Reloj.Ahora;
        var hoy = DateOnly.FromDateTime(ahora);
        var haceUnaHora = ahora.AddHours(-1);
        return Ok(new
        {
            IngresosHoy = await _db.AsistenciasUsuarios.CountAsync(a => a.Fecha == hoy),
            UltimaHora = await _db.AsistenciasUsuarios.CountAsync(a => a.FechaHoraEntrada >= haceUnaHora),
            PersonalEnTurno = await _db.JornadasPersonal.CountAsync(j => j.FechaHoraSalida == null),
            CoachesEnTurno = await _db.JornadasPersonal.CountAsync(j => j.FechaHoraSalida == null && j.Personal!.Categoria!.Nombre == "Coach"),
            SociosActivos = await _db.Usuarios.CountAsync(u => u.Estado == "activo"),
            Hora = ahora,
        });
    }

    /// <summary>Coaches activos para la sección «Coaches» de la landing.</summary>
    [HttpGet("coaches")]
    public async Task<IActionResult> Coaches() =>
        Ok(await _db.Personal
            .Where(p => p.Estado == "activo" && p.Categoria!.Nombre == "Coach")
            .OrderBy(p => p.FechaIngreso)
            .Select(p => new
            {
                p.Id,
                Nombre = p.Nombres + " " + p.Apellidos,
                TieneFoto = p.FotoPerfilId != null,
                Desde = p.FechaIngreso,
                Certificados = p.Certificados.Select(c => c.Titulo).ToList(),
                Promedio = p.Evaluaciones.Any() ? p.Evaluaciones.Average(e => (double)e.Puntuacion) : (double?)null,
                EnTurno = p.Jornadas.Any(j => j.FechaHoraSalida == null),
            })
            .ToListAsync());

    /// <summary>Foto pública: únicamente la de un coach activo.</summary>
    [HttpGet("coaches/{id:int}/foto")]
    public async Task<IActionResult> FotoCoach(int id)
    {
        var archivo = await _db.Personal
            .Where(p => p.Id == id && p.Estado == "activo" && p.Categoria!.Nombre == "Coach" && p.FotoPerfilId != null)
            .Select(p => p.FotoPerfil!).FirstOrDefaultAsync();
        if (archivo is null) return NotFound();
        var ruta = _archivos.RutaFisica(archivo.RutaRelativa);
        if (!System.IO.File.Exists(ruta)) return NotFound();
        Response.Headers["X-Content-Type-Options"] = "nosniff";
        return PhysicalFile(ruta, archivo.TipoMime);
    }
}
