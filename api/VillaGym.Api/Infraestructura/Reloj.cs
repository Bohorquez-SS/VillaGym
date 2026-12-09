namespace VillaGym.Api.Infraestructura;

/// <summary>
/// Fecha y hora del gimnasio en un solo lugar: siempre la hora de Bolivia (UTC−4),
/// sin importar la zona configurada en el servidor. Las columnas DATETIME2(0)
/// guardan segundos enteros, por eso <see cref="Ahora"/> descarta las fracciones.
/// </summary>
public static class Reloj
{
    private static readonly TimeZoneInfo Bolivia = Buscar();

    private static TimeZoneInfo Buscar()
    {
        foreach (var id in new[] { "America/La_Paz", "SA Western Standard Time" })
            if (TimeZoneInfo.TryFindSystemTimeZoneById(id, out var tz)) return tz;
        return TimeZoneInfo.CreateCustomTimeZone("Bolivia", TimeSpan.FromHours(-4), "Bolivia", "BOT");
    }

    public static DateTime Ahora
    {
        get
        {
            var d = TimeZoneInfo.ConvertTimeFromUtc(DateTime.UtcNow, Bolivia);
            return new DateTime(d.Year, d.Month, d.Day, d.Hour, d.Minute, d.Second, DateTimeKind.Unspecified);
        }
    }

    public static DateOnly Hoy => DateOnly.FromDateTime(Ahora);

    public static DateOnly InicioMes(DateOnly d) => new(d.Year, d.Month, 1);
}
