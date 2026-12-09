using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

/// <summary>Configuración de los tokens (sección «Jwt» de appsettings).</summary>
public class OpcionesJwt
{
    public string Emisor { get; set; } = "VillaGym.Api";
    public string Audiencia { get; set; } = "VillaGym.App";
    /// <summary>Clave secreta HMAC de al menos 32 caracteres (en producción, en User Secrets o variables de entorno).</summary>
    public string Clave { get; set; } = "";
    public int MinutosAcceso { get; set; } = 15;
    public int DiasRefresh { get; set; } = 7;

    public SymmetricSecurityKey Llave() => new(Encoding.UTF8.GetBytes(Clave));
}

public record TokensEmitidos(string AccessToken, DateTime ExpiraAcceso, string RefreshToken, DateTime ExpiraRefresh);

/// <summary>
/// Emite el token de acceso (JWT corto) y el refresh token. Del refresh token solo
/// se guarda su hash SHA-256 en sesiones_api; al renovarlo se revoca y se entrega
/// otro (rotación). Si alguien reutiliza un refresh token ya revocado se cierran
/// todas las sesiones de esa cuenta, por si fue robado.
/// </summary>
public class TokenService
{
    private readonly VillaGymContext _db;
    private readonly OpcionesJwt _op;
    private readonly ILogger<TokenService> _log;

    public TokenService(VillaGymContext db, Microsoft.Extensions.Options.IOptions<OpcionesJwt> op, ILogger<TokenService> log)
    {
        _db = db;
        _op = op.Value;
        _log = log;
    }

    /// <summary>Token de acceso firmado (JWT corto) con los claims indicados.</summary>
    public (string Token, DateTime Expira) CrearAcceso(IEnumerable<Claim> claims)
    {
        var ahoraUtc = DateTime.UtcNow;
        var expiraAcceso = ahoraUtc.AddMinutes(_op.MinutosAcceso);
        var token = new JsonWebTokenHandler().CreateToken(new SecurityTokenDescriptor
        {
            Issuer = _op.Emisor,
            Audience = _op.Audiencia,
            IssuedAt = ahoraUtc,
            NotBefore = ahoraUtc,
            Expires = expiraAcceso,
            Subject = new ClaimsIdentity(claims),
            SigningCredentials = new SigningCredentials(_op.Llave(), SecurityAlgorithms.HmacSha256),
        });
        return (token, DateTime.SpecifyKind(expiraAcceso, DateTimeKind.Utc));
    }

    public int DiasRefresh => _op.DiasRefresh;

    public async Task<TokensEmitidos> EmitirAsync(Administrador cuenta, string? dispositivo)
    {
        var (token, expiraAcceso) = CrearAcceso(new[]
        {
            new Claim(Reclamos.Id, cuenta.Id.ToString()),
            new Claim(Reclamos.Nombre, cuenta.NombreCompleto),
            new Claim(Reclamos.Rol, cuenta.Rol),
            new Claim(Reclamos.Usuario, cuenta.NombreUsuario),
            new Claim(Reclamos.Tipo, TiposCuenta.Personal),
        });

        var refresh = Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(48));
        var ahora = Reloj.Ahora;
        var expiraRefresh = ahora.AddDays(_op.DiasRefresh);
        _db.SesionesApi.Add(new SesionApi
        {
            AdministradorId = cuenta.Id,
            TokenHash = Hash(refresh),
            FechaCreacion = ahora,
            FechaExpiracion = expiraRefresh,
            Dispositivo = dispositivo.Opcional()?.Max(150),
        });
        await _db.SaveChangesAsync();

        return new TokensEmitidos(token, expiraAcceso, refresh, expiraRefresh);
    }

    /// <summary>
    /// Cambia un refresh token válido por un par nuevo. Lee la cuenta de la base,
    /// así el token nuevo trae el rol actual. Devuelve null si ya no sirve.
    /// </summary>
    public async Task<(Administrador Cuenta, TokensEmitidos Tokens)?> RenovarAsync(string refresh)
    {
        var hash = Hash(refresh);
        var sesion = await _db.SesionesApi.Include(s => s.Administrador).FirstOrDefaultAsync(s => s.TokenHash == hash);
        if (sesion is null) return null;

        var ahora = Reloj.Ahora;
        if (sesion.FechaRevocacion is not null)
        {
            _log.LogWarning("Refresh token reutilizado de la cuenta {Id}: se cierran todas sus sesiones.", sesion.AdministradorId);
            await RevocarTodasAsync(sesion.AdministradorId);
            return null;
        }
        if (sesion.FechaExpiracion <= ahora || sesion.Administrador is not { Activo: true } cuenta)
        {
            sesion.FechaRevocacion = ahora;
            await _db.SaveChangesAsync();
            return null;
        }

        sesion.FechaRevocacion = ahora;
        var tokens = await EmitirAsync(cuenta, sesion.Dispositivo);   // guarda también la revocación
        return (cuenta, tokens);
    }

    /// <summary>Cierra la sesión de este refresh token (salir).</summary>
    public async Task RevocarAsync(string refresh)
    {
        var hash = Hash(refresh);
        await _db.SesionesApi.Where(s => s.TokenHash == hash && s.FechaRevocacion == null)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.FechaRevocacion, Reloj.Ahora));
    }

    /// <summary>Cierra todas las sesiones de una cuenta (desactivada o con contraseña nueva).</summary>
    public Task RevocarTodasAsync(int cuentaId, string? exceptoRefresh = null)
    {
        var excepto = exceptoRefresh is null ? null : Hash(exceptoRefresh);
        return _db.SesionesApi
            .Where(s => s.AdministradorId == cuentaId && s.FechaRevocacion == null && s.TokenHash != excepto)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.FechaRevocacion, Reloj.Ahora));
    }

    public static string Hash(string texto) =>
        Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(texto))).ToLowerInvariant();
}
