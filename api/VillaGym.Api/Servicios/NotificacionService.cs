using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

/// <summary>
/// Crea avisos internos para todas las cuentas activas. Cada aviso guarda el evento
/// que lo generó (tabla + id) para poder abrir ese registro desde la app.
/// Tipos permitidos por chk_notificacion_tipo: tercera_entrada, reporte_creado,
/// reporte_cerrado, jornada_abierta, jornada_cerrada, evaluacion_registrada,
/// membresia_vencida, membresia_renovada, sugerencia_recibida y calificacion_baja.
/// </summary>
public class NotificacionService
{
    private readonly VillaGymContext _db;
    public NotificacionService(VillaGymContext db) => _db = db;

    public Task CrearAsync(string tipoEvento, string tablaOrigen, int registroId, string mensaje) =>
        CrearAsync(tipoEvento, tablaOrigen, registroId, mensaje, soloAdministradores: false);

    /// <summary>Avisos que solo le corresponden al administrador (p. ej. la opinión de los socios).</summary>
    public Task CrearParaAdministradoresAsync(string tipoEvento, string tablaOrigen, int registroId, string mensaje) =>
        CrearAsync(tipoEvento, tablaOrigen, registroId, mensaje, soloAdministradores: true);

    private async Task CrearAsync(string tipoEvento, string tablaOrigen, int registroId, string mensaje, bool soloAdministradores)
    {
        var cuentas = await _db.Administradores
            .Where(a => a.Activo && (!soloAdministradores || a.Rol == Roles.Administrador))
            .Select(a => a.Id).ToListAsync();
        var ahora = Reloj.Ahora;
        foreach (var cuentaId in cuentas)
        {
            _db.Notificaciones.Add(new Notificacion
            {
                AdministradorId = cuentaId,
                TipoEvento = tipoEvento,
                TablaOrigen = tablaOrigen,
                RegistroOrigenId = registroId,
                Mensaje = mensaje.Max(300),
                FechaHora = ahora,
            });
        }
        await _db.SaveChangesAsync();
    }
}
