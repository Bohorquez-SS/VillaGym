using System.ComponentModel.DataAnnotations;
using System.Security.Cryptography;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record NuevoInstructorDto(
    int PersonalId,
    [Required(ErrorMessage = "Escribe el usuario.")][MinLength(3, ErrorMessage = "El usuario debe tener al menos 3 caracteres.")][MaxLength(50)] string Usuario,
    [Required(ErrorMessage = "Escribe la contraseña.")] string Contrasena);

public record ContrasenaDto([Required(ErrorMessage = "Escribe la contraseña.")] string Contrasena);

public record ConfigAppDto(
    [Range(0, 30, ErrorMessage = "Los días de gracia van de 0 a 30.")] int DiasGracia,
    string? WhatsAppGimnasio);

/// <summary>
/// Desde la web: recepción activa la app de un socio (contraseña temporal que el socio
/// cambia al entrar) y el administrador gestiona las cuentas de instructor y los días de gracia.
/// </summary>
[ApiController]
public class AppCuentasController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly TokenAppService _tokens;
    private readonly AccesoSocioService _acceso;
    private readonly PasswordHasher<object> _hasher = new();

    public AppCuentasController(VillaGymContext db, TokenAppService tokens, AccesoSocioService acceso)
    {
        _db = db;
        _tokens = tokens;
        _acceso = acceso;
    }

    // ---------------------------------------------------------------- socios (recepción y admin)

    /// <summary>Estado de la cuenta de la app del socio (null si no la tiene).</summary>
    [HttpGet("api/usuarios/{id:int}/app")]
    public async Task<IActionResult> CuentaSocio(int id)
    {
        if (!await _db.Usuarios.AnyAsync(u => u.Id == id)) throw ReglaException.NoEncontrado("El socio");
        var c = await _db.CuentasSocio.AsNoTracking().FirstOrDefaultAsync(x => x.UsuarioId == id);
        return Ok(new
        {
            cuenta = c is null ? null : new
            {
                c.Activo, c.DebeCambiar, c.UltimoAcceso, c.FechaCreacion,
                Bloqueada = c.BloqueadoHasta > Reloj.Ahora,
                c.BloqueadoHasta,
            },
            acceso = await _acceso.EstadoAsync(id),
        });
    }

    /// <summary>
    /// Activa la app del socio o le da una contraseña temporal nueva (si la olvidó).
    /// La contraseña se muestra UNA sola vez para entregársela al socio.
    /// </summary>
    [HttpPost("api/usuarios/{id:int}/app")]
    public async Task<IActionResult> ActivarSocio(int id)
    {
        var u = await _db.Usuarios.FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("El socio");
        var temporal = Temporal();
        var c = await _db.CuentasSocio.FirstOrDefaultAsync(x => x.UsuarioId == id);
        var nueva = c is null;
        if (c is null)
        {
            c = new CuentaSocio { UsuarioId = id, CreadaPor = User.CuentaId(), FechaCreacion = Reloj.Ahora };
            _db.CuentasSocio.Add(c);
        }
        c.HashContrasena = _hasher.HashPassword(c, temporal);
        c.DebeCambiar = true;
        c.Activo = true;
        c.IntentosFallidos = 0;
        c.BloqueadoHasta = null;
        await _db.SaveChangesAsync();
        if (!nueva) await _tokens.RevocarTodasSocioAsync(c.Id);

        return Ok(new
        {
            codigo = u.Codigo,
            contrasenaTemporal = temporal,
            mensaje = nueva
                ? $"App activada. {u.Nombres} entra con su código {u.Codigo} y la contraseña temporal; al entrar elige la suya."
                : $"Contraseña restablecida. {u.Nombres} entra con la temporal y elige una nueva.",
        });
    }

    /// <summary>Desactiva o reactiva la app del socio (desactivar cierra sus sesiones al instante).</summary>
    [HttpPost("api/usuarios/{id:int}/app/estado")]
    public async Task<IActionResult> EstadoSocio(int id)
    {
        var c = await _db.CuentasSocio.FirstOrDefaultAsync(x => x.UsuarioId == id) ?? throw ReglaException.NoEncontrado("La cuenta de la app");
        c.Activo = !c.Activo;
        await _db.SaveChangesAsync();
        if (!c.Activo) await _tokens.RevocarTodasSocioAsync(c.Id);
        return Ok(new { c.Activo, mensaje = c.Activo ? "App del socio reactivada." : "App del socio desactivada." });
    }

    /// <summary>Contraseña temporal legible: 4 letras y 4 números (sin letras que se confundan).</summary>
    private static string Temporal()
    {
        const string letras = "abcdefghjkmnpqrstuvwxyz";
        Span<char> c = stackalloc char[8];
        for (var i = 0; i < 4; i++) c[i] = letras[RandomNumberGenerator.GetInt32(letras.Length)];
        for (var i = 4; i < 8; i++) c[i] = (char)('0' + RandomNumberGenerator.GetInt32(10));
        return new string(c);
    }

    // ---------------------------------------------------------------- instructores (solo admin)

    /// <summary>Personal activo con su cuenta de instructor (si tiene). Los coaches primero.</summary>
    [HttpGet("api/instructores")]
    [Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Instructores() =>
        Ok(await _db.Personal.AsNoTracking().Where(p => p.Estado == "activo")
            .OrderBy(p => p.Categoria!.Nombre == "Coach" ? 0 : 1).ThenBy(p => p.Nombres)
            .Select(p => new
            {
                PersonalId = p.Id, p.Codigo, Nombre = p.Nombres + " " + p.Apellidos, Categoria = p.Categoria!.Nombre, FotoId = p.FotoPerfilId,
                Cuenta = _db.CuentasInstructor.Where(c => c.PersonalId == p.Id)
                    .Select(c => new { c.Id, c.NombreUsuario, c.Activo, c.UltimoAcceso, Bloqueada = c.BloqueadoHasta > Reloj.Ahora }).FirstOrDefault(),
                Rutinas = _db.Rutinas.Count(r => r.PersonalId == p.Id && r.Activa),
            })
            .ToListAsync());

    [HttpPost("api/instructores")]
    [Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> NuevoInstructor(NuevoInstructorDto dto)
    {
        var p = await _db.Personal.FirstOrDefaultAsync(x => x.Id == dto.PersonalId && x.Estado == "activo")
                ?? throw ReglaException.NoEncontrado("El empleado");
        var usuario = dto.Usuario.Trim();
        if (usuario.Any(char.IsWhiteSpace)) throw new ReglaException("El usuario no puede tener espacios.");
        if (await _db.Administradores.AnyAsync(a => a.NombreUsuario == usuario))
            throw ReglaException.Conflicto("Ese usuario ya lo usa una cuenta de administración o recepción.");
        if (Contrasenas.Validar(dto.Contrasena) is { } error) throw new ReglaException(error);

        var c = new CuentaInstructor { PersonalId = p.Id, NombreUsuario = usuario, CreadaPor = User.CuentaId(), FechaCreacion = Reloj.Ahora };
        c.HashContrasena = _hasher.HashPassword(c, dto.Contrasena);
        _db.CuentasInstructor.Add(c);
        await _db.SaveChangesAsync();
        return Ok(new { c.Id, mensaje = $"{p.Nombres} ya puede entrar a la app como instructor con el usuario «{usuario}»." });
    }

    [HttpPost("api/instructores/{id:int}/contrasena")]
    [Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> ContrasenaInstructor(int id, ContrasenaDto dto)
    {
        var c = await _db.CuentasInstructor.FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("La cuenta");
        if (Contrasenas.Validar(dto.Contrasena) is { } error) throw new ReglaException(error);
        c.HashContrasena = _hasher.HashPassword(c, dto.Contrasena);
        c.IntentosFallidos = 0;
        c.BloqueadoHasta = null;
        await _db.SaveChangesAsync();
        await _tokens.RevocarTodasInstructorAsync(c.Id);
        return Ok(new { mensaje = "Contraseña restablecida y cuenta desbloqueada." });
    }

    [HttpPost("api/instructores/{id:int}/estado")]
    [Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> EstadoInstructor(int id)
    {
        var c = await _db.CuentasInstructor.FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("La cuenta");
        c.Activo = !c.Activo;
        await _db.SaveChangesAsync();
        if (!c.Activo) await _tokens.RevocarTodasInstructorAsync(c.Id);
        return Ok(new { c.Activo, mensaje = c.Activo ? "Cuenta de instructor reactivada." : "Cuenta de instructor desactivada." });
    }

    // ---------------------------------------------------------------- configuración de la app (admin)

    [HttpGet("api/configuracion/app")]
    public async Task<IActionResult> Configuracion()
    {
        var socios = await _db.CuentasSocio.CountAsync(c => c.Activo);
        return Ok(new
        {
            diasGracia = await _acceso.DiasGraciaAsync(),
            whatsAppGimnasio = await _db.Configuracion.Where(c => c.Clave == "whatsapp_gimnasio").Select(c => c.Valor).FirstOrDefaultAsync(),
            sociosConApp = socios,
        });
    }

    [HttpPut("api/configuracion/app")]
    [Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> GuardarConfiguracion(ConfigAppDto dto)
    {
        var whatsapp = dto.WhatsAppGimnasio.Opcional();
        if (whatsapp is not null && WhatsApp.Numero(whatsapp) is null)
            throw new ReglaException("El número de WhatsApp no es válido (ej.: 70012345).");
        await Guardar(AccesoSocioService.ClaveDiasGracia, dto.DiasGracia.ToString(), "Días que la app del socio sigue completa después de vencer la mensualidad");
        if (whatsapp is not null)
            await Guardar("whatsapp_gimnasio", WhatsApp.Numero(whatsapp)!, "Número de WhatsApp de recepción para que el socio pida renovar");
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = "Configuración de la app guardada." });
    }

    private async Task Guardar(string clave, string valor, string descripcion)
    {
        var c = await _db.Configuracion.FirstOrDefaultAsync(x => x.Clave == clave);
        if (c is null) _db.Configuracion.Add(c = new Configuracion { Clave = clave, Descripcion = descripcion });
        c.Valor = valor;
        c.FechaCambio = Reloj.Ahora;
        c.CambiadoPor = User.CuentaId();
    }
}
