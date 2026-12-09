using Microsoft.AspNetCore.Mvc;
using VillaGym.Api.Datos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

/// <summary>
/// Entrega fotos y documentos solo con sesión iniciada (la política global exige token).
/// Los archivos viven en App_Data, fuera de cualquier carpeta pública.
/// </summary>
[ApiController]
[Route("api/archivos")]
public class ArchivosController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly ArchivoService _archivos;

    public ArchivosController(VillaGymContext db, ArchivoService archivos)
    {
        _db = db;
        _archivos = archivos;
    }

    /// <summary>Descarga un archivo. Con descargar=true lo entrega con su nombre original.</summary>
    [HttpGet("{id:int}")]
    public async Task<IActionResult> Ver(int id, bool descargar = false)
    {
        var archivo = await _db.Archivos.FindAsync(id);
        if (archivo is null) return NotFound();
        var ruta = _archivos.RutaFisica(archivo.RutaRelativa);
        if (!System.IO.File.Exists(ruta)) return NotFound();

        Response.Headers["X-Content-Type-Options"] = "nosniff";
        Response.Headers.CacheControl = "private, max-age=86400";
        return descargar
            ? PhysicalFile(ruta, archivo.TipoMime, archivo.NombreOriginal)
            : PhysicalFile(ruta, archivo.TipoMime);
    }
}
