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

public record LoginDto(
    [Required(ErrorMessage = "Escribe tu usuario o correo.")] string Usuario,
    [Required(ErrorMessage = "Escribe tu contraseña.")] string Contrasena,
    string? Dispositivo);

public record RefreshDto(string? RefreshToken);

public record CambiarContrasenaDto(
    [Required(ErrorMessage = "Escribe tu contraseña actual.")] string Actual,
    [Required(ErrorMessage = "Escribe la contraseña nueva.")] string Nueva,
    string? RefreshToken);

public record CuentaDto(int Id, string Usuario, string NombreCompleto, string Email, string Rol, string RolNombre)
{
    public static CuentaDto De(Administrador a) => new(a.Id, a.NombreUsuario, a.NombreCompleto, a.Email, a.Rol, Roles.Nombre(a.Rol));
}

public record SesionDto(string AccessToken, DateTime ExpiraAcceso, string RefreshToken, DateTime ExpiraRefresh, CuentaDto Cuenta);

/// <summary>
/// Inicio de sesión con usuario o correo, renovación del token y cambio de contraseña.
/// En el celular la app guarda el refresh token; en la web viaja en una cookie HttpOnly.
/// </summary>
[ApiController]
[Route("api/auth")]
public class AuthController : ControllerBase
{
    private const string CookieRefresh = "vg_refresh";

    /// <summary>Código para que la web indique que esa cuenta es de la app móvil (socio o coach).</summary>
    public const string CuentaDeLaApp = "cuenta_de_la_app";

    private readonly VillaGymContext _db;
    private readonly TokenService _tokens;
    private readonly PasswordHasher<Administrador> _hasher = new();

    public AuthController(VillaGymContext db, TokenService tokens)
    {
        _db = db;
        _tokens = tokens;
    }

    /// <summary>
    /// Inicia sesión. Tras 5 contraseñas incorrectas seguidas la cuenta queda bloqueada
    /// 15 minutos; un ingreso correcto vuelve el contador a 0.
    /// </summary>
    [AllowAnonymous]
    [HttpPost("login")]
    public async Task<ActionResult<SesionDto>> Login(LoginDto dto)
    {
        var ahora = Reloj.Ahora;
        var ingreso = dto.Usuario.Trim();
        var correo = ingreso.ToLower();
        // Usuario exacto o correo sin distinguir mayúsculas (ambos son únicos en la base)
        var cuenta = await _db.Administradores
            .FirstOrDefaultAsync(a => (a.NombreUsuario == ingreso || a.Email.ToLower() == correo) && a.Activo);

        // La web es solo para administración y recepción: a un coach o un socio
        // se le indica que entre por la app móvil (mismo criterio que «no_es_instructor»).
        if (cuenta is null)
        {
            var codigo = ingreso.ToUpperInvariant();
            var esDeLaApp = await _db.CuentasInstructor.AnyAsync(c => c.Activo && c.NombreUsuario == ingreso)
                || await _db.CuentasSocio.AnyAsync(c => c.Activo && (c.Usuario!.Codigo == codigo || (c.Usuario.Email != null && c.Usuario.Email.ToLower() == correo)));
            if (esDeLaApp)
                throw new ReglaException("Los socios y coaches entran desde la app VillaGym del celular.", StatusCodes.Status401Unauthorized, CuentaDeLaApp);
        }

        if (cuenta?.BloqueadoHasta is { } hasta && hasta > ahora)
        {
            var minutos = (int)Math.Ceiling((hasta - ahora).TotalMinutes);
            throw new ReglaException($"Demasiados intentos fallidos. La cuenta está bloqueada; inténtalo en {minutos} {(minutos == 1 ? "minuto" : "minutos")}.",
                StatusCodes.Status423Locked);
        }

        var resultado = cuenta is null
            ? PasswordVerificationResult.Failed
            : _hasher.VerifyHashedPassword(cuenta, cuenta.HashContrasena, dto.Contrasena);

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
                    throw new ReglaException($"Usuario, correo o contraseña incorrectos. Te {(quedan == 1 ? "queda 1 intento" : $"quedan {quedan} intentos")} antes del bloqueo.",
                        StatusCodes.Status401Unauthorized);
            }
            throw new ReglaException("Usuario, correo o contraseña incorrectos.", StatusCodes.Status401Unauthorized);
        }

        cuenta!.IntentosFallidos = 0;
        cuenta.BloqueadoHasta = null;
        cuenta.UltimoAcceso = ahora;
        if (resultado == PasswordVerificationResult.SuccessRehashNeeded)
            cuenta.HashContrasena = _hasher.HashPassword(cuenta, dto.Contrasena);
        await _db.SaveChangesAsync();

        var t = await _tokens.EmitirAsync(cuenta, dto.Dispositivo ?? Request.Headers.UserAgent.ToString());
        GuardarCookie(t);
        return new SesionDto(t.AccessToken, t.ExpiraAcceso, t.RefreshToken, t.ExpiraRefresh, CuentaDto.De(cuenta));
    }

    /// <summary>Cambia el refresh token por uno nuevo (y un token de acceso con el rol actual).</summary>
    [AllowAnonymous]
    [HttpPost("renovar")]
    public async Task<ActionResult<SesionDto>> Renovar(RefreshDto? dto)
    {
        var refresh = dto?.RefreshToken.Opcional() ?? Request.Cookies[CookieRefresh];
        var r = string.IsNullOrEmpty(refresh) ? null : await _tokens.RenovarAsync(refresh);
        if (r is null)
        {
            Response.Cookies.Delete(CookieRefresh, OpcionesCookie(null));
            throw new ReglaException("Tu sesión terminó. Vuelve a iniciar sesión.", StatusCodes.Status401Unauthorized);
        }
        var (cuenta, t) = r.Value;
        GuardarCookie(t);
        return new SesionDto(t.AccessToken, t.ExpiraAcceso, t.RefreshToken, t.ExpiraRefresh, CuentaDto.De(cuenta));
    }

    /// <summary>Cierra la sesión: revoca el refresh token.</summary>
    [AllowAnonymous]
    [HttpPost("salir")]
    public async Task<IActionResult> Salir(RefreshDto? dto)
    {
        var refresh = dto?.RefreshToken.Opcional() ?? Request.Cookies[CookieRefresh];
        if (!string.IsNullOrEmpty(refresh)) await _tokens.RevocarAsync(refresh);
        Response.Cookies.Delete(CookieRefresh, OpcionesCookie(null));
        return NoContent();
    }

    /// <summary>Datos de la cuenta que inició sesión (con el rol actual de la base).</summary>
    [HttpGet("yo")]
    public async Task<ActionResult<CuentaDto>> Yo()
    {
        var cuenta = await _db.Administradores.AsNoTracking().FirstAsync(a => a.Id == User.CuentaId());
        return CuentaDto.De(cuenta);
    }

    /// <summary>Cada persona cambia su propia contraseña. Cierra sus otras sesiones abiertas.</summary>
    [HttpPost("contrasena")]
    public async Task<IActionResult> CambiarContrasena(CambiarContrasenaDto dto)
    {
        var cuenta = await _db.Administradores.FirstAsync(a => a.Id == User.CuentaId());
        if (_hasher.VerifyHashedPassword(cuenta, cuenta.HashContrasena, dto.Actual) == PasswordVerificationResult.Failed)
            throw new ReglaException("La contraseña actual no es correcta.");
        if (Contrasenas.Validar(dto.Nueva) is { } error) throw new ReglaException(error);
        if (dto.Nueva == dto.Actual) throw new ReglaException("La nueva contraseña debe ser distinta de la actual.");

        cuenta.HashContrasena = _hasher.HashPassword(cuenta, dto.Nueva);
        await _db.SaveChangesAsync();
        await _tokens.RevocarTodasAsync(cuenta.Id, dto.RefreshToken.Opcional() ?? Request.Cookies[CookieRefresh]);
        return Ok(new { mensaje = "Contraseña actualizada. Tus otras sesiones se cerraron." });
    }

    private void GuardarCookie(TokensEmitidos t) =>
        Response.Cookies.Append(CookieRefresh, t.RefreshToken, OpcionesCookie(t.ExpiraRefresh));

    private CookieOptions OpcionesCookie(DateTime? expira) => new()
    {
        HttpOnly = true,
        Secure = Request.IsHttps,
        SameSite = SameSiteMode.Strict,
        Path = "/api/auth",
        Expires = expira is null ? null : new DateTimeOffset(expira.Value, TimeSpan.FromHours(-4)),
    };
}
