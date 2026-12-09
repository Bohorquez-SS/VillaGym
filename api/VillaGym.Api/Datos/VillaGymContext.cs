using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Datos;

/// <summary>
/// Contexto de EF Core sobre las tablas que ya existen en villagym_db.
/// Database-first: el esquema lo crean los scripts de database/; EF no genera migraciones.
/// </summary>
public class VillaGymContext : DbContext
{
    public VillaGymContext(DbContextOptions<VillaGymContext> options) : base(options) { }

    public DbSet<Administrador> Administradores => Set<Administrador>();
    public DbSet<SesionApi> SesionesApi => Set<SesionApi>();
    public DbSet<Archivo> Archivos => Set<Archivo>();
    public DbSet<Usuario> Usuarios => Set<Usuario>();
    public DbSet<CategoriaPersonal> CategoriasPersonal => Set<CategoriaPersonal>();
    public DbSet<Personal> Personal => Set<Personal>();
    public DbSet<CertificadoPersonal> CertificadosPersonal => Set<CertificadoPersonal>();
    public DbSet<AsistenciaUsuario> AsistenciasUsuarios => Set<AsistenciaUsuario>();
    public DbSet<JornadaPersonal> JornadasPersonal => Set<JornadaPersonal>();
    public DbSet<AspectoEvaluacion> AspectosEvaluacion => Set<AspectoEvaluacion>();
    public DbSet<EvaluacionPersonal> EvaluacionesPersonal => Set<EvaluacionPersonal>();
    public DbSet<ReporteMantenimiento> ReportesMantenimiento => Set<ReporteMantenimiento>();
    public DbSet<AdjuntoReporte> AdjuntosReporte => Set<AdjuntoReporte>();
    public DbSet<Notificacion> Notificaciones => Set<Notificacion>();
    public DbSet<Inscripcion> Inscripciones => Set<Inscripcion>();
    public DbSet<Movimiento> Movimientos => Set<Movimiento>();
    public DbSet<Plan> Planes => Set<Plan>();

    // App del socio e instructores (script 11)
    public DbSet<Configuracion> Configuracion => Set<Configuracion>();
    public DbSet<CuentaSocio> CuentasSocio => Set<CuentaSocio>();
    public DbSet<CuentaInstructor> CuentasInstructor => Set<CuentaInstructor>();
    public DbSet<SesionSocio> SesionesSocio => Set<SesionSocio>();
    public DbSet<SesionInstructor> SesionesInstructor => Set<SesionInstructor>();
    public DbSet<MedicionSocio> MedicionesSocio => Set<MedicionSocio>();
    public DbSet<Ejercicio> Ejercicios => Set<Ejercicio>();
    public DbSet<Rutina> Rutinas => Set<Rutina>();
    public DbSet<RutinaEjercicio> RutinaEjercicios => Set<RutinaEjercicio>();
    public DbSet<RutinaCompletada> RutinasCompletadas => Set<RutinaCompletada>();
    public DbSet<MetaSocio> MetasSocio => Set<MetaSocio>();
    public DbSet<CalificacionCoach> CalificacionesCoach => Set<CalificacionCoach>();
    public DbSet<Sugerencia> Sugerencias => Set<Sugerencia>();

    protected override void OnModelCreating(ModelBuilder mb)
    {
        // Clave compuesta de la tabla intermedia
        mb.Entity<AdjuntoReporte>().HasKey(a => new { a.ReporteId, a.ArchivoId });

        // Dos relaciones hacia personal (reportado_por y asignado_a)
        mb.Entity<ReporteMantenimiento>(e =>
        {
            e.HasOne(r => r.Reportante).WithMany().HasForeignKey(r => r.ReportadoPor);
            e.HasOne(r => r.Asignado).WithMany().HasForeignKey(r => r.AsignadoA);
            e.HasMany(r => r.Adjuntos).WithOne(a => a.Reporte).HasForeignKey(a => a.ReporteId);
        });

        mb.Entity<JornadaPersonal>(e =>
        {
            e.HasOne(j => j.Personal).WithMany(p => p.Jornadas).HasForeignKey(j => j.PersonalId);
            e.HasOne(j => j.AdminEntrada).WithMany().HasForeignKey(j => j.RegistradoEntradaPor);
            e.HasOne(j => j.AdminSalida).WithMany().HasForeignKey(j => j.RegistradoSalidaPor);
        });

        mb.Entity<Usuario>().HasMany(u => u.Inscripciones).WithOne(i => i.Usuario).HasForeignKey(i => i.UsuarioId);
        mb.Entity<Usuario>().HasMany(u => u.Asistencias).WithOne(a => a.Usuario).HasForeignKey(a => a.UsuarioId);
        mb.Entity<Personal>().HasMany(p => p.Certificados).WithOne(c => c.Personal).HasForeignKey(c => c.PersonalId);
        mb.Entity<Personal>().HasMany(p => p.Evaluaciones).WithOne(e => e.Personal).HasForeignKey(e => e.PersonalId);
        mb.Entity<Movimiento>().HasOne(m => m.RegistradoPorAdmin).WithMany().HasForeignKey(m => m.RegistradoPor);
        mb.Entity<Movimiento>().HasOne(m => m.AnuladoPorAdmin).WithMany().HasForeignKey(m => m.AnuladoPor);

        // Las inscripciones anuladas no existen para el resto del sistema (vigencia, vencidos, cobros)
        mb.Entity<Inscripcion>().HasQueryFilter(i => !i.Anulada);

        // Montos DECIMAL(10,2)
        mb.Entity<Inscripcion>().Property(i => i.Monto).HasColumnType("decimal(10,2)");
        mb.Entity<Plan>().Property(p => p.Precio).HasColumnType("decimal(10,2)");
        mb.Entity<Movimiento>().Property(m => m.Monto).HasColumnType("decimal(10,2)");
        mb.Entity<Personal>().Property(p => p.SueldoMensual).HasColumnType("decimal(10,2)");

        // Tablas con triggers: EF no debe usar OUTPUT directo al guardar
        mb.Entity<Movimiento>().ToTable(tb => tb.HasTrigger("trg_movimientos_inmutable"));
        mb.Entity<Administrador>().ToTable(tb => tb.HasTrigger("trg_admin_siempre_uno"));
        mb.Entity<Plan>().ToTable(tb => tb.HasTrigger("trg_plan_siempre_uno"));

        // Valores por defecto que pone la base (si la API no envía la fecha)
        mb.Entity<Administrador>().Property(a => a.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<SesionApi>().Property(s => s.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Archivo>().Property(a => a.FechaSubida).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Usuario>().Property(u => u.FechaRegistro).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Notificacion>().Property(n => n.FechaHora).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Plan>().Property(p => p.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Inscripcion>().Property(i => i.FechaRegistro).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Movimiento>().Property(m => m.FechaRegistro).HasDefaultValueSql("SYSDATETIME()");

        // ---------- App del socio e instructores ----------
        mb.Entity<Configuracion>().HasKey(c => c.Clave);
        mb.Entity<Configuracion>().Property(c => c.FechaCambio).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<CuentaSocio>().Property(c => c.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<CuentaInstructor>().Property(c => c.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<SesionSocio>().Property(s => s.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<SesionInstructor>().Property(s => s.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<MedicionSocio>(e =>
        {
            e.Property(m => m.FechaRegistro).HasDefaultValueSql("SYSDATETIME()");
            // El IMC lo calcula SQL Server: EF solo lo lee
            e.Property(m => m.Imc).HasComputedColumnSql("peso_kg / ((talla_cm / 100.0) * (talla_cm / 100.0))", stored: true)
                .HasColumnType("decimal(5,2)");
            e.Property(m => m.PesoKg).HasColumnType("decimal(5,1)");
            foreach (var p in new[] { "TallaCm", "GrasaPct", "PechoCm", "CinturaCm", "CaderaCm", "BrazoCm", "PiernaCm" })
                e.Property(p).HasColumnType("decimal(4,1)");
        });
        mb.Entity<Rutina>(e =>
        {
            e.Property(r => r.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
            e.HasMany(r => r.Ejercicios).WithOne(x => x.Rutina).HasForeignKey(x => x.RutinaId);
            e.HasMany(r => r.Completadas).WithOne(x => x.Rutina).HasForeignKey(x => x.RutinaId);
        });
        mb.Entity<RutinaEjercicio>().Property(r => r.PesoKg).HasColumnType("decimal(5,1)");
        mb.Entity<RutinaCompletada>().Property(r => r.FechaRegistro).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<MetaSocio>(e =>
        {
            e.Property(m => m.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
            e.Property(m => m.ValorInicial).HasColumnType("decimal(6,1)");
            e.Property(m => m.ValorObjetivo).HasColumnType("decimal(6,1)");
        });

        // ---------- Opinión de los socios ----------
        mb.Entity<CalificacionCoach>().Property(c => c.FechaCreacion).HasDefaultValueSql("SYSDATETIME()");
        mb.Entity<Sugerencia>().Property(x => x.Fecha).HasDefaultValueSql("SYSDATETIME()");

        // Tipos exactos de SQL Server: las fechas con hora son DATETIME2(0) (sin fracciones)
        foreach (var entidad in mb.Model.GetEntityTypes())
            foreach (var prop in entidad.GetProperties())
                if (prop.ClrType == typeof(DateTime) || prop.ClrType == typeof(DateTime?))
                    prop.SetColumnType("datetime2(0)");

        // Ninguna relación borra en cascada: el historial se conserva
        foreach (var fk in mb.Model.GetEntityTypes().SelectMany(e => e.GetForeignKeys()))
            fk.DeleteBehavior = DeleteBehavior.Restrict;
    }
}
