using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record UsuarioDto(
    [Required(ErrorMessage = "Escribe los nombres."), StringLength(80, ErrorMessage = "Los nombres admiten hasta 80 letras.")] string Nombres,
    [Required(ErrorMessage = "Escribe los apellidos."), StringLength(80, ErrorMessage = "Los apellidos admiten hasta 80 letras.")] string Apellidos,
    [StringLength(20, ErrorMessage = "El teléfono admite hasta 20 caracteres.")] string? Telefono,
    [StringLength(120, ErrorMessage = "El correo admite hasta 120 caracteres.")] string? Email,
    DateOnly? FechaNacimiento);

public record NuevoUsuarioDto(
    [Required(ErrorMessage = "Escribe los nombres."), StringLength(80)] string Nombres,
    [Required(ErrorMessage = "Escribe los apellidos."), StringLength(80)] string Apellidos,
    [StringLength(20)] string? Telefono,
    [StringLength(120)] string? Email,
    DateOnly? FechaNacimiento,
    [Required(ErrorMessage = "Elige el plan que paga.")] int? PlanId,
    string? MetodoPago);

public record RenovarDto([Required(ErrorMessage = "Elige el plan que paga.")] int? PlanId, string? MetodoPago);

/// <summary>Estado de la mensualidad de un socio, listo para mostrar.</summary>
public record EstadoMensualidad(bool AlDia, DateOnly? Vence, int? Dias, string Texto)
{
    public static EstadoMensualidad De(DateOnly? vence, bool alDia, DateOnly hoy)
    {
        if (vence is null) return new(false, null, null, "Sin mensualidad pagada");
        var dias = vence.Value.DayNumber - hoy.DayNumber;
        var texto = !alDia
            ? (dias < 0 ? $"Venció hace {-dias} {(dias == -1 ? "día" : "días")}" : "Sin pago vigente")
            : dias == 0 ? "Vence hoy" : dias == 1 ? "Vence mañana" : $"Vence en {dias} días";
        return new(alDia, vence, dias, texto);
    }
}

/// <summary>
/// Socios del gimnasio: lista, ficha, alta con primer pago, edición, foto,
/// activar/desactivar, renovar mensualidad y registrar entradas.
/// </summary>
[ApiController]
[Route("api/usuarios")]
public class UsuariosController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly ArchivoService _archivos;
    private readonly MembresiaService _membresias;
    private readonly AsistenciaService _asistencias;

    public UsuariosController(VillaGymContext db, ArchivoService archivos, MembresiaService membresias, AsistenciaService asistencias)
    {
        _db = db;
        _archivos = archivos;
        _membresias = membresias;
        _asistencias = asistencias;
    }

    /// <summary>Lista paginada con búsqueda (código, nombre o teléfono) y filtro de estado.</summary>
    [HttpGet]
    public async Task<IActionResult> Lista(string? buscar, string? estado, [FromQuery] ParametrosPagina p)
    {
        await _membresias.ActualizarEstadosAsync();   // inactiva a los vencidos antes de listar
        var hoy = Reloj.Hoy;
        var q = _db.Usuarios.AsQueryable();
        if (buscar.Opcional() is { } b)
            q = q.Where(u => u.Codigo.Contains(b) || u.Nombres.Contains(b) || u.Apellidos.Contains(b)
                             || (u.Nombres + " " + u.Apellidos).Contains(b) || (u.Telefono != null && u.Telefono.Contains(b)));
        if (Valores.Estados.Contains(estado)) q = q.Where(u => u.Estado == estado);

        var pagina = await q.OrderBy(u => u.Apellidos).ThenBy(u => u.Nombres)
            .Select(u => new
            {
                u.Id, u.Codigo, u.Nombres, u.Apellidos, NombreCompleto = u.Nombres + " " + u.Apellidos,
                u.Telefono, u.Email, u.Estado, FotoId = u.FotoPerfilId,
                EntradasHoy = u.Asistencias.Count(a => a.Fecha == hoy),
                Vence = u.Inscripciones.Max(i => (DateOnly?)i.FechaFin),
                AlDia = u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy),
            })
            .PaginarAsync(p);

        // Indicadores de todo el filtro (no solo de la página)
        pagina.Resumen = new
        {
            Total = pagina.Total,
            Activos = await q.CountAsync(u => u.Estado == "activo"),
            Inactivos = await q.CountAsync(u => u.Estado != "activo"),
            VinieronHoy = await q.CountAsync(u => u.Asistencias.Any(a => a.Fecha == hoy)),
            Vencidos = await q.CountAsync(u => !u.Inscripciones.Any(i => i.FechaInicio <= hoy && i.FechaFin >= hoy)),
            EnLimite = await q.CountAsync(u => u.Asistencias.Count(a => a.Fecha == hoy) >= AsistenciaService.MaxPorDia),
        };
        return Ok(pagina);
    }

    /// <summary>Ficha del socio: datos, mensualidad, pagos (incluidos anulados), entradas y WhatsApp.</summary>
    [HttpGet("{id:int}")]
    public async Task<IActionResult> Ficha(int id)
    {
        var u = await _db.Usuarios.AsNoTracking()
            .Include(x => x.RegistradoPorAdmin)
            .FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("El socio");
        var hoy = Reloj.Hoy;
        var vence = await _membresias.UltimoFinAsync(id);
        var alDia = await _membresias.EstaAlDiaAsync(id);

        var pagos = await _db.Inscripciones.IgnoreQueryFilters().AsNoTracking()
            .Where(i => i.UsuarioId == id)
            .OrderByDescending(i => i.FechaInicio).ThenByDescending(i => i.Id)
            .Select(i => new
            {
                i.Id, i.FechaInicio, i.FechaFin, i.Meses, i.Monto, i.FechaRegistro, i.Anulada,
                Plan = i.Plan != null ? i.Plan.Nombre : null,
                RegistradoPor = i.RegistradoPorAdmin!.NombreCompleto,
                Movimiento = _db.Movimientos.Where(m => m.InscripcionId == i.Id)
                    .Select(m => new
                    {
                        m.Id, m.MetodoPago, m.Anulado, m.MotivoAnulacion, m.FechaAnulacion,
                        AnuladoPor = m.AnuladoPorAdmin != null ? m.AnuladoPorAdmin.NombreCompleto : null,
                    }).FirstOrDefault(),
            })
            .ToListAsync();

        var entradas = await _db.AsistenciasUsuarios.AsNoTracking()
            .Where(a => a.UsuarioId == id)
            .OrderByDescending(a => a.FechaHoraEntrada).Take(30)
            .Select(a => new { a.Id, a.Fecha, a.NumeroEntrada, Hora = a.FechaHoraEntrada, RegistradoPor = a.RegistradoPorAdmin!.NombreCompleto })
            .ToListAsync();

        return Ok(new
        {
            u.Id, u.Codigo, u.Nombres, u.Apellidos, NombreCompleto = u.NombreCompleto, u.Telefono, u.Email,
            u.FechaNacimiento, u.Estado, FotoId = u.FotoPerfilId, u.FechaRegistro,
            RegistradoPor = u.RegistradoPorAdmin?.NombreCompleto,
            Mensualidad = EstadoMensualidad.De(vence, alDia, hoy),
            WhatsApp = WhatsApp.Enlace(u.Telefono, u.Nombres, vence),
            EntradasHoy = entradas.Count(e => e.Fecha == hoy),
            TotalEntradas = await _db.AsistenciasUsuarios.CountAsync(a => a.UsuarioId == id),
            Pagos = pagos,
            Entradas = entradas,
        });
    }

    /// <summary>Entradas del socio, paginadas (historial completo).</summary>
    [HttpGet("{id:int}/entradas")]
    public async Task<IActionResult> Entradas(int id, [FromQuery] ParametrosPagina p) =>
        Ok(await _db.AsistenciasUsuarios.AsNoTracking()
            .Where(a => a.UsuarioId == id)
            .OrderByDescending(a => a.FechaHoraEntrada)
            .Select(a => new { a.Id, a.Fecha, a.NumeroEntrada, Hora = a.FechaHoraEntrada, RegistradoPor = a.RegistradoPorAdmin!.NombreCompleto })
            .PaginarAsync(p));

    /// <summary>Código que tendrá el próximo socio (solo informativo: se asigna al guardar).</summary>
    [HttpGet("siguiente-codigo")]
    public async Task<IActionResult> SiguienteCodigo() => Ok(new { codigo = await SiguienteCodigoAsync() });

    /// <summary>Alta de socio con su primer pago: queda activo y el cobro entra al libro de caja.</summary>
    [HttpPost]
    public async Task<IActionResult> Crear(NuevoUsuarioDto dto)
    {
        ValidarEmail(dto.Email);
        var plan = await _membresias.PlanAsync(dto.PlanId);
        var cuentaId = User.CuentaId();

        var usuario = new Usuario
        {
            Nombres = dto.Nombres.Trim(),
            Apellidos = dto.Apellidos.Trim(),
            Telefono = dto.Telefono.Opcional(),
            Email = dto.Email.Opcional(),
            FechaNacimiento = dto.FechaNacimiento,
            Estado = "activo",
            RegistradoPor = cuentaId,
            FechaRegistro = Reloj.Ahora,
        };
        var primerPago = MembresiaService.NuevoPeriodo(null, plan, cuentaId);
        usuario.Inscripciones.Add(primerPago);
        _db.Usuarios.Add(usuario);
        var cobro = MembresiaService.IngresoDe(primerPago, usuario, dto.MetodoPago, cuentaId);
        _db.Movimientos.Add(cobro);

        // Si otra recepción registró a alguien en el mismo instante, uq_usuario_codigo
        // rechaza el código repetido: se toma el siguiente y se reintenta.
        for (var intento = 1; ; intento++)
        {
            usuario.Codigo = await SiguienteCodigoAsync();
            // El concepto del cobro lleva el código: se arma con el definitivo
            cobro.Concepto = MembresiaService.IngresoDe(primerPago, usuario, dto.MetodoPago, cuentaId).Concepto;
            try { await _db.SaveChangesAsync(); break; }
            catch (DbUpdateException ex) when (intento < 3 && ErroresBd.Es(ex, "uq_usuario_codigo")) { }
        }

        return CreatedAtAction(nameof(Ficha), new { id = usuario.Id }, new
        {
            usuario.Id,
            usuario.Codigo,
            Mensaje = $"{usuario.NombreCompleto} registrado con el código {usuario.Codigo}: pagó el plan {plan.Nombre} (Bs {primerPago.Monto:0.##}), al día hasta el {primerPago.FechaFin:dd/MM/yyyy}.",
        });
    }

    /// <summary>Edita los datos del socio. El código no se edita.</summary>
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Editar(int id, UsuarioDto dto)
    {
        ValidarEmail(dto.Email);
        var u = await _db.Usuarios.FindAsync(id) ?? throw ReglaException.NoEncontrado("El socio");
        u.Nombres = dto.Nombres.Trim();
        u.Apellidos = dto.Apellidos.Trim();
        u.Telefono = dto.Telefono.Opcional();
        u.Email = dto.Email.Opcional();
        u.FechaNacimiento = dto.FechaNacimiento;
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = "Datos actualizados." });
    }

    /// <summary>Cambia la foto del socio (JPG o PNG hasta 5 MB). La anterior queda como historial.</summary>
    [HttpPut("{id:int}/foto")]
    [Consumes("multipart/form-data")]
    public async Task<IActionResult> Foto(int id, IFormFile foto)
    {
        var u = await _db.Usuarios.FindAsync(id) ?? throw ReglaException.NoEncontrado("El socio");
        _archivos.Validar(foto, soloImagenes: true);
        var archivo = await _archivos.GuardarAsync(foto, Valores.FotoUsuario, User.CuentaId());
        try
        {
            u.FotoPerfil = archivo;
            await _db.SaveChangesAsync();
        }
        catch
        {
            _archivos.EliminarFisico(archivo);
            throw;
        }
        return Ok(new { fotoId = archivo.Id, mensaje = "Foto actualizada." });
    }

    /// <summary>Activa o desactiva al socio. Para activarlo debe tener la mensualidad al día.</summary>
    [HttpPost("{id:int}/estado")]
    public async Task<IActionResult> CambiarEstado(int id)
    {
        var u = await _db.Usuarios.FindAsync(id) ?? throw ReglaException.NoEncontrado("El socio");
        if (u.Estado != "activo" && !await _membresias.EstaAlDiaAsync(id))
            throw new ReglaException($"La mensualidad de {u.NombreCompleto} está vencida. Registra su pago para activarlo.");
        u.Estado = u.Estado == "activo" ? "inactivo" : "activo";
        await _db.SaveChangesAsync();
        return Ok(new { estado = u.Estado, mensaje = $"{u.NombreCompleto} ahora está {u.Estado}." });
    }

    /// <summary>
    /// Cobra un plan y deja al socio activo en un toque. Si aún está al día, los meses
    /// nuevos empiezan el día siguiente a su vencimiento (no pierde días).
    /// </summary>
    [HttpPost("{id:int}/renovar")]
    public async Task<IActionResult> Renovar(int id, RenovarDto dto)
    {
        var u = await _db.Usuarios.FindAsync(id) ?? throw ReglaException.NoEncontrado("El socio");
        var plan = await _membresias.PlanAsync(dto.PlanId);
        var p = await _membresias.RenovarAsync(u, plan, User.CuentaId(), dto.MetodoPago);
        return Ok(new
        {
            inscripcionId = p.Id,
            p.FechaInicio,
            p.FechaFin,
            p.Monto,
            mensaje = $"{u.NombreCompleto} activo: pagó el plan {plan.Nombre} (Bs {p.Monto:0.##}), al día hasta el {p.FechaFin:dd/MM/yyyy}.",
        });
    }

    /// <summary>Registra una entrada del socio (máximo 3 por día).</summary>
    [HttpPost("{id:int}/entrada")]
    public async Task<ActionResult<EntradaRegistrada>> Entrada(int id) =>
        await _asistencias.RegistrarAsync(id, User.CuentaId());

    /// <summary>
    /// Siguiente código libre con el formato U-0001: toma el número más alto de los
    /// códigos que empiezan con «U-» y le suma uno.
    /// </summary>
    private async Task<string> SiguienteCodigoAsync()
    {
        var codigos = await _db.Usuarios.Where(u => u.Codigo.StartsWith("U-")).Select(u => u.Codigo).ToListAsync();
        var mayor = codigos.Select(c => int.TryParse(c[2..], out var n) ? n : 0).DefaultIfEmpty(0).Max();
        return $"U-{mayor + 1:D4}";
    }

    private static void ValidarEmail(string? email)
    {
        if (email.Opcional() is { } e && !new EmailAddressAttribute().IsValid(e))
            throw new ReglaException("El correo no es válido.");
    }
}
