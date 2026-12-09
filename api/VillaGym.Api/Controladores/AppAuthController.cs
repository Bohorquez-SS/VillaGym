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

public record LoginAppDto(
    [Required(ErrorMessage = "Indica si entras como socio o como instructor.")] string Tipo,
    [Required(ErrorMessage = "Escribe tu código o usuario.")] string Usuario,
    [Required(ErrorMessage = "Escribe tu contraseña.")] string Contrasena,
    string? Dispositivo);

public record SesionAppDto(string AccessToken, DateTime ExpiraAcceso, string RefreshToken, DateTime ExpiraRefresh, PerfilApp Perfil);

/// <summary>
/// Inicio de sesión de la app móvil: el socio entra con su código (U-0001) o su correo;
/// el instructor con su usuario. Mismo bloqueo que la web: 5 intentos, 15 minutos.
/// El refresh token viaja en el cuerpo (la app lo guarda cifrado en el celular).
/// </summary>
[ApiController]
[Route("api/app")]
[Authorize(Roles = RolesApp.Socio + "," + RolesApp.Instructor)]
public class AppAuthController : ControllerBase
{
    /// <summary>Código para que la app pruebe el login del personal (administración/recepción).</summary>
    public const string NoEsInstructor = "no_es_instructor";

    private readonly VillaGymContext _db;
    private readonly TokenAppService _tokens;
    private readonly PasswordHasher<object> _hasher = new();

    public AppAuthController(VillaGymContext db, TokenAppService tokens)
    {
        _db = db;
        _tokens = tokens;
    }

    [AllowAnonymous]
    [HttpPost("login")]
    public async Task<ActionResult<SesionAppDto>> Login(LoginAppDto dto)
    {
        var ingreso = dto.Usuario.Trim();
        var minus = ingreso.ToLower();
        PerfilApp perfil;

        if (dto.Tipo == TiposCuenta.Socio)
        {
            var codigo = ingreso.ToUpperInvariant();
            var cuenta = await _db.CuentasSocio.Include(c => c.Usuario)
                .FirstOrDefaultAsync(c => c.Activo && (c.Usuario!.Codigo == codigo || (c.Usuario.Email != null && c.Usuario.Email.ToLower() == minus)));
            await VerificarAsync(cuenta, dto.Contrasena, "Código, correo o contraseña incorrectos.");
            perfil = TokenAppService.PerfilDe(cuenta!, cuenta!.Usuario!);
        }
        else if (dto.Tipo == TiposCuenta.Instructor)
        {
            var cuenta = await _db.CuentasInstructor.Include(c => c.Personal)
                .FirstOrDefaultAsync(c => c.Activo && c.NombreUsuario == ingreso && c.Personal!.Estado == "activo");
            if (cuenta is null && await _db.Administradores.AnyAsync(a => a.Activo && (a.NombreUsuario == ingreso || a.Email.ToLower() == minus)))
                throw new ReglaException("Esta cuenta es de administración o recepción.", StatusCodes.Status401Unauthorized, NoEsInstructor);
            await VerificarAsync(cuenta, dto.Contrasena, "Usuario o contraseña incorrectos.");
            perfil = TokenAppService.PerfilDe(cuenta!, cuenta!.Personal!);
        }
        else throw new ReglaException("Tipo de cuenta no válido.");

        var t = await _tokens.EmitirAsync(perfil, dto.Dispositivo ?? Request.Headers.UserAgent.ToString());
        return new SesionAppDto(t.AccessToken, t.ExpiraAcceso, t.RefreshToken, t.ExpiraRefresh, perfil);
    }

    /// <summary>Misma regla de bloqueo que el login del personal.</summary>
    private async Task VerificarAsync(ICuentaApp? cuenta, string contrasena, string incorrecto)
    {
        var ahora = Reloj.Ahora;
        if (cuenta?.BloqueadoHasta is { } hasta && hasta > ahora)
        {
            var minutos = (int)Math.Ceiling((hasta - ahora).TotalMinutes);
            throw new ReglaException($"Demasiados intentos fallidos. La cuenta está bloqueada; inténtalo en {minutos} {(minutos == 1 ? "minuto" : "minutos")}.",
                StatusCodes.Status423Locked);
        }

        var resultado = cuenta is null
            ? PasswordVerificationResult.Failed
            : _hasher.VerifyHashedPassword(cuenta, cuenta.HashContrasena, contrasena);

        if (resultado == PasswordVerificationResult.Failed)
        {
            if (cuenta is not null)
            {
                cuenta.IntentosFallidos++;
                if (cuenta.IntentosFallidos >= Contrasenas.MaxIntentos)
                {
                    cuenta.IntentosFallidos = 0;
                    cuenta.BloqueadoHasta = ahora.Add(Contrasenas.Bloqueo);
                }
                await _db.SaveChangesAsync();
                if (cuenta.BloqueadoHasta > ahora)
                    throw new ReglaException($"Demasiados intentos fallidos. La cuenta quedó bloqueada {Contrasenas.Bloqueo.TotalMinutes:0} minutos.",
                        StatusCodes.Status423Locked);
                var quedan = Contrasenas.MaxIntentos - cuenta.IntentosFallidos;
                if (quedan <= 2)
                    throw new ReglaException($"{incorrecto} Te {(quedan == 1 ? "queda 1 intento" : $"quedan {quedan} intentos")} antes del bloqueo.",
                        StatusCodes.Status401Unauthorized);
            }
            throw new ReglaException(incorrecto, StatusCodes.Status401Unauthorized);
        }

        cuenta!.IntentosFallidos = 0;
        cuenta.BloqueadoHasta = null;
        cuenta.UltimoAcceso = ahora;
        if (resultado == PasswordVerificationResult.SuccessRehashNeeded)
            cuenta.HashContrasena = _hasher.HashPassword(cuenta, contrasena);
        await _db.SaveChangesAsync();
    }

    [AllowAnonymous]
    [HttpPost("renovar")]
    public async Task<ActionResult<SesionAppDto>> Renovar(RefreshDto dto)
    {
        var r = string.IsNullOrEmpty(dto.RefreshToken) ? null : await _tokens.RenovarAsync(dto.RefreshToken);
        if (r is null) throw new ReglaException("Tu sesión terminó. Vuelve a iniciar sesión.", StatusCodes.Status401Unauthorized);
        var (perfil, t) = r.Value;
        return new SesionAppDto(t.AccessToken, t.ExpiraAcceso, t.RefreshToken, t.ExpiraRefresh, perfil);
    }

    [AllowAnonymous]
    [HttpPost("salir")]
    public async Task<IActionResult> Salir(RefreshDto dto)
    {
        if (!string.IsNullOrEmpty(dto.RefreshToken)) await _tokens.RevocarAsync(dto.RefreshToken);
        return NoContent();
    }

    /// <summary>Perfil actual (nombre y foto al día).</summary>
    [HttpGet("yo")]
    public async Task<ActionResult<PerfilApp>> Yo()
    {
        var id = User.CuentaId();
        if (User.TipoCuenta() == TiposCuenta.Socio)
        {
            var c = await _db.CuentasSocio.AsNoTracking().Include(x => x.Usuario).FirstAsync(x => x.Id == id);
            return TokenAppService.PerfilDe(c, c.Usuario!);
        }
        var i = await _db.CuentasInstructor.AsNoTracking().Include(x => x.Personal).FirstAsync(x => x.Id == id);
        return TokenAppService.PerfilDe(i, i.Personal!);
    }

    /// <summary>Cambia la contraseña propia (obligatorio la primera vez si es temporal).</summary>
    [HttpPost("contrasena")]
    public async Task<IActionResult> CambiarContrasena(CambiarContrasenaDto dto)
    {
        ICuentaApp cuenta = User.TipoCuenta() == TiposCuenta.Socio
            ? await _db.CuentasSocio.FirstAsync(c => c.Id == User.CuentaId())
            : await _db.CuentasInstructor.FirstAsync(c => c.Id == User.CuentaId());
        if (_hasher.VerifyHashedPassword(cuenta, cuenta.HashContrasena, dto.Actual) == PasswordVerificationResult.Failed)
            throw new ReglaException("La contraseña actual no es correcta.");
        if (Contrasenas.Validar(dto.Nueva) is { } error) throw new ReglaException(error);
        if (dto.Nueva == dto.Actual) throw new ReglaException("La nueva contraseña debe ser distinta de la actual.");

        cuenta.HashContrasena = _hasher.HashPassword(cuenta, dto.Nueva);
        if (cuenta is CuentaSocio cs) cs.DebeCambiar = false;
        await _db.SaveChangesAsync();
        if (cuenta is CuentaSocio) await _tokens.RevocarTodasSocioAsync(cuenta.Id, dto.RefreshToken);
        else await _tokens.RevocarTodasInstructorAsync(cuenta.Id, dto.RefreshToken);
        return Ok(new { mensaje = "Contraseña actualizada. Tus otras sesiones se cerraron." });
    }
}
