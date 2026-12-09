using System.Security.Claims;
using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

/// <summary>Quién inició sesión en la app (socio o instructor).</summary>
public record PerfilApp(string Tipo, int CuentaId, int PersonaId, string Nombre, string Usuario, int? FotoId, bool DebeCambiar);

/// <summary>
/// Tokens de la app del socio y de los instructores. Igual que en la web: JWT corto
/// y refresh token rotativo del que solo se guarda el hash. El refresh token lleva
/// un prefijo («s.» socio, «i.» instructor) para saber en qué tabla buscarlo.
/// </summary>
public class TokenAppService
{
    private const string PrefijoSocio = "s.";
    private const string PrefijoInstructor = "i.";

    private readonly VillaGymContext _db;
    private readonly TokenService _jwt;
    private readonly ILogger<TokenAppService> _log;

    public TokenAppService(VillaGymContext db, TokenService jwt, ILogger<TokenAppService> log)
    {
        _db = db;
        _jwt = jwt;
        _log = log;
    }

    public static PerfilApp PerfilDe(CuentaSocio c, Usuario u) =>
        new(TiposCuenta.Socio, c.Id, u.Id, $"{u.Nombres} {u.Apellidos}", u.Codigo, u.FotoPerfilId, c.DebeCambiar);

    public static PerfilApp PerfilDe(CuentaInstructor c, Personal p) =>
        new(TiposCuenta.Instructor, c.Id, p.Id, $"{p.Nombres} {p.Apellidos}", c.NombreUsuario, p.FotoPerfilId, false);

    public async Task<TokensEmitidos> EmitirAsync(PerfilApp perfil, string? dispositivo)
    {
        var (acceso, expiraAcceso) = _jwt.CrearAcceso(new[]
        {
            new Claim(Reclamos.Id, perfil.CuentaId.ToString()),
            new Claim(Reclamos.Persona, perfil.PersonaId.ToString()),
            new Claim(Reclamos.Nombre, perfil.Nombre),
            new Claim(Reclamos.Rol, perfil.Tipo == TiposCuenta.Socio ? RolesApp.Socio : RolesApp.Instructor),
            new Claim(Reclamos.Usuario, perfil.Usuario),
            new Claim(Reclamos.Tipo, perfil.Tipo),
        });

        var esSocio = perfil.Tipo == TiposCuenta.Socio;
        var refresh = (esSocio ? PrefijoSocio : PrefijoInstructor) + Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(48));
        var ahora = Reloj.Ahora;
        var expiraRefresh = ahora.AddDays(_jwt.DiasRefresh);
        ISesionApp sesion = esSocio ? new SesionSocio() : new SesionInstructor();
        sesion.CuentaId = perfil.CuentaId;
        sesion.TokenHash = TokenService.Hash(refresh);
        sesion.FechaCreacion = ahora;
        sesion.FechaExpiracion = expiraRefresh;
        sesion.Dispositivo = dispositivo.Opcional()?.Max(150);
        _db.Add(sesion);
        await _db.SaveChangesAsync();

        return new TokensEmitidos(acceso, expiraAcceso, refresh, expiraRefresh);
    }

    /// <summary>Cambia un refresh token válido por un par nuevo. Null si ya no sirve.</summary>
    public async Task<(PerfilApp Perfil, TokensEmitidos Tokens)?> RenovarAsync(string refresh)
    {
        var hash = TokenService.Hash(refresh);
        var ahora = Reloj.Ahora;

        if (refresh.StartsWith(PrefijoSocio))
        {
            var sesion = await _db.SesionesSocio.FirstOrDefaultAsync(s => s.TokenHash == hash);
            if (sesion is null) return null;
            if (!await ValidarAsync(sesion, ahora, () => RevocarTodasSocioAsync(sesion.CuentaId))) return null;
            var c = await _db.CuentasSocio.Include(x => x.Usuario).FirstOrDefaultAsync(x => x.Id == sesion.CuentaId);
            if (c is not { Activo: true, Usuario: not null }) return await Revocar(sesion, ahora);
            sesion.FechaRevocacion = ahora;
            var perfil = PerfilDe(c, c.Usuario);
            return (perfil, await EmitirAsync(perfil, sesion.Dispositivo));
        }
        if (refresh.StartsWith(PrefijoInstructor))
        {
            var sesion = await _db.SesionesInstructor.FirstOrDefaultAsync(s => s.TokenHash == hash);
            if (sesion is null) return null;
            if (!await ValidarAsync(sesion, ahora, () => RevocarTodasInstructorAsync(sesion.CuentaId))) return null;
            var c = await _db.CuentasInstructor.Include(x => x.Personal).FirstOrDefaultAsync(x => x.Id == sesion.CuentaId);
            if (c is not { Activo: true, Personal.Estado: "activo" }) return await Revocar(sesion, ahora);
            sesion.FechaRevocacion = ahora;
            var perfil = PerfilDe(c, c.Personal);
            return (perfil, await EmitirAsync(perfil, sesion.Dispositivo));
        }
        return null;
    }

    private async Task<bool> ValidarAsync(ISesionApp sesion, DateTime ahora, Func<Task> revocarTodas)
    {
        if (sesion.FechaRevocacion is not null)
        {
            _log.LogWarning("Refresh token de la app reutilizado (cuenta {Id}): se cierran todas sus sesiones.", sesion.CuentaId);
            await revocarTodas();
            return false;
        }
        if (sesion.FechaExpiracion <= ahora)
        {
            await Revocar(sesion, ahora);
            return false;
        }
        return true;
    }

    private async Task<(PerfilApp, TokensEmitidos)?> Revocar(ISesionApp sesion, DateTime ahora)
    {
        sesion.FechaRevocacion = ahora;
        await _db.SaveChangesAsync();
        return null;
    }

    /// <summary>Cierra la sesión de este refresh token.</summary>
    public async Task RevocarAsync(string refresh)
    {
        var hash = TokenService.Hash(refresh);
        var ahora = Reloj.Ahora;
        if (refresh.StartsWith(PrefijoSocio))
            await _db.SesionesSocio.Where(s => s.TokenHash == hash && s.FechaRevocacion == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.FechaRevocacion, ahora));
        else if (refresh.StartsWith(PrefijoInstructor))
            await _db.SesionesInstructor.Where(s => s.TokenHash == hash && s.FechaRevocacion == null)
                .ExecuteUpdateAsync(s => s.SetProperty(x => x.FechaRevocacion, ahora));
    }

    public Task RevocarTodasSocioAsync(int cuentaId, string? exceptoRefresh = null)
    {
        var excepto = exceptoRefresh is null ? null : TokenService.Hash(exceptoRefresh);
        return _db.SesionesSocio.Where(s => s.CuentaId == cuentaId && s.FechaRevocacion == null && s.TokenHash != excepto)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.FechaRevocacion, Reloj.Ahora));
    }

    public Task RevocarTodasInstructorAsync(int cuentaId, string? exceptoRefresh = null)
    {
        var excepto = exceptoRefresh is null ? null : TokenService.Hash(exceptoRefresh);
        return _db.SesionesInstructor.Where(s => s.CuentaId == cuentaId && s.FechaRevocacion == null && s.TokenHash != excepto)
            .ExecuteUpdateAsync(s => s.SetProperty(x => x.FechaRevocacion, Reloj.Ahora));
    }
}
