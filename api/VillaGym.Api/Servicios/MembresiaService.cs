using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

/// <summary>
/// Reglas de las mensualidades:
/// - Cada pago corresponde a un plan: cubre sus N meses completos y cuesta su precio.
/// - Si el socio todavía está al día, la renovación empieza el día siguiente a su
///   vencimiento (no pierde días); si ya venció, empieza hoy.
/// - Cada pago entra solo al libro de caja (movimiento «mensualidad»).
/// - Quien no tiene un pago que cubra hoy queda inactivo (sp_actualizar_membresias).
/// </summary>
public class MembresiaService
{
    private readonly VillaGymContext _db;
    private readonly NotificacionService _notificaciones;

    public MembresiaService(VillaGymContext db, NotificacionService notificaciones)
    {
        _db = db;
        _notificaciones = notificaciones;
    }

    /// <summary>Planes que se pueden cobrar hoy, del más corto al más largo.</summary>
    public Task<List<Plan>> PlanesActivosAsync() =>
        _db.Planes.AsNoTracking().Where(p => p.Activo)
            .OrderBy(p => p.Meses).ThenBy(p => p.Precio).ToListAsync();

    /// <summary>Plan activo elegido; si no existe o está desactivado, un mensaje claro.</summary>
    public async Task<Plan> PlanAsync(int? planId) =>
        planId is int id && await _db.Planes.FirstOrDefaultAsync(p => p.Id == id && p.Activo) is { } plan
            ? plan
            : throw new ReglaException("Ese plan no existe o ya no está disponible. Elige otro.");

    /// <summary>Calcula el periodo y el monto de un nuevo pago (sin guardarlo).</summary>
    public static Inscripcion NuevoPeriodo(DateOnly? ultimoFin, Plan plan, int cuentaId)
    {
        var hoy = Reloj.Hoy;
        var inicio = ultimoFin.HasValue && ultimoFin.Value >= hoy ? ultimoFin.Value.AddDays(1) : hoy;
        return new Inscripcion
        {
            FechaInicio = inicio,
            FechaFin = inicio.AddMonths(plan.Meses).AddDays(-1),
            Meses = plan.Meses,
            Monto = plan.Precio,
            PlanId = plan.Id,
            Plan = plan,
            RegistradoPor = cuentaId,
            FechaRegistro = Reloj.Ahora,
        };
    }

    public Task<bool> EstaAlDiaAsync(int usuarioId)
    {
        var hoy = Reloj.Hoy;
        return _db.Inscripciones.AnyAsync(i => i.UsuarioId == usuarioId && i.FechaInicio <= hoy && i.FechaFin >= hoy);
    }

    /// <summary>Socios sin un pago que cubra el día indicado (vencidos o sin pagos).</summary>
    public IQueryable<Usuario> Vencidos(DateOnly dia) =>
        _db.Usuarios.Where(u => !u.Inscripciones.Any(i => i.FechaInicio <= dia && i.FechaFin >= dia));

    public Task<DateOnly?> UltimoFinAsync(int usuarioId) =>
        _db.Inscripciones.Where(i => i.UsuarioId == usuarioId).MaxAsync(i => (DateOnly?)i.FechaFin);

    /// <summary>Ingreso de caja que acompaña a cada pago de mensualidad.</summary>
    public static Movimiento IngresoDe(Inscripcion periodo, Usuario usuario, string? metodo, int cuentaId) => new()
    {
        Tipo = "ingreso",
        Categoria = "mensualidad",
        Concepto = $"Plan {periodo.Plan?.Nombre ?? "mensualidad"} ({periodo.Meses} {(periodo.Meses == 1 ? "mes" : "meses")}) · {usuario.NombreCompleto} ({usuario.Codigo})".Max(200),
        Monto = periodo.Monto,
        Fecha = Reloj.Hoy,
        MetodoPago = metodo is not null && Caja.Metodos.Contains(metodo) ? metodo : "efectivo",
        Inscripcion = periodo,
        RegistradoPor = cuentaId,
        FechaRegistro = Reloj.Ahora,
    };

    /// <summary>Cobra un plan, lo anota en caja y deja al socio activo (una sola transacción).</summary>
    public async Task<Inscripcion> RenovarAsync(Usuario usuario, Plan plan, int cuentaId, string? metodo)
    {
        var periodo = NuevoPeriodo(await UltimoFinAsync(usuario.Id), plan, cuentaId);
        periodo.UsuarioId = usuario.Id;
        _db.Inscripciones.Add(periodo);
        _db.Movimientos.Add(IngresoDe(periodo, usuario, metodo, cuentaId));
        usuario.Estado = "activo";
        await _db.SaveChangesAsync();

        await _notificaciones.CrearAsync("membresia_renovada", "usuarios", usuario.Id,
            $"{usuario.NombreCompleto} pagó el plan {plan.Nombre} (Bs {periodo.Monto:0.##}); al día hasta el {periodo.FechaFin:dd/MM/yyyy}.");
        return periodo;
    }

    /// <summary>Inactiva a los vencidos (lo hace el procedimiento almacenado). Devuelve cuántos.</summary>
    public async Task<int> ActualizarEstadosAsync()
    {
        var r = await _db.Database.SqlQueryRaw<int>("EXEC dbo.sp_actualizar_membresias").ToListAsync();
        return r.FirstOrDefault();
    }
}

/// <summary>Ejecuta sp_actualizar_membresias al arrancar la API y cada 30 minutos.</summary>
public class MembresiasWorker : BackgroundService
{
    private readonly IServiceScopeFactory _scopes;
    private readonly ILogger<MembresiasWorker> _log;

    public MembresiasWorker(IServiceScopeFactory scopes, ILogger<MembresiasWorker> log)
    {
        _scopes = scopes;
        _log = log;
    }

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromMinutes(30));
        do
        {
            try
            {
                using var scope = _scopes.CreateScope();
                var n = await scope.ServiceProvider.GetRequiredService<MembresiaService>().ActualizarEstadosAsync();
                _log.LogInformation("Mensualidades revisadas: {N} socio(s) pasaron a inactivo por vencimiento.", n);
            }
            catch (Exception ex)
            {
                _log.LogWarning("No se pudieron revisar las mensualidades: {Error}", ex.Message);
            }
        } while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
