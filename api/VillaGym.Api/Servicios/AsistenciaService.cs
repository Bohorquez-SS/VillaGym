using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

/// <summary>Resultado de registrar una entrada.</summary>
public record EntradaRegistrada(int Id, int UsuarioId, string Nombre, int NumeroEntrada, DateTime Hora, string Mensaje);

/// <summary>
/// Registro de entradas de socios. La API calcula el número (1, 2 o 3) y la base
/// garantiza con chk_numero_entrada + uq_usuario_dia_entrada que no exista una 4.ª.
/// Solo entra quien está activo y tiene la mensualidad al día. No hay salida de socios.
/// </summary>
public class AsistenciaService
{
    public const int MaxPorDia = 3;

    private readonly VillaGymContext _db;
    private readonly MembresiaService _membresias;
    private readonly NotificacionService _notificaciones;

    public AsistenciaService(VillaGymContext db, MembresiaService membresias, NotificacionService notificaciones)
    {
        _db = db;
        _membresias = membresias;
        _notificaciones = notificaciones;
    }

    public async Task<EntradaRegistrada> RegistrarAsync(int usuarioId, int cuentaId)
    {
        var usuario = await _db.Usuarios.FindAsync(usuarioId) ?? throw ReglaException.NoEncontrado("El socio");
        var nombre = usuario.NombreCompleto;

        if (!await _membresias.EstaAlDiaAsync(usuarioId))
        {
            var fin = await _membresias.UltimoFinAsync(usuarioId);
            throw new ReglaException(fin.HasValue
                ? $"La mensualidad de {nombre} venció el {fin.Value:dd/MM/yyyy}. Renuévala para que pueda entrar."
                : $"{nombre} no tiene una mensualidad pagada.");
        }
        if (usuario.Estado != "activo")
            throw new ReglaException($"{nombre} está inactivo.");

        var ahora = Reloj.Ahora;
        var hoy = DateOnly.FromDateTime(ahora);
        var entradasHoy = await _db.AsistenciasUsuarios.CountAsync(a => a.UsuarioId == usuarioId && a.Fecha == hoy);
        if (entradasHoy >= MaxPorDia)
            throw ReglaException.Conflicto($"{nombre} ya registró sus {MaxPorDia} entradas permitidas hoy.");

        var asistencia = new AsistenciaUsuario
        {
            UsuarioId = usuarioId,
            Fecha = hoy,
            NumeroEntrada = (byte)(entradasHoy + 1),
            FechaHoraEntrada = ahora,
            RegistradoPor = cuentaId,
        };
        _db.AsistenciasUsuarios.Add(asistencia);
        await _db.SaveChangesAsync();   // si dos recepciones registran a la vez, la base rechaza la repetida

        string mensaje;
        if (asistencia.NumeroEntrada < MaxPorDia)
            mensaje = $"Entrada {asistencia.NumeroEntrada} de {MaxPorDia} registrada para {nombre}.";
        else
        {
            await _notificaciones.CrearAsync("tercera_entrada", "asistencias_usuarios", asistencia.Id,
                $"{nombre} registró su 3.ª entrada del día.");
            mensaje = $"Entrada {MaxPorDia} de {MaxPorDia} registrada para {nombre}. Ya no puede volver a ingresar hoy.";
        }
        return new EntradaRegistrada(asistencia.Id, usuarioId, nombre, asistencia.NumeroEntrada, ahora, mensaje);
    }
}
