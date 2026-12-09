using System.Text.Json.Serialization;
using Microsoft.EntityFrameworkCore;

namespace VillaGym.Api.Infraestructura;

/// <summary>
/// Una página de resultados: { items, pagina, tamano, total, paginas }.
/// <see cref="Resumen"/> lleva los indicadores del filtro completo (no solo de la página).
/// </summary>
public class Paginado<T>
{
    public static readonly int[] Tamanos = { 10, 20, 50, 100 };
    public const int TamanoPorDefecto = 20;

    public IReadOnlyList<T> Items { get; init; } = Array.Empty<T>();
    public int Pagina { get; init; }
    public int Tamano { get; init; }
    public int Total { get; init; }
    public int Paginas => Math.Max(1, (Total + Tamano - 1) / Tamano);

    [JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)]
    public object? Resumen { get; set; }

    /// <summary>Tamaño válido (10, 20, 50 o 100) y número de página dentro del rango.</summary>
    public static (int Pagina, int Tamano) Normalizar(int pagina, int tamano, int total)
    {
        if (!Tamanos.Contains(tamano)) tamano = TamanoPorDefecto;
        var paginas = Math.Max(1, (total + tamano - 1) / tamano);
        return (Math.Clamp(pagina, 1, paginas), tamano);
    }
}

/// <summary>Parámetros de paginación de la URL: ?pagina=1&amp;tamano=20</summary>
public class ParametrosPagina
{
    public int Pagina { get; set; } = 1;
    public int Tamano { get; set; } = Paginado<object>.TamanoPorDefecto;
}

public static class PaginacionExtensiones
{
    /// <summary>Cuenta en SQL Server y trae solo las filas de la página (OFFSET … FETCH).</summary>
    public static async Task<Paginado<T>> PaginarAsync<T>(this IQueryable<T> q, ParametrosPagina p)
    {
        var total = await q.CountAsync();
        var (pagina, tamano) = Paginado<T>.Normalizar(p.Pagina, p.Tamano, total);
        var items = await q.Skip((pagina - 1) * tamano).Take(tamano).ToListAsync();
        return new Paginado<T> { Items = items, Pagina = pagina, Tamano = tamano, Total = total };
    }

    /// <summary>Pagina una lista que ya está en memoria (cuando el orden se calcula en C#).</summary>
    public static Paginado<T> Paginar<T>(this IEnumerable<T> lista, ParametrosPagina p)
    {
        var todos = lista as IReadOnlyList<T> ?? lista.ToList();
        var (pagina, tamano) = Paginado<T>.Normalizar(p.Pagina, p.Tamano, todos.Count);
        return new Paginado<T>
        {
            Items = todos.Skip((pagina - 1) * tamano).Take(tamano).ToList(),
            Pagina = pagina, Tamano = tamano, Total = todos.Count,
        };
    }
}
