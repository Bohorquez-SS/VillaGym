using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record CompletarDiaDto([Range(1, 7, ErrorMessage = "Día no válido.")] byte Dia,
                              [Range(1, 5, ErrorMessage = "La sensación va de 1 a 5.")] byte? Sensacion);

public record NuevaMetaDto(
    [Required(ErrorMessage = "Elige el tipo de meta.")] string Tipo,
    [Range(0.1, 999, ErrorMessage = "Escribe el valor objetivo.")] decimal ValorObjetivo,
    DateOnly? FechaLimite);

/// <summary>
/// App del socio: solo ve SUS datos (el id sale del token, nunca de la URL).
/// Carnet, mensualidad, pagos, entradas y el historial de medidas se ven siempre;
/// rutinas, metas y registrar medidas exigen la app completa (al día o en gracia).
/// </summary>
[ApiController]
[Route("api/socio")]
[Authorize(Roles = RolesApp.Socio)]
public class SocioController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly AccesoSocioService _acceso;
    private readonly SeguimientoService _seguimiento;
    private readonly ArchivoService _archivos;

    public SocioController(VillaGymContext db, AccesoSocioService acceso, SeguimientoService seguimiento, ArchivoService archivos)
    {
        _db = db;
        _acceso = acceso;
        _seguimiento = seguimiento;
        _archivos = archivos;
    }

    private int UsuarioId => User.PersonaId();

    /// <summary>Pantalla de inicio: datos, estado de acceso, entradas de hoy y lo próximo que toca.</summary>
    [HttpGet("inicio")]
    public async Task<IActionResult> Inicio()
    {
        var u = await _db.Usuarios.AsNoTracking().FirstAsync(x => x.Id == UsuarioId);
        var acceso = await _acceso.EstadoAsync(u.Id);
        var hoy = Reloj.Hoy;
        var inicioMes = Reloj.InicioMes(hoy);
        var ultima = await _db.MedicionesSocio.AsNoTracking().Where(m => m.UsuarioId == u.Id)
            .OrderByDescending(m => m.Fecha).ThenByDescending(m => m.Id)
            .Select(m => new { m.Fecha, m.PesoKg, m.Imc }).FirstOrDefaultAsync();

        object? rutina = null;
        if (acceso.Completo)
        {
            var r = await _db.Rutinas.AsNoTracking().Where(x => x.UsuarioId == u.Id && x.Activa)
                .Select(x => new { x.Id, x.Nombre, x.Dias }).FirstOrDefaultAsync();
            if (r is not null)
            {
                var ult = await _db.RutinasCompletadas.Where(c => c.RutinaId == r.Id)
                    .OrderByDescending(c => c.Fecha).ThenByDescending(c => c.Id).Select(c => new { c.Dia, c.Fecha }).FirstOrDefaultAsync();
                rutina = new { r.Id, r.Nombre, r.Dias, DiaSugerido = ult is null ? 1 : ult.Dia % r.Dias + 1, HechaHoy = ult?.Fecha == hoy };
            }
        }

        return Ok(new
        {
            u.Id, u.Codigo, u.Nombres, u.Apellidos, NombreCompleto = u.NombreCompleto, FotoId = u.FotoPerfilId,
            Acceso = acceso,
            WhatsAppRenovar = await EnlaceRenovarAsync(u, acceso),
            EntradasHoy = await _db.AsistenciasUsuarios.CountAsync(a => a.UsuarioId == u.Id && a.Fecha == hoy),
            MaxEntradas = AsistenciaService.MaxPorDia,
            EntradasMes = await _db.AsistenciasUsuarios.CountAsync(a => a.UsuarioId == u.Id && a.Fecha >= inicioMes),
            UltimaMedicion = ultima is null ? null : new { ultima.Fecha, ultima.PesoKg, ultima.Imc, CategoriaImc = SeguimientoService.CategoriaImc(ultima.Imc) },
            Rutina = rutina,
            RespuestasNuevas = await _db.Sugerencias.CountAsync(x => x.UsuarioId == u.Id && x.Estado == "respondida" && !x.RespuestaVista),
        });
    }

    /// <summary>Estado de acceso (para revisar en vivo si ya renovó).</summary>
    [HttpGet("acceso")]
    public Task<EstadoAcceso> Acceso() => _acceso.EstadoAsync(UsuarioId);

    /// <summary>Datos del carnet digital. El QR contiene solo el código, igual que el carnet impreso.</summary>
    [HttpGet("carnet")]
    public async Task<IActionResult> Carnet()
    {
        var u = await _db.Usuarios.AsNoTracking().FirstAsync(x => x.Id == UsuarioId);
        var acceso = await _acceso.EstadoAsync(u.Id);
        return Ok(new
        {
            u.Codigo, u.Nombres, u.Apellidos, NombreCompleto = u.NombreCompleto, FotoId = u.FotoPerfilId,
            u.FechaRegistro, u.FechaNacimiento, u.Telefono, u.Email,
            Qr = u.Codigo,
            Vence = acceso.Vence,
            Vigente = acceso.Vence >= Reloj.Hoy,
        });
    }

    /// <summary>Foto de perfil del socio (solo la suya).</summary>
    [HttpGet("foto")]
    public async Task<IActionResult> Foto()
    {
        var archivo = await _db.Usuarios.AsNoTracking().Where(u => u.Id == UsuarioId).Select(u => u.FotoPerfil).FirstOrDefaultAsync();
        if (archivo is null) return NotFound();
        var ruta = _archivos.RutaFisica(archivo.RutaRelativa);
        if (!System.IO.File.Exists(ruta)) return NotFound();
        Response.Headers.CacheControl = "private, max-age=3600";
        return PhysicalFile(ruta, archivo.TipoMime);
    }

    /// <summary>Mensualidad: plan actual, pagos (sin los anulados) y últimas entradas.</summary>
    [HttpGet("mensualidad")]
    public async Task<IActionResult> Mensualidad()
    {
        var id = UsuarioId;
        var u = await _db.Usuarios.AsNoTracking().FirstAsync(x => x.Id == id);
        var acceso = await _acceso.EstadoAsync(id);
        var hoy = Reloj.Hoy;
        var pagos = await _db.Inscripciones.AsNoTracking().Where(i => i.UsuarioId == id)
            .OrderByDescending(i => i.FechaInicio).ThenByDescending(i => i.Id)
            .Select(i => new
            {
                i.Id, i.FechaInicio, i.FechaFin, i.Meses, i.Monto, i.FechaRegistro,
                Plan = i.Plan != null ? i.Plan.Nombre : null,
                MetodoPago = _db.Movimientos.Where(m => m.InscripcionId == i.Id).Select(m => m.MetodoPago).FirstOrDefault(),
                Vigente = i.FechaInicio <= hoy && i.FechaFin >= hoy,
            })
            .ToListAsync();
        var entradas = await _db.AsistenciasUsuarios.AsNoTracking().Where(a => a.UsuarioId == id)
            .OrderByDescending(a => a.FechaHoraEntrada).Take(30)
            .Select(a => new { a.Id, a.Fecha, a.NumeroEntrada, Hora = a.FechaHoraEntrada })
            .ToListAsync();
        var planes = await _db.Planes.AsNoTracking().Where(p => p.Activo).OrderBy(p => p.Meses)
            .Select(p => new { p.Id, p.Nombre, p.Meses, p.Precio, p.Descripcion }).ToListAsync();

        return Ok(new
        {
            Acceso = acceso,
            PlanActual = pagos.FirstOrDefault(p => p.Vigente)?.Plan ?? pagos.FirstOrDefault()?.Plan,
            MiembroDesde = u.FechaRegistro,
            Pagos = pagos,
            TotalPagado = pagos.Sum(p => p.Monto),
            Entradas = entradas,
            EntradasHoy = entradas.Count(e => e.Fecha == hoy),
            MaxEntradas = AsistenciaService.MaxPorDia,
            TotalEntradas = await _db.AsistenciasUsuarios.CountAsync(a => a.UsuarioId == id),
            Planes = planes,
            WhatsAppRenovar = await EnlaceRenovarAsync(u, acceso),
        });
    }

    /// <summary>Historial de medidas (siempre visible: son datos del propio socio).</summary>
    [HttpGet("mediciones")]
    public Task<List<object>> Mediciones() => _seguimiento.MedicionesAsync(UsuarioId);

    /// <summary>El socio registra su propio peso o medidas (no oficiales).</summary>
    [HttpPost("mediciones")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> NuevaMedicion(MedicionDto dto)
    {
        var m = await _seguimiento.RegistrarMedicionAsync(UsuarioId, dto, null);
        return Ok(new { m.Id, mensaje = "Medición guardada." });
    }

    /// <summary>El socio solo borra las medidas que él mismo anotó (las oficiales no).</summary>
    [HttpDelete("mediciones/{id:int}")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> BorrarMedicion(int id)
    {
        var m = await _db.MedicionesSocio.FirstOrDefaultAsync(x => x.Id == id && x.UsuarioId == UsuarioId)
                ?? throw ReglaException.NoEncontrado("La medición");
        if (m.Origen != "socio") throw new ReglaException("Las mediciones del instructor no se pueden borrar desde la app.", StatusCodes.Status403Forbidden);
        _db.MedicionesSocio.Remove(m);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    /// <summary>Rutina activa asignada por el instructor.</summary>
    [HttpGet("rutina")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> Rutina() => Ok(new { rutina = await _seguimiento.RutinaActivaAsync(UsuarioId) });

    /// <summary>Marca un día de la rutina como completado hoy.</summary>
    [HttpPost("rutina/completar")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> Completar(CompletarDiaDto dto)
    {
        var r = await _db.Rutinas.FirstOrDefaultAsync(x => x.UsuarioId == UsuarioId && x.Activa)
                ?? throw new ReglaException("No tienes una rutina activa.", StatusCodes.Status404NotFound);
        if (dto.Dia > r.Dias) throw new ReglaException($"Tu rutina tiene {r.Dias} días.");
        _db.RutinasCompletadas.Add(new RutinaCompletada { RutinaId = r.Id, Dia = dto.Dia, Fecha = Reloj.Hoy, Sensacion = dto.Sensacion, FechaRegistro = Reloj.Ahora });
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = $"¡Día {dto.Dia} completado! Buen trabajo." });
    }

    /// <summary>Deshace el «completado» de hoy (por si se marcó por error).</summary>
    [HttpDelete("rutina/completar/{dia:int}")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> Deshacer(int dia)
    {
        var hoy = Reloj.Hoy;
        var c = await _db.RutinasCompletadas
            .FirstOrDefaultAsync(x => x.Rutina!.UsuarioId == UsuarioId && x.Rutina.Activa && x.Dia == dia && x.Fecha == hoy)
            ?? throw ReglaException.NoEncontrado("Ese día completado hoy");
        _db.RutinasCompletadas.Remove(c);
        await _db.SaveChangesAsync();
        return NoContent();
    }

    [HttpGet("metas")]
    [RequiereAccesoCompleto]
    public Task<List<object>> Metas() => _seguimiento.MetasAsync(UsuarioId);

    /// <summary>Nueva meta: el valor inicial es el actual (última medición o entradas del mes).</summary>
    [HttpPost("metas")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> NuevaMeta(NuevaMetaDto dto)
    {
        if (dto.Tipo is not ("peso" or "grasa" or "cintura" or "asistencia")) throw new ReglaException("Tipo de meta no válido.");
        if (dto.FechaLimite is { } f && f <= Reloj.Hoy) throw new ReglaException("La fecha límite debe ser posterior a hoy.");
        var actual = dto.Tipo == "asistencia" ? 0m : await _seguimiento.ValorActualAsync(UsuarioId, dto.Tipo)
            ?? throw new ReglaException($"Primero registra tu {SeguimientoService.NombreMeta(dto.Tipo).ToLower()} en «Progreso».");
        _db.MetasSocio.Add(new MetaSocio
        {
            UsuarioId = UsuarioId, Tipo = dto.Tipo, ValorInicial = actual, ValorObjetivo = Math.Round(dto.ValorObjetivo, 1),
            FechaLimite = dto.FechaLimite, FechaCreacion = Reloj.Ahora,
        });
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = "Meta creada. ¡A por ella!" });
    }

    [HttpPost("metas/{id:int}/cancelar")]
    [RequiereAccesoCompleto]
    public async Task<IActionResult> CancelarMeta(int id)
    {
        var m = await _db.MetasSocio.FirstOrDefaultAsync(x => x.Id == id && x.UsuarioId == UsuarioId && x.Estado == "activa")
                ?? throw ReglaException.NoEncontrado("La meta");
        m.Estado = "cancelada";
        await _db.SaveChangesAsync();
        return NoContent();
    }

    /// <summary>Enlace de WhatsApp a recepción con el mensaje para renovar.</summary>
    private async Task<string?> EnlaceRenovarAsync(Usuario u, EstadoAcceso acceso)
    {
        var numero = WhatsApp.Numero(await _db.Configuracion.AsNoTracking()
            .Where(c => c.Clave == "whatsapp_gimnasio").Select(c => c.Valor).FirstOrDefaultAsync());
        if (numero is null) return null;
        var texto = acceso.Vence is null
            ? $"Hola, soy {u.NombreCompleto} ({u.Codigo}). Quiero inscribirme en un plan."
            : $"Hola, soy {u.NombreCompleto} ({u.Codigo}). Quiero renovar mi plan (vence/venció el {acceso.Vence:dd/MM/yyyy}).";
        return $"https://wa.me/{numero}?text={Uri.EscapeDataString(texto)}";
    }
}
