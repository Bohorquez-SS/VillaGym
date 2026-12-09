using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Controladores;

public record PlanDto(
    [Required(ErrorMessage = "Escribe el nombre del plan."), StringLength(60, ErrorMessage = "El nombre admite hasta 60 letras.")] string Nombre,
    [Required(ErrorMessage = "Indica cuántos meses cubre."), Range(1, 24, ErrorMessage = "Un plan cubre de 1 a 24 meses.")] int? Meses,
    [Required(ErrorMessage = "Indica el precio."), Range(typeof(decimal), "0.01", "99999999", ErrorMessage = "El precio debe ser mayor a 0.", ParseLimitsInInvariantCulture = true, ConvertValueInInvariantCulture = true)] decimal? Precio,
    [StringLength(200, ErrorMessage = "La descripción admite hasta 200 letras.")] string? Descripcion,
    bool Activo = true);

/// <summary>
/// Planes de membresía. Cambiar el precio solo afecta a los cobros nuevos (cada pago
/// guarda su monto). Un plan con pagos no se borra: se desactiva. Siempre queda al
/// menos un plan activo (trg_plan_siempre_uno).
/// </summary>
[ApiController]
[Route("api/planes")]
public class PlanesController : ControllerBase
{
    private readonly VillaGymContext _db;
    public PlanesController(VillaGymContext db) => _db = db;

    /// <summary>Planes que se pueden cobrar (para los selectores). Cualquier rol.</summary>
    [HttpGet("activos")]
    public async Task<IActionResult> Activos() =>
        Ok(await _db.Planes.AsNoTracking().Where(p => p.Activo)
            .OrderBy(p => p.Meses).ThenBy(p => p.Precio)
            .Select(p => new { p.Id, p.Nombre, p.Meses, p.Precio, p.Descripcion })
            .ToListAsync());

    /// <summary>Todos los planes con precio por mes, ahorro frente al mensual y pagos registrados.</summary>
    [HttpGet, Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Lista()
    {
        var planes = await _db.Planes.AsNoTracking()
            .OrderByDescending(p => p.Activo).ThenBy(p => p.Meses).ThenBy(p => p.Precio)
            .ToListAsync();
        var uso = await _db.Inscripciones.Where(i => i.PlanId != null)
            .GroupBy(i => i.PlanId!.Value)
            .Select(g => new { g.Key, Pagos = g.Count(), Total = g.Sum(i => i.Monto) })
            .ToDictionaryAsync(x => x.Key);
        var conHistorial = await _db.Inscripciones.IgnoreQueryFilters()
            .Where(i => i.PlanId != null).Select(i => i.PlanId!.Value).Distinct().ToListAsync();

        // Precio de referencia: el plan mensual activo más barato
        var mensual = planes.Where(p => p.Activo && p.Meses == 1).OrderBy(p => p.Precio).FirstOrDefault()?.Precio;

        return Ok(planes.Select(p =>
        {
            var porMes = Math.Round(p.Precio / p.Meses, 2);
            var ahorro = mensual is decimal m && p.Meses > 1 ? Math.Round(m * p.Meses - p.Precio, 2) : 0;
            return new
            {
                p.Id, p.Nombre, p.Meses, p.Precio, p.Descripcion, p.Activo, p.FechaCreacion,
                PrecioPorMes = porMes,
                Ahorro = ahorro > 0 ? ahorro : 0,
                AhorroPorcentaje = mensual is decimal mm && ahorro > 0 ? Math.Round(ahorro * 100 / (mm * p.Meses), 1) : 0,
                Pagos = uso.TryGetValue(p.Id, out var u) ? u.Pagos : 0,
                TotalCobrado = uso.TryGetValue(p.Id, out var u2) ? u2.Total : 0,
                SePuedeBorrar = !conHistorial.Contains(p.Id),
            };
        }));
    }

    [HttpPost, Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Crear(PlanDto dto)
    {
        var plan = new Plan { FechaCreacion = Reloj.Ahora };
        Copiar(dto, plan);
        _db.Planes.Add(plan);
        await _db.SaveChangesAsync();
        return Ok(new { plan.Id, mensaje = $"Plan {plan.Nombre} creado: {plan.Meses} {(plan.Meses == 1 ? "mes" : "meses")} por Bs {plan.Precio:0.##}." });
    }

    [HttpPut("{id:int}"), Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Editar(int id, PlanDto dto)
    {
        var plan = await _db.Planes.FindAsync(id) ?? throw ReglaException.NoEncontrado("El plan");
        if (plan.Activo && !dto.Activo && await EsElUltimoActivo(id))
            throw ReglaException.Conflicto("Debe quedar al menos un plan activo.");
        var precioAnterior = plan.Precio;
        Copiar(dto, plan);
        await _db.SaveChangesAsync();
        return Ok(new
        {
            mensaje = precioAnterior != plan.Precio
                ? $"Plan {plan.Nombre} actualizado: ahora cuesta Bs {plan.Precio:0.##} (antes Bs {precioAnterior:0.##}). Los pagos anteriores no cambian."
                : $"Plan {plan.Nombre} actualizado.",
        });
    }

    /// <summary>Deja de ofrecer un plan o lo vuelve a ofrecer.</summary>
    [HttpPost("{id:int}/estado"), Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> CambiarEstado(int id)
    {
        var plan = await _db.Planes.FindAsync(id) ?? throw ReglaException.NoEncontrado("El plan");
        if (plan.Activo && await EsElUltimoActivo(id))
            throw ReglaException.Conflicto("Debe quedar al menos un plan activo.");
        plan.Activo = !plan.Activo;
        await _db.SaveChangesAsync();
        return Ok(new
        {
            plan.Activo,
            mensaje = plan.Activo ? $"El plan {plan.Nombre} se vuelve a ofrecer." : $"El plan {plan.Nombre} ya no se ofrece. Sus pagos anteriores se conservan.",
        });
    }

    /// <summary>Borra un plan que nunca se cobró. Si tiene pagos, hay que desactivarlo.</summary>
    [HttpDelete("{id:int}"), Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Borrar(int id)
    {
        var plan = await _db.Planes.FindAsync(id) ?? throw ReglaException.NoEncontrado("El plan");
        if (await _db.Inscripciones.IgnoreQueryFilters().AnyAsync(i => i.PlanId == id))
            throw ReglaException.Conflicto($"El plan {plan.Nombre} tiene pagos registrados: no se borra, desactívalo.");
        if (plan.Activo && await EsElUltimoActivo(id))
            throw ReglaException.Conflicto("Debe quedar al menos un plan activo.");
        _db.Planes.Remove(plan);
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = $"Plan {plan.Nombre} borrado." });
    }

    private Task<bool> EsElUltimoActivo(int id) => _db.Planes.AllAsync(p => p.Id == id || !p.Activo);

    private static void Copiar(PlanDto dto, Plan p)
    {
        p.Nombre = dto.Nombre.Trim();
        p.Meses = (byte)dto.Meses!.Value;
        p.Precio = Math.Round(dto.Precio!.Value, 2);
        p.Descripcion = dto.Descripcion.Opcional();
        p.Activo = dto.Activo;
    }
}
