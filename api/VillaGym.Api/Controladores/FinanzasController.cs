using System.ComponentModel.DataAnnotations;
using System.Globalization;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record MovimientoDto(
    [Required(ErrorMessage = "Elige si es ingreso o gasto.")] string Tipo,
    [Required(ErrorMessage = "Elige la categoría.")] string Categoria,
    [Required(ErrorMessage = "Escribe el concepto."), StringLength(200, ErrorMessage = "El concepto admite hasta 200 letras.")] string Concepto,
    [Required(ErrorMessage = "Indica el monto."), Range(typeof(decimal), "0.01", "99999999", ErrorMessage = "El monto debe ser mayor a 0.", ParseLimitsInInvariantCulture = true, ConvertValueInInvariantCulture = true)] decimal? Monto,
    DateOnly? Fecha,
    string? MetodoPago);

public record AnularDto([Required(ErrorMessage = "Escribe el motivo de la anulación."), MinLength(5, ErrorMessage = "El motivo debe tener al menos 5 letras."), StringLength(200)] string Motivo);

public record PagarSueldoDto(
    [Required(ErrorMessage = "Elige el empleado.")] int? PersonalId,
    [Required(ErrorMessage = "Indica el mes (aaaa-mm).")] string Mes,
    [Range(typeof(decimal), "0.01", "99999999", ErrorMessage = "El monto debe ser mayor a 0.", ParseLimitsInInvariantCulture = true, ConvertValueInInvariantCulture = true)] decimal? Monto,
    string? MetodoPago);

/// <summary>Filtros comunes del libro de caja.</summary>
public class FiltroCaja
{
    public DateOnly? Desde { get; set; }
    public DateOnly? Hasta { get; set; }
    public string? Tipo { get; set; }
    public string? Categoria { get; set; }
    public string? Concepto { get; set; }
}

/// <summary>
/// Libro de caja (solo administrador). Las mensualidades entran solas al cobrarlas;
/// los sueldos se pagan una vez por empleado y mes (uq_sueldo_mes). Los movimientos
/// nunca se borran ni se modifican: se anulan con motivo (trg_movimientos_inmutable).
/// </summary>
[ApiController]
[Route("api/finanzas")]
[Authorize(Roles = Roles.Administrador)]
public class FinanzasController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly MembresiaService _membresias;

    public FinanzasController(VillaGymContext db, MembresiaService membresias)
    {
        _db = db;
        _membresias = membresias;
    }

    private IQueryable<Movimiento> Validos => _db.Movimientos.Where(m => !m.Anulado);

    private static (DateOnly Desde, DateOnly Hasta) Rango(FiltroCaja f)
    {
        var hoy = Reloj.Hoy;
        var d = f.Desde ?? Reloj.InicioMes(hoy);
        var h = f.Hasta ?? hoy;
        return h < d ? (h, d) : (d, h);
    }

    private IQueryable<Movimiento> Filtrar(FiltroCaja f)
    {
        var (d, h) = Rango(f);
        var q = _db.Movimientos.Where(m => m.Fecha >= d && m.Fecha <= h);
        if (f.Tipo is "ingreso" or "egreso") q = q.Where(m => m.Tipo == f.Tipo);
        if (f.Categoria.Opcional() is { } c) q = q.Where(m => m.Categoria == c);
        if (f.Concepto.Opcional() is { } t) q = q.Where(m => m.Concepto.Contains(t));
        return q;
    }

    /// <summary>
    /// Indicadores del periodo (con % frente al periodo anterior del mismo largo), caja acumulada,
    /// sueldos por pagar del mes, ingresos y egresos de los últimos 6 meses y gastos por categoría.
    /// </summary>
    [HttpGet("resumen")]
    public async Task<IActionResult> Resumen([FromQuery] FiltroCaja f)
    {
        var hoy = Reloj.Hoy;
        var (d, h) = Rango(f);
        var periodo = Validos.Where(m => m.Fecha >= d && m.Fecha <= h);
        var ingresos = await periodo.Where(m => m.Tipo == "ingreso").SumAsync(m => (decimal?)m.Monto) ?? 0;
        var egresos = await periodo.Where(m => m.Tipo == "egreso").SumAsync(m => (decimal?)m.Monto) ?? 0;

        var dias = h.DayNumber - d.DayNumber + 1;
        var antDesde = d.AddDays(-dias);
        var antHasta = d.AddDays(-1);
        var anterior = Validos.Where(m => m.Fecha >= antDesde && m.Fecha <= antHasta);
        var ingresosAnt = await anterior.Where(m => m.Tipo == "ingreso").SumAsync(m => (decimal?)m.Monto) ?? 0;
        var egresosAnt = await anterior.Where(m => m.Tipo == "egreso").SumAsync(m => (decimal?)m.Monto) ?? 0;

        var mes = Reloj.InicioMes(hoy);
        var pendientes = await _db.Personal
            .Where(p => p.Estado == "activo" && p.SueldoMensual > 0
                        && !_db.Movimientos.Any(m => !m.Anulado && m.Categoria == "sueldo" && m.PersonalId == p.Id && m.Periodo == mes))
            .Select(p => p.SueldoMensual!.Value).ToListAsync();

        var desde6 = mes.AddMonths(-5);
        var porMes = await Validos.Where(m => m.Fecha >= desde6)
            .GroupBy(m => new { m.Fecha.Year, m.Fecha.Month, m.Tipo })
            .Select(g => new { g.Key.Year, g.Key.Month, g.Key.Tipo, Total = g.Sum(m => m.Monto) })
            .ToListAsync();

        var gastos = await periodo.Where(m => m.Tipo == "egreso")
            .GroupBy(m => m.Categoria).Select(g => new { Categoria = g.Key, Total = g.Sum(m => m.Monto) })
            .ToListAsync();

        static decimal? Variacion(decimal actual, decimal antes) => antes == 0 ? null : Math.Round((actual - antes) * 100 / antes, 1);

        return Ok(new
        {
            Desde = d,
            Hasta = h,
            CajaAcumulada = await Validos.SumAsync(m => (decimal?)(m.Tipo == "ingreso" ? m.Monto : -m.Monto)) ?? 0,
            Ingresos = ingresos,
            Egresos = egresos,
            Balance = ingresos - egresos,
            IngresosAnterior = ingresosAnt,
            EgresosAnterior = egresosAnt,
            VariacionIngresos = Variacion(ingresos, ingresosAnt),
            VariacionEgresos = Variacion(egresos, egresosAnt),
            SueldosPorPagar = new { Mes = mes, Empleados = pendientes.Count, Monto = pendientes.Sum() },
            Meses = Enumerable.Range(0, 6).Select(i => desde6.AddMonths(i)).Select(m => new
            {
                Mes = m,
                Ingresos = porMes.Where(x => x.Year == m.Year && x.Month == m.Month && x.Tipo == "ingreso").Sum(x => x.Total),
                Egresos = porMes.Where(x => x.Year == m.Year && x.Month == m.Month && x.Tipo == "egreso").Sum(x => x.Total),
            }),
            Gastos = gastos.OrderByDescending(g => g.Total).Select(g => new
            {
                g.Categoria, Caja.Info(g.Categoria).Nombre, Caja.Info(g.Categoria).Color, g.Total,
            }),
        });
    }

    /// <summary>Libro de caja paginado. Con mostrarAnulados=false oculta los anulados.</summary>
    [HttpGet("movimientos")]
    public async Task<IActionResult> Movimientos([FromQuery] FiltroCaja f, bool mostrarAnulados, [FromQuery] ParametrosPagina p)
    {
        var filtrados = Filtrar(f);
        var q = mostrarAnulados ? filtrados : filtrados.Where(m => !m.Anulado);
        var pagina = await q.OrderByDescending(m => m.Fecha).ThenByDescending(m => m.Id)
            .Select(m => new
            {
                m.Id, m.Tipo, m.Categoria, m.Concepto, m.Monto, m.Fecha, m.MetodoPago, m.PersonalId, m.Periodo, m.InscripcionId,
                m.FechaRegistro, RegistradoPor = m.RegistradoPorAdmin!.NombreCompleto,
                m.Anulado, m.FechaAnulacion, m.MotivoAnulacion,
                AnuladoPor = m.AnuladoPorAdmin != null ? m.AnuladoPorAdmin.NombreCompleto : null,
                UsuarioId = m.Inscripcion != null ? (int?)m.Inscripcion.UsuarioId : null,
            })
            .PaginarAsync(p);
        pagina.Resumen = new { Anulados = await filtrados.CountAsync(m => m.Anulado) };
        return Ok(pagina);
    }

    /// <summary>Registra un ingreso o gasto manual (ventas, alquiler, servicios, compras…).</summary>
    [HttpPost("movimientos")]
    public async Task<IActionResult> Registrar(MovimientoDto dto)
    {
        if (!Caja.Valida(dto.Tipo, dto.Categoria))
            throw new ReglaException("Elige una categoría válida para el tipo de movimiento.");
        if (!Caja.Manual(dto.Categoria))
            throw new ReglaException(dto.Categoria == "sueldo"
                ? "Los sueldos se pagan desde «Sueldos del mes»."
                : "Las mensualidades entran solas al cobrarlas en Mensualidades.");
        var fecha = dto.Fecha ?? Reloj.Hoy;
        if (fecha > Reloj.Hoy) throw new ReglaException("La fecha no puede ser futura.");

        var m = new Movimiento
        {
            Tipo = dto.Tipo,
            Categoria = dto.Categoria,
            Concepto = dto.Concepto.Trim(),
            Monto = Math.Round(dto.Monto!.Value, 2),
            Fecha = fecha,
            MetodoPago = dto.MetodoPago is not null && Caja.Metodos.Contains(dto.MetodoPago) ? dto.MetodoPago : "efectivo",
            RegistradoPor = User.CuentaId(),
            FechaRegistro = Reloj.Ahora,
        };
        _db.Movimientos.Add(m);
        await _db.SaveChangesAsync();
        return Ok(new { m.Id, mensaje = $"{(m.Tipo == "ingreso" ? "Ingreso" : "Gasto")} registrado: {m.Concepto} (Bs {m.Monto:0.##})." });
    }

    /// <summary>
    /// Anula un movimiento con motivo: queda tachado con quién y cuándo. Si era una
    /// mensualidad también se anula ese pago (y el socio queda inactivo si ya no tiene otro vigente).
    /// </summary>
    [HttpPost("movimientos/{id:int}/anular")]
    public async Task<IActionResult> Anular(int id, AnularDto dto)
    {
        var m = await _db.Movimientos.FirstOrDefaultAsync(x => x.Id == id) ?? throw ReglaException.NoEncontrado("El movimiento");
        if (m.Anulado) throw ReglaException.Conflicto("Ese movimiento ya fue anulado.");
        var motivo = dto.Motivo.Trim();
        if (motivo.Length < 5) throw new ReglaException("El motivo debe tener al menos 5 letras.");

        Inscripcion? inscripcion = m.InscripcionId is int iid
            ? await _db.Inscripciones.IgnoreQueryFilters().Include(i => i.Usuario).FirstOrDefaultAsync(i => i.Id == iid)
            : null;

        m.Anulado = true;
        m.AnuladoPor = User.CuentaId();
        m.FechaAnulacion = Reloj.Ahora;
        m.MotivoAnulacion = motivo.Max(200);
        if (inscripcion is not null) inscripcion.Anulada = true;
        await _db.SaveChangesAsync();   // movimiento + inscripción en una sola transacción

        var extra = "";
        if (inscripcion is not null)
        {
            await _membresias.ActualizarEstadosAsync();
            extra = await _membresias.EstaAlDiaAsync(inscripcion.UsuarioId)
                ? " El socio sigue al día por otro pago."
                : $" {inscripcion.Usuario?.NombreCompleto} quedó sin mensualidad vigente.";
        }
        else if (m.Categoria == "sueldo") extra = " Ese mes se puede volver a pagar.";
        return Ok(new { mensaje = $"Movimiento anulado: {m.Concepto} (Bs {m.Monto:0.##}).{extra}" });
    }

    /// <summary>Sueldos del mes (aaaa-mm): cada empleado activo y si ya se le pagó.</summary>
    [HttpGet("sueldos")]
    public async Task<IActionResult> Sueldos(string? mes)
    {
        var periodo = Mes(mes);
        var filas = await _db.Personal
            .Where(p => p.Estado == "activo" || _db.Movimientos.Any(m => !m.Anulado && m.Categoria == "sueldo" && m.PersonalId == p.Id && m.Periodo == periodo))
            .OrderBy(p => p.Apellidos).ThenBy(p => p.Nombres)
            .Select(p => new
            {
                PersonalId = p.Id, Nombre = p.Nombres + " " + p.Apellidos, Categoria = p.Categoria!.Nombre, FotoId = p.FotoPerfilId,
                Sueldo = p.SueldoMensual,
                Pago = _db.Movimientos.Where(m => !m.Anulado && m.Categoria == "sueldo" && m.PersonalId == p.Id && m.Periodo == periodo)
                    .Select(m => new { m.Id, m.Fecha, m.Monto, m.MetodoPago }).FirstOrDefault(),
            })
            .ToListAsync();
        return Ok(new
        {
            Mes = periodo,
            Pagados = filas.Count(f => f.Pago != null),
            Pendientes = filas.Count(f => f.Pago == null),
            TotalPagado = filas.Where(f => f.Pago != null).Sum(f => f.Pago!.Monto),
            TotalPendiente = filas.Where(f => f.Pago == null).Sum(f => f.Sueldo ?? 0),
            Empleados = filas,
        });
    }

    /// <summary>Paga el sueldo de un empleado para un mes (una sola vez por mes: uq_sueldo_mes).</summary>
    [HttpPost("sueldos")]
    public async Task<IActionResult> PagarSueldo(PagarSueldoDto dto)
    {
        var p = await _db.Personal.FindAsync(dto.PersonalId) ?? throw ReglaException.NoEncontrado("El empleado");
        var periodo = Mes(dto.Mes);
        if (periodo > Reloj.InicioMes(Reloj.Hoy)) throw new ReglaException("No se pagan sueldos de meses futuros.");
        var importe = dto.Monto ?? p.SueldoMensual ?? 0;
        if (importe <= 0) throw new ReglaException($"{p.NombreCompleto} no tiene sueldo mensual registrado. Agrégalo en su ficha.");
        var nombreMes = periodo.ToString("MMMM yyyy", new CultureInfo("es-BO"));
        if (await _db.Movimientos.AnyAsync(m => !m.Anulado && m.Categoria == "sueldo" && m.PersonalId == p.Id && m.Periodo == periodo))
            throw ReglaException.Conflicto($"El sueldo de {nombreMes} ya fue pagado a {p.NombreCompleto}.");

        _db.Movimientos.Add(new Movimiento
        {
            Tipo = "egreso",
            Categoria = "sueldo",
            Concepto = $"Sueldo {nombreMes} · {p.NombreCompleto}".Max(200),
            Monto = Math.Round(importe, 2),
            Fecha = Reloj.Hoy,
            MetodoPago = dto.MetodoPago is not null && Caja.Metodos.Contains(dto.MetodoPago) ? dto.MetodoPago : "transferencia",
            PersonalId = p.Id,
            Periodo = periodo,
            RegistradoPor = User.CuentaId(),
            FechaRegistro = Reloj.Ahora,
        });
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = $"Sueldo de {nombreMes} pagado a {p.NombreCompleto} (Bs {importe:0.##})." });
    }

    /// <summary>Descarga los movimientos filtrados en CSV (separado por «;», se abre con Excel).</summary>
    [HttpGet("exportar")]
    public async Task<IActionResult> Exportar([FromQuery] FiltroCaja f, bool mostrarAnulados = true)
    {
        var (d, h) = Rango(f);
        var q = Filtrar(f);
        if (!mostrarAnulados) q = q.Where(m => !m.Anulado);
        var lista = await q.Include(m => m.RegistradoPorAdmin).Include(m => m.AnuladoPorAdmin)
            .OrderBy(m => m.Fecha).ThenBy(m => m.Id).ToListAsync();

        var bo = new CultureInfo("es-BO");
        static string C(string? s) => "\"" + (s ?? "").Replace("\"", "\"\"") + "\"";
        var sb = new StringBuilder();
        sb.AppendLine("Fecha;Tipo;Categoría;Concepto;Método;Monto (Bs);Registró;Estado;Anulación");
        foreach (var m in lista)
            sb.AppendLine(string.Join(";", m.Fecha.ToString("dd/MM/yyyy"), m.Tipo, C(Caja.Info(m.Categoria).Nombre), C(m.Concepto),
                m.MetodoPago, (m.Tipo == "egreso" ? -m.Monto : m.Monto).ToString("0.00", bo), C(m.RegistradoPorAdmin?.NombreCompleto),
                m.Anulado ? "ANULADO" : "válido",
                C(m.Anulado ? $"{m.FechaAnulacion:dd/MM/yyyy HH:mm} · {m.AnuladoPorAdmin?.NombreCompleto} · {m.MotivoAnulacion}" : "")));
        var bytes = Encoding.UTF8.GetPreamble().Concat(Encoding.UTF8.GetBytes(sb.ToString())).ToArray();
        return File(bytes, "text/csv; charset=utf-8", $"villagym_caja_{d:yyyyMMdd}_{h:yyyyMMdd}.csv");
    }

    /// <summary>Convierte «aaaa-mm» (o una fecha) en el día 1 de ese mes; por defecto el mes actual.</summary>
    private static DateOnly Mes(string? texto)
    {
        if (string.IsNullOrWhiteSpace(texto)) return Reloj.InicioMes(Reloj.Hoy);
        if (DateOnly.TryParseExact(texto.Length == 7 ? texto + "-01" : texto, "yyyy-MM-dd", out var d)) return Reloj.InicioMes(d);
        throw new ReglaException("El mes debe tener el formato aaaa-mm.");
    }
}
