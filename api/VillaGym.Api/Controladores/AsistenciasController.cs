using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record EntradaDto([Required(ErrorMessage = "Elige el socio.")] int? UsuarioId);
public record EntradaRapidaDto([Required(ErrorMessage = "Escribe el nombre o el código del socio.")] string Texto);

/// <summary>
/// Entradas de socios: consulta por día y registro (máximo 3 por día, sin salida).
/// La entrada rápida acepta el código exacto (lector USB o QR del carnet) o un nombre.
/// </summary>
[ApiController]
[Route("api/asistencias")]
public class AsistenciasController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly AsistenciaService _asistencias;

    public AsistenciasController(VillaGymContext db, AsistenciaService asistencias)
    {
        _db = db;
        _asistencias = asistencias;
    }

    /// <summary>Entradas del día indicado (hoy por defecto), paginadas, con búsqueda por socio.</summary>
    [HttpGet]
    public async Task<IActionResult> Lista(DateOnly? fecha, string? buscar, [FromQuery] ParametrosPagina p)
    {
        var dia = fecha ?? Reloj.Hoy;
        var delDia = _db.AsistenciasUsuarios.Where(a => a.Fecha == dia);
        var q = delDia;
        if (buscar.Opcional() is { } b)
            q = q.Where(a => a.Usuario!.Codigo.Contains(b) || a.Usuario.Nombres.Contains(b) || a.Usuario.Apellidos.Contains(b)
                             || (a.Usuario.Nombres + " " + a.Usuario.Apellidos).Contains(b));

        var pagina = await q.OrderByDescending(a => a.FechaHoraEntrada).ThenByDescending(a => a.Id)
            .Select(a => new
            {
                a.Id, a.UsuarioId, Nombre = a.Usuario!.Nombres + " " + a.Usuario.Apellidos, FotoId = a.Usuario.FotoPerfilId,
                a.NumeroEntrada, Hora = a.FechaHoraEntrada, RegistradoPor = a.RegistradoPorAdmin!.NombreCompleto,
            })
            .PaginarAsync(p);
        pagina.Resumen = new
        {
            Fecha = dia,
            Entradas = await delDia.CountAsync(),
            Socios = await delDia.Select(a => a.UsuarioId).Distinct().CountAsync(),
            EnLimite = await delDia.CountAsync(a => a.NumeroEntrada == AsistenciaService.MaxPorDia),
        };
        return Ok(pagina);
    }

    /// <summary>Registra la entrada de un socio elegido de una lista.</summary>
    [HttpPost]
    public async Task<ActionResult<EntradaRegistrada>> Registrar(EntradaDto dto) =>
        await _asistencias.RegistrarAsync(dto.UsuarioId!.Value, User.CuentaId());

    /// <summary>
    /// Entrada rápida: si el texto es un código exacto (U-0003) o un solo socio coincide,
    /// registra la entrada. Si hay varios, devuelve los candidatos para elegir uno.
    /// </summary>
    [HttpPost("rapida")]
    public async Task<IActionResult> Rapida(EntradaRapidaDto dto)
    {
        var texto = dto.Texto.Trim();
        var exacto = await _db.Usuarios.Where(u => u.Codigo == texto).Select(u => (int?)u.Id).FirstOrDefaultAsync();
        if (exacto is int id)
            return Ok(new { registrada = true, entrada = await _asistencias.RegistrarAsync(id, User.CuentaId()) });

        if (texto.Length < 2) throw new ReglaException("Escribe al menos 2 letras del nombre o el código.");
        var hoy = Reloj.Hoy;
        var candidatos = await _db.Usuarios
            .Where(u => u.Codigo.Contains(texto) || u.Nombres.Contains(texto) || u.Apellidos.Contains(texto)
                        || (u.Nombres + " " + u.Apellidos).Contains(texto))
            .OrderBy(u => u.Apellidos).Take(10)
            .Select(u => new
            {
                u.Id, u.Codigo, Nombre = u.Nombres + " " + u.Apellidos, u.Estado, FotoId = u.FotoPerfilId,
                AlDia = u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy),
                EntradasHoy = u.Asistencias.Count(a => a.Fecha == hoy),
            })
            .ToListAsync();

        if (candidatos.Count == 0) throw new ReglaException($"Ningún socio coincide con «{texto}».", StatusCodes.Status404NotFound);
        if (candidatos.Count == 1)
            return Ok(new { registrada = true, entrada = await _asistencias.RegistrarAsync(candidatos[0].Id, User.CuentaId()) });
        return Ok(new { registrada = false, candidatos });
    }
}
