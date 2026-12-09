using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record CalificarCoachDto(
    [Range(1, 5, ErrorMessage = "Elige de 1 a 5 estrellas.")] byte Puntuacion,
    [StringLength(500, ErrorMessage = "El comentario admite hasta 500 letras.")] string? Comentario);

public record NuevaSugerenciaDto(
    [Required(ErrorMessage = "Elige una categoría.")] string Categoria,
    [Required(ErrorMessage = "Escribe tu sugerencia."),
     StringLength(1000, MinimumLength = 10, ErrorMessage = "La sugerencia debe tener entre 10 y 1000 letras.")] string Mensaje,
    bool Anonima);

/// <summary>
/// Opinión del socio: calificar a sus coaches y el buzón de sugerencias.
/// Calificar exige la app completa; el buzón está abierto también en modo restringido.
/// </summary>
[ApiController]
[Route("api/socio")]
[Authorize(Roles = RolesApp.Socio)]
public class OpinionSocioController : ControllerBase
{
    /// <summary>Máximo de sugerencias por socio y por día (evita mensajes repetidos).</summary>
    public const int MaxSugerenciasPorDia = 3;

    private readonly VillaGymContext _db;
    private readonly NotificacionService _notificaciones;

    public OpinionSocioController(VillaGymContext db, NotificacionService notificaciones)
    {
        _db = db;
        _notificaciones = notificaciones;
    }

    private int UsuarioId => User.PersonaId();

    /// <summary>Coaches que le asignaron una rutina o lo midieron (y siguen activos).</summary>
    private IQueryable<int> CoachesDelSocio(int usuarioId) =>
        _db.Rutinas.Where(r => r.UsuarioId == usuarioId).Select(r => r.PersonalId)
            .Union(_db.MedicionesSocio
                .Where(m => m.UsuarioId == usuarioId && m.Origen == "instructor" && m.PersonalId != null)
                .Select(m => m.PersonalId!.Value));

    /// <summary>Mis coaches con la calificación de este mes (si ya la dio).</summary>
    [HttpGet("coaches")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> Coaches()
    {
        var uid = UsuarioId;
        var periodo = Reloj.InicioMes(Reloj.Hoy);
        var ids = CoachesDelSocio(uid);
        var coaches = await _db.Personal.AsNoTracking()
            .Where(p => ids.Contains(p.Id) && p.Estado == "activo")
            .OrderBy(p => p.Nombres)
            .Select(p => new
            {
                p.Id, p.Nombres, p.Apellidos, NombreCompleto = p.Nombres + " " + p.Apellidos,
                Categoria = p.Categoria!.Nombre,
                Rutina = _db.Rutinas.Where(r => r.UsuarioId == uid && r.PersonalId == p.Id)
                    .OrderByDescending(r => r.Activa).ThenByDescending(r => r.FechaCreacion)
                    .Select(r => new { r.Nombre, r.Activa }).FirstOrDefault(),
                UltimaMedicion = _db.MedicionesSocio.Where(m => m.UsuarioId == uid && m.PersonalId == p.Id)
                    .Max(m => (DateOnly?)m.Fecha),
                EsteMes = _db.CalificacionesCoach
                    .Where(c => c.UsuarioId == uid && c.PersonalId == p.Id && c.Periodo == periodo)
                    .Select(c => new { c.Puntuacion, c.Comentario, Fecha = c.FechaCambio ?? c.FechaCreacion })
                    .FirstOrDefault(),
                Anterior = _db.CalificacionesCoach
                    .Where(c => c.UsuarioId == uid && c.PersonalId == p.Id && c.Periodo < periodo)
                    .OrderByDescending(c => c.Periodo)
                    .Select(c => new { c.Periodo, c.Puntuacion }).FirstOrDefault(),
            })
            .ToListAsync();
        return Ok(new { Periodo = periodo, Coaches = coaches });
    }

    /// <summary>Califica (o corrige) a un coach este mes. Es anónima para el coach.</summary>
    [HttpPut("coaches/{personalId:int}/calificacion")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> Calificar(int personalId, CalificarCoachDto dto)
    {
        var uid = UsuarioId;
        if (!await CoachesDelSocio(uid).AnyAsync(id => id == personalId)
            || !await _db.Personal.AnyAsync(p => p.Id == personalId && p.Estado == "activo"))
            throw new ReglaException("Solo puedes calificar a los coaches que te asignaron una rutina o te midieron.", StatusCodes.Status403Forbidden);

        var periodo = Reloj.InicioMes(Reloj.Hoy);
        var c = await _db.CalificacionesCoach.FirstOrDefaultAsync(x => x.UsuarioId == uid && x.PersonalId == personalId && x.Periodo == periodo);
        var antes = c?.Puntuacion;
        if (c is null)
        {
            c = new CalificacionCoach { UsuarioId = uid, PersonalId = personalId, Periodo = periodo, FechaCreacion = Reloj.Ahora };
            _db.CalificacionesCoach.Add(c);
        }
        else c.FechaCambio = Reloj.Ahora;
        c.Puntuacion = dto.Puntuacion;
        c.Comentario = dto.Comentario.Opcional();
        await _db.SaveChangesAsync();

        // Una calificación baja (1 o 2) avisa al administrador, solo cuando recién baja
        if (dto.Puntuacion <= 2 && (antes is null || antes > 2))
        {
            var nombres = await _db.Personal.Where(p => p.Id == personalId).Select(p => p.Nombres + " " + p.Apellidos).FirstAsync();
            var socio = await _db.Usuarios.Where(u => u.Id == uid).Select(u => u.Nombres + " " + u.Apellidos).FirstAsync();
            await _notificaciones.CrearParaAdministradoresAsync("calificacion_baja", "calificaciones_coach", c.Id,
                $"{socio} calificó a {nombres} con {dto.Puntuacion} {(dto.Puntuacion == 1 ? "estrella" : "estrellas")}.");
        }
        return Ok(new { mensaje = antes is null ? "¡Gracias! Tu calificación se guardó." : "Tu calificación se actualizó." });
    }

    /// <summary>Mis sugerencias con la respuesta. Al verlas, las respuestas quedan como vistas.</summary>
    [HttpGet("sugerencias")]
    public async Task<IActionResult> Sugerencias()
    {
        var uid = UsuarioId;
        var lista = await _db.Sugerencias.AsNoTracking().Where(s => s.UsuarioId == uid)
            .OrderByDescending(s => s.Fecha).Take(50)
            .Select(s => new
            {
                s.Id, s.Categoria, s.Mensaje, s.Anonima, s.Estado, s.Fecha, s.Respuesta, s.FechaRespuesta,
                Nueva = s.Estado == "respondida" && !s.RespuestaVista,
                EnMantenimiento = s.ReporteId != null,
            })
            .ToListAsync();
        await _db.Sugerencias.Where(s => s.UsuarioId == uid && s.Estado == "respondida" && !s.RespuestaVista)
            .ExecuteUpdateAsync(x => x.SetProperty(s => s.RespuestaVista, true));
        var hoy = Reloj.Hoy.ToDateTime(TimeOnly.MinValue);
        return Ok(new
        {
            Sugerencias = lista,
            Categorias = ValoresOpinion.Categorias.Select(c => new { Valor = c.Key, Nombre = c.Value }),
            RestantesHoy = Math.Max(0, MaxSugerenciasPorDia - await _db.Sugerencias.CountAsync(s => s.UsuarioId == uid && s.Fecha >= hoy)),
        });
    }

    /// <summary>Envía una sugerencia al administrador (también en modo restringido).</summary>
    [HttpPost("sugerencias")]
    public async Task<IActionResult> NuevaSugerencia(NuevaSugerenciaDto dto)
    {
        var uid = UsuarioId;
        if (!ValoresOpinion.Categorias.ContainsKey(dto.Categoria)) throw new ReglaException("Categoría no válida.");
        var mensaje = dto.Mensaje.Trim();
        if (mensaje.Length < 10) throw new ReglaException("La sugerencia debe tener al menos 10 letras.");
        var hoy = Reloj.Hoy.ToDateTime(TimeOnly.MinValue);
        if (await _db.Sugerencias.CountAsync(s => s.UsuarioId == uid && s.Fecha >= hoy) >= MaxSugerenciasPorDia)
            throw new ReglaException($"Puedes enviar hasta {MaxSugerenciasPorDia} sugerencias por día. Inténtalo mañana.");

        var s = new Sugerencia { UsuarioId = uid, Categoria = dto.Categoria, Mensaje = mensaje, Anonima = dto.Anonima, Estado = "nueva", Fecha = Reloj.Ahora };
        _db.Sugerencias.Add(s);
        await _db.SaveChangesAsync();

        var categoria = ValoresOpinion.Categorias[dto.Categoria];
        var autor = dto.Anonima ? "anónima" : "de " + await _db.Usuarios.Where(u => u.Id == uid).Select(u => u.Nombres + " " + u.Apellidos).FirstAsync();
        await _notificaciones.CrearParaAdministradoresAsync("sugerencia_recibida", "sugerencias", s.Id,
            $"Nueva sugerencia {autor} ({categoria}): {mensaje}".Max(300));
        return Ok(new { s.Id, mensaje = "¡Gracias! El administrador recibió tu sugerencia." });
    }
}
