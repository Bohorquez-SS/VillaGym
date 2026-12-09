using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Servicios;

/// <summary>
/// Guarda los archivos en una carpeta privada (fuera de cualquier carpeta pública) y
/// devuelve la fila de metadatos para la tabla archivos. Solo acepta JPG, PNG o PDF
/// de hasta 5 MB, revisando la extensión, el tamaño y los primeros bytes (firma real).
/// </summary>
public class ArchivoService
{
    public const long MaxBytes = 5 * 1024 * 1024;

    private static readonly Dictionary<string, (string Mime, byte[] Firma)> Permitidos = new()
    {
        [".jpg"]  = ("image/jpeg", new byte[] { 0xFF, 0xD8, 0xFF }),
        [".jpeg"] = ("image/jpeg", new byte[] { 0xFF, 0xD8, 0xFF }),
        [".png"]  = ("image/png", new byte[] { 0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A }),
        [".pdf"]  = ("application/pdf", new byte[] { 0x25, 0x50, 0x44, 0x46, 0x2D }), // %PDF-
    };

    private readonly string _carpetaBase;

    public ArchivoService(IConfiguration config, IWebHostEnvironment env)
    {
        var carpeta = config["Archivos:Carpeta"] ?? "App_Data/archivos";
        _carpetaBase = Path.GetFullPath(Path.Combine(env.ContentRootPath, carpeta));
        Directory.CreateDirectory(_carpetaBase);
    }

    /// <summary>Valida el archivo y lanza <see cref="ReglaException"/> con el motivo si no sirve.</summary>
    public void Validar(IFormFile? archivo, bool soloImagenes)
    {
        if (archivo is null || archivo.Length == 0) throw new ReglaException("Selecciona un archivo.");
        if (archivo.Length > MaxBytes) throw new ReglaException($"«{archivo.FileName}» supera el máximo de 5 MB.");

        var ext = Path.GetExtension(archivo.FileName).ToLowerInvariant();
        if (!Permitidos.TryGetValue(ext, out var info))
            throw new ReglaException("Solo se permiten archivos JPG, PNG o PDF.");
        if (soloImagenes && info.Mime == "application/pdf")
            throw new ReglaException("La foto debe ser JPG o PNG.");

        // Revisa los primeros bytes para que un .exe renombrado no pase
        using var s = archivo.OpenReadStream();
        var cabecera = new byte[info.Firma.Length];
        var leidos = s.Read(cabecera, 0, cabecera.Length);
        if (leidos < cabecera.Length || !cabecera.SequenceEqual(info.Firma))
            throw new ReglaException($"El contenido de «{archivo.FileName}» no corresponde a un {ext.TrimStart('.').ToUpperInvariant()} real.");
    }

    /// <summary>Copia el archivo al disco y crea la entidad (sin guardarla en la BD).</summary>
    public async Task<Archivo> GuardarAsync(IFormFile archivo, string categoria, int cuentaId)
    {
        var ext = Path.GetExtension(archivo.FileName).ToLowerInvariant();
        if (ext == ".jpeg") ext = ".jpg";
        var nombreGuardado = $"{Guid.NewGuid():N}{ext}";
        var rutaRelativa = $"{categoria}/{nombreGuardado}";
        var rutaFisica = RutaFisica(rutaRelativa);

        Directory.CreateDirectory(Path.GetDirectoryName(rutaFisica)!);
        await using (var destino = File.Create(rutaFisica))
            await archivo.CopyToAsync(destino);

        var nombreOriginal = Path.GetFileName(archivo.FileName);
        if (nombreOriginal.Length > 255) nombreOriginal = nombreOriginal[^255..];

        return new Archivo
        {
            NombreOriginal = nombreOriginal,
            NombreGuardado = nombreGuardado,
            RutaRelativa = rutaRelativa,
            TipoMime = Permitidos[ext].Mime,
            TamanoBytes = (int)archivo.Length,
            Categoria = categoria,
            SubidoPor = cuentaId,
            FechaSubida = Reloj.Ahora,
        };
    }

    /// <summary>Ruta absoluta segura (no permite salir de la carpeta base).</summary>
    public string RutaFisica(string rutaRelativa)
    {
        var ruta = Path.GetFullPath(Path.Combine(_carpetaBase, rutaRelativa));
        if (!ruta.StartsWith(_carpetaBase + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Ruta de archivo no válida.");
        return ruta;
    }

    /// <summary>Borra el archivo físico si la operación en la BD falló.</summary>
    public void EliminarFisico(Archivo? archivo)
    {
        if (archivo is null) return;
        try
        {
            var ruta = RutaFisica(archivo.RutaRelativa);
            if (File.Exists(ruta)) File.Delete(ruta);
        }
        catch { /* no es crítico */ }
    }
}
