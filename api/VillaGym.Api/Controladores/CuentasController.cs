using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record CuentaFormDto(
    [Required(ErrorMessage = "Escribe el usuario."), StringLength(50, ErrorMessage = "El usuario admite hasta 50 caracteres.")] string Usuario,
    [Required(ErrorMessage = "Escribe el nombre completo."), StringLength(120)] string NombreCompleto,
    [Required(ErrorMessage = "Escribe el correo."), StringLength(120), EmailAddress(ErrorMessage = "El correo no es válido.")] string Email,
    [Required(ErrorMessage = "Elige el rol.")] string Rol,
    bool Activo = true,
    string? Contrasena = null);

public record RestablecerDto([Required(ErrorMessage = "Escribe la contraseña nueva.")] string Nueva);

/// <summary>
/// Cuentas de acceso (solo administradores): crear, cambiar rol, desactivar, restablecer
/// contraseña y desbloquear. Nadie se desactiva ni se cambia el rol a sí mismo, y siempre
/// queda al menos un administrador activo (trg_admin_siempre_uno). Las cuentas no se borran.
/// </summary>
[ApiController]
[Route("api/cuentas")]
[Authorize(Roles = Roles.Administrador)]
public class CuentasController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly TokenService _tokens;
    private readonly PasswordHasher<Administrador> _hasher = new();

    public CuentasController(VillaGymContext db, TokenService tokens)
    {
        _db = db;
        _tokens = tokens;
    }

    [HttpGet]
    public async Task<IActionResult> Lista(string? buscar, [FromQuery] ParametrosPagina p)
    {
        var ahora = Reloj.Ahora;
        var q = _db.Administradores.AsQueryable();
        if (buscar.Opcional() is { } b)
            q = q.Where(a => a.NombreUsuario.Contains(b) || a.NombreCompleto.Contains(b) || a.Email.Contains(b));
        var pagina = await q.OrderByDescending(a => a.Activo).ThenBy(a => a.Rol).ThenBy(a => a.NombreCompleto)
            .Select(a => new
            {
                a.Id, Usuario = a.NombreUsuario, a.NombreCompleto, a.Email, a.Rol, a.Activo, a.FechaCreacion, a.UltimoAcceso,
                a.IntentosFallidos, a.BloqueadoHasta, Bloqueada = a.BloqueadoHasta != null && a.BloqueadoHasta > ahora,
            })
            .PaginarAsync(p);
        pagina.Resumen = new
        {
            Administradores = await _db.Administradores.CountAsync(a => a.Activo && a.Rol == Roles.Administrador),
            Recepcion = await _db.Administradores.CountAsync(a => a.Activo && a.Rol == Roles.Recepcion),
            Inactivas = await _db.Administradores.CountAsync(a => !a.Activo),
            Bloqueadas = await _db.Administradores.CountAsync(a => a.BloqueadoHasta != null && a.BloqueadoHasta > ahora),
        };
        return Ok(pagina);
    }

    [HttpPost]
    public async Task<IActionResult> Crear(CuentaFormDto dto)
    {
        if (!Roles.Todos.Contains(dto.Rol)) throw new ReglaException("Rol no válido.");
        if (Contrasenas.Validar(dto.Contrasena) is { } error) throw new ReglaException(error);
        var cuenta = new Administrador { FechaCreacion = Reloj.Ahora };
        Copiar(dto, cuenta);
        // El usuario no puede repetirse con un instructor (la app distingue por el usuario)
        if (await _db.CuentasInstructor.AnyAsync(c => c.NombreUsuario == cuenta.NombreUsuario))
            throw ReglaException.Conflicto("Ese usuario ya lo usa una cuenta de instructor.");
        cuenta.HashContrasena = _hasher.HashPassword(cuenta, dto.Contrasena!);
        _db.Administradores.Add(cuenta);
        await _db.SaveChangesAsync();
        return Ok(new { cuenta.Id, mensaje = $"Cuenta «{cuenta.NombreUsuario}» creada ({Roles.Nombre(cuenta.Rol)})." });
    }

    [HttpPut("{id:int}")]
    public async Task<IActionResult> Editar(int id, CuentaFormDto dto)
    {
        var cuenta = await _db.Administradores.FindAsync(id) ?? throw ReglaException.NoEncontrado("La cuenta");
        if (!Roles.Todos.Contains(dto.Rol)) throw new ReglaException("Rol no válido.");
        if (id == User.CuentaId())
        {
            if (!dto.Activo) throw new ReglaException("No puedes desactivar tu propia cuenta.");
            if (dto.Rol != cuenta.Rol) throw new ReglaException("No puedes cambiar tu propio rol.");
        }
        var seDesactiva = cuenta.Activo && !dto.Activo;
        Copiar(dto, cuenta);
        await _db.SaveChangesAsync();   // trg_admin_siempre_uno revisa que quede un administrador activo
        if (seDesactiva) await _tokens.RevocarTodasAsync(id);   // su próxima petición ya devuelve 401
        return Ok(new { mensaje = $"Cuenta «{cuenta.NombreUsuario}» actualizada." });
    }

    /// <summary>Pone una contraseña nueva, quita el bloqueo y cierra las sesiones de esa cuenta.</summary>
    [HttpPost("{id:int}/restablecer")]
    public async Task<IActionResult> Restablecer(int id, RestablecerDto dto)
    {
        var cuenta = await _db.Administradores.FindAsync(id) ?? throw ReglaException.NoEncontrado("La cuenta");
        if (Contrasenas.Validar(dto.Nueva) is { } error) throw new ReglaException(error);
        cuenta.HashContrasena = _hasher.HashPassword(cuenta, dto.Nueva);
        cuenta.IntentosFallidos = 0;
        cuenta.BloqueadoHasta = null;
        await _db.SaveChangesAsync();
        await _tokens.RevocarTodasAsync(id);
        return Ok(new { mensaje = $"Contraseña de «{cuenta.NombreUsuario}» restablecida. Entrégasela en persona." });
    }

    /// <summary>Quita el bloqueo por intentos fallidos sin cambiar la contraseña.</summary>
    [HttpPost("{id:int}/desbloquear")]
    public async Task<IActionResult> Desbloquear(int id)
    {
        var cuenta = await _db.Administradores.FindAsync(id) ?? throw ReglaException.NoEncontrado("La cuenta");
        cuenta.IntentosFallidos = 0;
        cuenta.BloqueadoHasta = null;
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = $"Cuenta «{cuenta.NombreUsuario}» desbloqueada." });
    }

    private static void Copiar(CuentaFormDto dto, Administrador a)
    {
        a.NombreUsuario = dto.Usuario.Trim();
        a.NombreCompleto = dto.NombreCompleto.Trim();
        a.Email = dto.Email.Trim().ToLowerInvariant();
        a.Rol = dto.Rol;
        a.Activo = dto.Activo;
    }
}
