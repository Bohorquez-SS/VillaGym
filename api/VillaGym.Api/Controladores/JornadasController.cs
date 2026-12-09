using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record JornadaDto([Required(ErrorMessage = "Elige el empleado.")] int? PersonalId);

/// <summary>
/// Entradas y salidas del personal. Una sola jornada abierta por empleado
/// (uq_una_jornada_abierta) y no hay salida sin una entrada abierta.
/// </summary>
[ApiController]
[Route("api/jornadas")]
public class JornadasController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly NotificacionService _notificaciones;

    public JornadasController(VillaGymContext db, NotificacionService notificaciones)
    {
        _db = db;
        _notificaciones = notificaciones;
    }

    /// <summary>Personal activo con su estado (trabajando o no): para los botones Entrada/Salida.</summary>
    [HttpGet("estado")]
    public async Task<IActionResult> Estado() =>
        Ok(await _db.Personal.Where(p => p.Estado == "activo")
            .OrderBy(p => p.Apellidos).ThenBy(p => p.Nombres)
            .Select(p => new
            {
                p.Id, p.Codigo, Nombre = p.Nombres + " " + p.Apellidos, Categoria = p.Categoria!.Nombre, FotoId = p.FotoPerfilId,
                Desde = p.Jornadas.Where(j => j.FechaHoraSalida == null).Select(j => (DateTime?)j.FechaHoraEntrada).FirstOrDefault(),
            })
            .ToListAsync());

    /// <summary>Jornadas que empezaron el día indicado (hoy por defecto), paginadas.</summary>
    [HttpGet]
    public async Task<IActionResult> Lista(DateOnly? fecha, int? personalId, [FromQuery] ParametrosPagina p)
    {
        var dia = fecha ?? Reloj.Hoy;
        var desde = dia.ToDateTime(TimeOnly.MinValue);
        var hasta = desde.AddDays(1);
        var q = _db.JornadasPersonal.Where(j => j.FechaHoraEntrada >= desde && j.FechaHoraEntrada < hasta);
        if (personalId.HasValue) q = q.Where(j => j.PersonalId == personalId);

        var pagina = await q.OrderByDescending(j => j.FechaHoraEntrada)
            .Select(j => new
            {
                j.Id, j.PersonalId, Nombre = j.Personal!.Nombres + " " + j.Personal.Apellidos, Categoria = j.Personal.Categoria!.Nombre,
                FotoId = j.Personal.FotoPerfilId, Entrada = j.FechaHoraEntrada, Salida = j.FechaHoraSalida,
                Minutos = j.FechaHoraSalida == null ? (int?)null : EF.Functions.DateDiffMinute(j.FechaHoraEntrada, j.FechaHoraSalida.Value),
                RegistroEntrada = j.AdminEntrada!.NombreCompleto,
                RegistroSalida = j.AdminSalida != null ? j.AdminSalida.NombreCompleto : null,
            })
            .PaginarAsync(p);
        pagina.Resumen = new
        {
            Fecha = dia,
            Jornadas = await q.CountAsync(),
            TrabajandoAhora = await _db.JornadasPersonal.CountAsync(j => j.FechaHoraSalida == null),
        };
        return Ok(pagina);
    }

    [HttpPost("entrada")]
    public async Task<IActionResult> Entrada(JornadaDto dto)
    {
        var p = await _db.Personal.FindAsync(dto.PersonalId) ?? throw ReglaException.NoEncontrado("El empleado");
        if (p.Estado != "activo") throw new ReglaException($"{p.NombreCompleto} está inactivo.");
        // Aviso claro antes de guardar; la garantía real es el índice uq_una_jornada_abierta
        if (await _db.JornadasPersonal.AnyAsync(j => j.PersonalId == p.Id && j.FechaHoraSalida == null))
            throw ReglaException.Conflicto($"{p.NombreCompleto} ya tiene una jornada abierta. Registra su salida primero.");

        var jornada = new JornadaPersonal { PersonalId = p.Id, FechaHoraEntrada = Reloj.Ahora, RegistradoEntradaPor = User.CuentaId() };
        _db.JornadasPersonal.Add(jornada);
        await _db.SaveChangesAsync();

        await _notificaciones.CrearAsync("jornada_abierta", "jornadas_personal", jornada.Id,
            $"{p.NombreCompleto} inició su jornada a las {jornada.FechaHoraEntrada:HH:mm}.");
        return Ok(new { jornada.Id, mensaje = $"Entrada registrada para {p.NombreCompleto} a las {jornada.FechaHoraEntrada:HH:mm}." });
    }

    [HttpPost("salida")]
    public async Task<IActionResult> Salida(JornadaDto dto)
    {
        var p = await _db.Personal.FindAsync(dto.PersonalId) ?? throw ReglaException.NoEncontrado("El empleado");
        var jornada = await _db.JornadasPersonal.FirstOrDefaultAsync(j => j.PersonalId == p.Id && j.FechaHoraSalida == null)
            ?? throw ReglaException.Conflicto($"{p.NombreCompleto} no tiene una jornada abierta.");

        var ahora = Reloj.Ahora;
        if (ahora <= jornada.FechaHoraEntrada)
            throw new ReglaException("La salida debe ser posterior a la entrada. Espera unos segundos e inténtalo de nuevo.");
        // Solo cierra si sigue abierta: si otra recepción la cerró un instante antes, afecta 0 filas
        var cuentaId = User.CuentaId();
        var filas = await _db.JornadasPersonal
            .Where(j => j.Id == jornada.Id && j.FechaHoraSalida == null)
            .ExecuteUpdateAsync(s => s
                .SetProperty(j => j.FechaHoraSalida, (DateTime?)ahora)
                .SetProperty(j => j.RegistradoSalidaPor, (int?)cuentaId));
        if (filas == 0) throw ReglaException.Conflicto($"{p.NombreCompleto} no tiene una jornada abierta.");

        var duracion = ahora - jornada.FechaHoraEntrada;
        await _notificaciones.CrearAsync("jornada_cerrada", "jornadas_personal", jornada.Id,
            $"{p.NombreCompleto} terminó su jornada ({(int)duracion.TotalHours} h {duracion.Minutes} min).");
        return Ok(new { mensaje = $"Salida registrada para {p.NombreCompleto}: {(int)duracion.TotalHours} h {duracion.Minutes} min trabajados." });
    }
}
