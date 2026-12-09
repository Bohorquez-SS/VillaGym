using System.ComponentModel.DataAnnotations;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

public record MedicionDto(
    DateOnly? Fecha,
    [Range(20, 350, ErrorMessage = "El peso debe estar entre 20 y 350 kg.")] decimal PesoKg,
    [Range(100, 250, ErrorMessage = "La talla debe estar entre 100 y 250 cm.")] decimal? TallaCm,
    [Range(2, 70, ErrorMessage = "El % de grasa debe estar entre 2 y 70.")] decimal? GrasaPct,
    [Range(40, 250, ErrorMessage = "El pecho debe estar entre 40 y 250 cm.")] decimal? PechoCm,
    [Range(40, 250, ErrorMessage = "La cintura debe estar entre 40 y 250 cm.")] decimal? CinturaCm,
    [Range(40, 250, ErrorMessage = "La cadera debe estar entre 40 y 250 cm.")] decimal? CaderaCm,
    [Range(10, 80, ErrorMessage = "El brazo debe estar entre 10 y 80 cm.")] decimal? BrazoCm,
    [Range(20, 120, ErrorMessage = "La pierna debe estar entre 20 y 120 cm.")] decimal? PiernaCm,
    [MaxLength(300, ErrorMessage = "La nota admite hasta 300 caracteres.")] string? Nota);

/// <summary>
/// Seguimiento físico y rutinas del socio. Lo usan la app del socio y la del instructor,
/// así ambos ven exactamente lo mismo.
/// </summary>
public class SeguimientoService
{
    private readonly VillaGymContext _db;
    public SeguimientoService(VillaGymContext db) => _db = db;

    /// <summary>Categoría del IMC según la OMS.</summary>
    public static string? CategoriaImc(decimal? imc) => imc switch
    {
        null => null,
        < 18.5m => "Bajo peso",
        < 25m => "Normal",
        < 30m => "Sobrepeso",
        _ => "Obesidad",
    };

    /// <summary>Todas las mediciones del socio, de la más antigua a la más reciente (para los gráficos).</summary>
    public async Task<List<object>> MedicionesAsync(int usuarioId)
    {
        var lista = await _db.MedicionesSocio.AsNoTracking()
            .Where(m => m.UsuarioId == usuarioId)
            .OrderBy(m => m.Fecha).ThenBy(m => m.Id)
            .Select(m => new
            {
                m.Id, m.Fecha, m.PesoKg, m.TallaCm, m.GrasaPct, m.PechoCm, m.CinturaCm, m.CaderaCm, m.BrazoCm, m.PiernaCm,
                m.Nota, m.Origen, m.Imc, m.FechaRegistro,
                Instructor = m.Personal != null ? m.Personal.Nombres + " " + m.Personal.Apellidos : null,
            })
            .ToListAsync();
        return lista.Select(m => (object)new
        {
            m.Id, m.Fecha, m.PesoKg, m.TallaCm, m.GrasaPct, m.PechoCm, m.CinturaCm, m.CaderaCm, m.BrazoCm, m.PiernaCm,
            m.Nota, m.Origen, m.Imc, CategoriaImc = CategoriaImc(m.Imc), m.Instructor, m.FechaRegistro,
        }).ToList();
    }

    /// <summary>
    /// Registra una medición. Si no se indica la talla se usa la última conocida,
    /// así el IMC siempre se calcula. origen: «socio» o «instructor» (oficial).
    /// </summary>
    public async Task<MedicionSocio> RegistrarMedicionAsync(int usuarioId, MedicionDto dto, int? instructorId)
    {
        var hoy = Reloj.Hoy;
        var fecha = dto.Fecha ?? hoy;
        if (fecha > hoy) throw new ReglaException("La fecha de la medición no puede ser futura.");
        if (fecha < hoy.AddYears(-1)) throw new ReglaException("La fecha de la medición no puede tener más de un año.");

        var talla = dto.TallaCm ?? await _db.MedicionesSocio
            .Where(m => m.UsuarioId == usuarioId && m.TallaCm != null)
            .OrderByDescending(m => m.Fecha).ThenByDescending(m => m.Id)
            .Select(m => m.TallaCm).FirstOrDefaultAsync();

        var m = new MedicionSocio
        {
            UsuarioId = usuarioId,
            Fecha = fecha,
            PesoKg = Math.Round(dto.PesoKg, 1),
            TallaCm = talla is null ? null : Math.Round(talla.Value, 1),
            GrasaPct = Redondo(dto.GrasaPct),
            PechoCm = Redondo(dto.PechoCm),
            CinturaCm = Redondo(dto.CinturaCm),
            CaderaCm = Redondo(dto.CaderaCm),
            BrazoCm = Redondo(dto.BrazoCm),
            PiernaCm = Redondo(dto.PiernaCm),
            Nota = dto.Nota.Opcional()?.Max(300),
            Origen = instructorId is null ? "socio" : "instructor",
            PersonalId = instructorId,
            FechaRegistro = Reloj.Ahora,
        };
        _db.MedicionesSocio.Add(m);
        await _db.SaveChangesAsync();
        await ActualizarMetasAsync(usuarioId);
        return m;
    }

    private static decimal? Redondo(decimal? v) => v is null ? null : Math.Round(v.Value, 1);

    /// <summary>Rutina activa con sus días y ejercicios; null si no tiene.</summary>
    public async Task<object?> RutinaActivaAsync(int usuarioId)
    {
        var r = await _db.Rutinas.AsNoTracking()
            .Include(x => x.Personal)
            .Include(x => x.Ejercicios).ThenInclude(e => e.Ejercicio)
            .FirstOrDefaultAsync(x => x.UsuarioId == usuarioId && x.Activa);
        return r is null ? null : await VistaRutinaAsync(r);
    }

    public async Task<object> VistaRutinaAsync(Rutina r)
    {
        var hoy = Reloj.Hoy;
        var completadas = await _db.RutinasCompletadas.AsNoTracking()
            .Where(c => c.RutinaId == r.Id)
            .OrderByDescending(c => c.Fecha).ThenByDescending(c => c.Id)
            .ToListAsync();
        // Siguiente día sugerido: el que sigue al último completado
        var ultimo = completadas.FirstOrDefault();
        var siguiente = ultimo is null ? 1 : ultimo.Dia % r.Dias + 1;
        var lunes = hoy.AddDays(-(((int)hoy.DayOfWeek + 6) % 7));

        return new
        {
            r.Id, r.Nombre, r.Objetivo, r.Indicaciones, r.Dias, r.Activa, r.FechaCreacion,
            Instructor = r.Personal is null ? null : $"{r.Personal.Nombres} {r.Personal.Apellidos}",
            DiaSugerido = siguiente,
            EstaSemana = completadas.Count(c => c.Fecha >= lunes),
            TotalCompletadas = completadas.Count,
            Historial = completadas.Take(30).Select(c => new { c.Id, c.Dia, c.Fecha, c.Sensacion }),
            DiasRutina = Enumerable.Range(1, r.Dias).Select(d => new
            {
                Dia = d,
                CompletadoHoy = completadas.Any(c => c.Dia == d && c.Fecha == hoy),
                UltimaVez = completadas.Where(c => c.Dia == d).Select(c => (DateOnly?)c.Fecha).FirstOrDefault(),
                Ejercicios = r.Ejercicios.Where(e => e.Dia == d).OrderBy(e => e.Orden).Select(e => new
                {
                    e.Id, e.Orden, e.EjercicioId, Nombre = e.Ejercicio!.Nombre, Grupo = e.Ejercicio.GrupoMuscular,
                    Descripcion = e.Ejercicio.Descripcion, e.Series, e.Repeticiones, e.PesoKg, e.DescansoSeg, e.Nota,
                }),
            }),
        };
    }

    /// <summary>Metas activas y cerradas, con el valor actual y el % de avance.</summary>
    public async Task<List<object>> MetasAsync(int usuarioId)
    {
        var metas = await _db.MetasSocio.AsNoTracking().Where(m => m.UsuarioId == usuarioId)
            .OrderBy(m => m.Estado == "activa" ? 0 : 1).ThenByDescending(m => m.FechaCreacion).ToListAsync();
        var resultado = new List<object>();
        foreach (var m in metas)
        {
            var actual = await ValorActualAsync(usuarioId, m.Tipo);
            resultado.Add(new
            {
                m.Id, m.Tipo, Nombre = NombreMeta(m.Tipo), Unidad = UnidadMeta(m.Tipo),
                m.ValorInicial, m.ValorObjetivo, ValorActual = actual, m.FechaLimite, m.Estado, m.FechaCreacion,
                Avance = Avance(m.ValorInicial, m.ValorObjetivo, actual),
            });
        }
        return resultado;
    }

    public static string NombreMeta(string tipo) => tipo switch
    {
        "peso" => "Peso",
        "grasa" => "% de grasa",
        "cintura" => "Cintura",
        _ => "Entradas en el mes",
    };

    public static string UnidadMeta(string tipo) => tipo switch
    {
        "peso" => "kg",
        "grasa" => "%",
        "cintura" => "cm",
        _ => "entradas",
    };

    /// <summary>Avance de 0 a 1 entre el valor inicial y el objetivo (sirve para bajar o subir).</summary>
    public static decimal? Avance(decimal inicial, decimal objetivo, decimal? actual)
    {
        if (actual is null || inicial == objetivo) return null;
        var a = (actual.Value - inicial) / (objetivo - inicial);
        return Math.Round(Math.Clamp(a, 0m, 1m), 3);
    }

    public async Task<decimal?> ValorActualAsync(int usuarioId, string tipo)
    {
        if (tipo == "asistencia")
        {
            var inicio = Reloj.InicioMes(Reloj.Hoy);
            return await _db.AsistenciasUsuarios.CountAsync(a => a.UsuarioId == usuarioId && a.Fecha >= inicio);
        }
        var q = _db.MedicionesSocio.Where(m => m.UsuarioId == usuarioId).OrderByDescending(m => m.Fecha).ThenByDescending(m => m.Id);
        return tipo switch
        {
            "peso" => await q.Select(m => (decimal?)m.PesoKg).FirstOrDefaultAsync(),
            "grasa" => await q.Where(m => m.GrasaPct != null).Select(m => m.GrasaPct).FirstOrDefaultAsync(),
            "cintura" => await q.Where(m => m.CinturaCm != null).Select(m => m.CinturaCm).FirstOrDefaultAsync(),
            _ => null,
        };
    }

    /// <summary>Marca como cumplidas las metas que llegaron al objetivo.</summary>
    public async Task ActualizarMetasAsync(int usuarioId)
    {
        var activas = await _db.MetasSocio.Where(m => m.UsuarioId == usuarioId && m.Estado == "activa").ToListAsync();
        foreach (var m in activas)
            if (Avance(m.ValorInicial, m.ValorObjetivo, await ValorActualAsync(usuarioId, m.Tipo)) >= 1m)
                m.Estado = "cumplida";
        await _db.SaveChangesAsync();
    }
}
