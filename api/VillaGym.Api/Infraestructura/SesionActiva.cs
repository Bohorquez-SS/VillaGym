using System.Security.Claims;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Infraestructura;

/// <summary>
/// Revisa en cada petición que la cuenta del token siga activa y usa el rol que tiene
/// HOY en la base (no el que tenía al iniciar sesión). Así, desactivar una cuenta
/// la saca al instante (401) y un cambio de rol se aplica sin volver a entrar.
/// </summary>
public static class SesionActiva
{
    public const string CuentaInactiva = "cuenta_inactiva";

    public static async Task ValidarAsync(TokenValidatedContext ctx)
    {
        var principal = ctx.Principal;
        if (!int.TryParse(principal?.FindFirstValue(Reclamos.Id), out var id)) { ctx.Fail("token_sin_cuenta"); return; }

        var db = ctx.HttpContext.RequestServices.GetRequiredService<VillaGymContext>();
        var tipo = principal!.FindFirstValue(Reclamos.Tipo) ?? TiposCuenta.Personal;

        // App: la cuenta del socio o del instructor debe seguir activa. El socio con la
        // mensualidad vencida SÍ entra (modo restringido); lo decide AccesoSocioService.
        if (tipo == TiposCuenta.Socio)
        {
            if (!await db.CuentasSocio.AnyAsync(c => c.Id == id && c.Activo)) ctx.Fail(CuentaInactiva);
            return;
        }
        if (tipo == TiposCuenta.Instructor)
        {
            if (!await db.CuentasInstructor.AnyAsync(c => c.Id == id && c.Activo && c.Personal!.Estado == "activo")) ctx.Fail(CuentaInactiva);
            return;
        }
        if (tipo != TiposCuenta.Personal) { ctx.Fail("tipo_desconocido"); return; }

        var cuenta = await db.Administradores.AsNoTracking()
            .Where(a => a.Id == id)
            .Select(a => new { a.Activo, a.Rol, a.NombreCompleto })
            .FirstOrDefaultAsync();

        if (cuenta is null || !cuenta.Activo) { ctx.Fail(CuentaInactiva); return; }

        if (principal!.Identity is ClaimsIdentity identidad)
        {
            foreach (var c in identidad.FindAll(Reclamos.Rol).ToList()) identidad.RemoveClaim(c);
            foreach (var c in identidad.FindAll(Reclamos.Nombre).ToList()) identidad.RemoveClaim(c);
            identidad.AddClaim(new Claim(Reclamos.Rol, cuenta.Rol));
            identidad.AddClaim(new Claim(Reclamos.Nombre, cuenta.NombreCompleto));
        }
    }
}
