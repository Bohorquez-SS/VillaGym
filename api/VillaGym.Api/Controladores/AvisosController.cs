using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

/// <summary>
/// Avisos internos de la cuenta que inició sesión. Cada aviso trae un enlace al
/// registro que lo originó (socio, empleado o reporte) para abrirlo en la app.
/// </summary>
[ApiController]
[Route("api/avisos")]
public class AvisosController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly MembresiaService _membresias;

    public AvisosController(VillaGymContext db, MembresiaService membresias)
    {
        _db = db;
        _membresias = membresias;
    }

    [HttpGet]
    public async Task<IActionResult> Lista(bool soloNoLeidas, [FromQuery] ParametrosPagina p)
    {
        var cuentaId = User.CuentaId();
        var q = _db.Notificaciones.Where(n => n.AdministradorId == cuentaId);
        if (soloNoLeidas) q = q.Where(n => !n.Leida);

        // El destino se resuelve en SQL: las entradas llevan al socio y las jornadas/evaluaciones al empleado
        var pagina = await q.OrderByDescending(n => n.FechaHora).ThenByDescending(n => n.Id)
            .Select(n => new
            {
                n.Id, n.TipoEvento, n.TablaOrigen, n.RegistroOrigenId, n.Mensaje, n.FechaHora, n.Leida,
                Destino = n.TablaOrigen == "usuarios" || n.TablaOrigen == "asistencias_usuarios" ? "socio"
                        : n.TablaOrigen == "jornadas_personal" || n.TablaOrigen == "evaluaciones_personal" ? "personal"
                        : n.TablaOrigen == "reportes_mantenimiento" ? "reporte"
                        : n.TablaOrigen == "sugerencias" ? "sugerencia"
                        : n.TablaOrigen == "calificaciones_coach" ? "personal" : null,
                DestinoId = n.TablaOrigen == "usuarios" || n.TablaOrigen == "reportes_mantenimiento" || n.TablaOrigen == "sugerencias" ? (int?)n.RegistroOrigenId
                          : n.TablaOrigen == "calificaciones_coach" ? _db.CalificacionesCoach.Where(c => c.Id == n.RegistroOrigenId).Select(c => (int?)c.PersonalId).FirstOrDefault()
                          : n.TablaOrigen == "asistencias_usuarios" ? _db.AsistenciasUsuarios.Where(a => a.Id == n.RegistroOrigenId).Select(a => (int?)a.UsuarioId).FirstOrDefault()
                          : n.TablaOrigen == "jornadas_personal" ? _db.JornadasPersonal.Where(j => j.Id == n.RegistroOrigenId).Select(j => (int?)j.PersonalId).FirstOrDefault()
                          : n.TablaOrigen == "evaluaciones_personal" ? _db.EvaluacionesPersonal.Where(e => e.Id == n.RegistroOrigenId).Select(e => (int?)e.PersonalId).FirstOrDefault()
                          : null,
            })
            .PaginarAsync(p);
        pagina.Resumen = new { NoLeidas = await _db.Notificaciones.CountAsync(n => n.AdministradorId == cuentaId && !n.Leida) };
        return Ok(pagina);
    }

    /// <summary>Contadores para el menú: avisos sin leer, socios vencidos y socios en el límite hoy.</summary>
    [HttpGet("contador")]
    public async Task<IActionResult> Contador()
    {
        var cuentaId = User.CuentaId();
        var hoy = Reloj.Hoy;
        return Ok(new
        {
            NoLeidas = await _db.Notificaciones.CountAsync(n => n.AdministradorId == cuentaId && !n.Leida),
            Vencidos = await _membresias.Vencidos(hoy).CountAsync(),
            LimiteHoy = await _db.AsistenciasUsuarios.CountAsync(a => a.Fecha == hoy && a.NumeroEntrada == AsistenciaService.MaxPorDia),
        });
    }

    [HttpPost("{id:int}/leida")]
    public async Task<IActionResult> MarcarLeida(int id)
    {
        var cuentaId = User.CuentaId();
        var n = await _db.Notificaciones.Where(x => x.Id == id && x.AdministradorId == cuentaId)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.Leida, true));
        return n == 0 ? throw ReglaException.NoEncontrado("El aviso") : NoContent();
    }

    [HttpPost("leer-todas")]
    public async Task<IActionResult> LeerTodas()
    {
        var cuentaId = User.CuentaId();
        var n = await _db.Notificaciones.Where(x => x.AdministradorId == cuentaId && !x.Leida)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.Leida, true));
        return Ok(new { mensaje = n == 1 ? "1 aviso marcado como leído." : $"{n} avisos marcados como leídos." });
    }
}
