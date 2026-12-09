using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Modelos;
using VillaGym.Api.Servicios;

namespace VillaGym.Api.Controladores;

public record PersonalDto(
    [Required(ErrorMessage = "Escribe el código del empleado."), StringLength(20, ErrorMessage = "El código admite hasta 20 caracteres.")] string Codigo,
    [Required(ErrorMessage = "Escribe los nombres."), StringLength(80)] string Nombres,
    [Required(ErrorMessage = "Escribe los apellidos."), StringLength(80)] string Apellidos,
    [Required(ErrorMessage = "Elige la categoría.")] int? CategoriaId,
    [StringLength(20)] string? Telefono,
    [StringLength(120)] string? Email,
    [Required(ErrorMessage = "Indica la fecha de ingreso.")] DateOnly? FechaIngreso,
    [Range(typeof(decimal), "0", "99999999", ErrorMessage = "El sueldo no puede ser negativo.", ParseLimitsInInvariantCulture = true, ConvertValueInInvariantCulture = true)] decimal? SueldoMensual);

public class CertificadoForm
{
    [Required(ErrorMessage = "Escribe el título del certificado."), StringLength(150)] public string Titulo { get; set; } = "";
    [Required(ErrorMessage = "Escribe la institución."), StringLength(150)] public string Institucion { get; set; } = "";
    [Required(ErrorMessage = "Indica la fecha de emisión.")] public DateOnly? FechaEmision { get; set; }
    [Required(ErrorMessage = "Adjunta el certificado (PDF o imagen).")] public IFormFile? Archivo { get; set; }
}

/// <summary>
/// Personal del gimnasio. Recepción solo consulta (sin sueldos ni evaluaciones);
/// crear, editar, fotos, estado y certificados son del administrador.
/// </summary>
[ApiController]
[Route("api/personal")]
public class PersonalController : ControllerBase
{
    private readonly VillaGymContext _db;
    private readonly ArchivoService _archivos;

    public PersonalController(VillaGymContext db, ArchivoService archivos)
    {
        _db = db;
        _archivos = archivos;
    }

    /// <summary>Lista paginada con búsqueda, filtros e indicadores por categoría.</summary>
    [HttpGet]
    public async Task<IActionResult> Lista(string? buscar, int? categoriaId, string? estado, [FromQuery] ParametrosPagina p)
    {
        var q = _db.Personal.AsQueryable();
        if (categoriaId.HasValue) q = q.Where(x => x.CategoriaId == categoriaId);
        if (Valores.Estados.Contains(estado)) q = q.Where(x => x.Estado == estado);
        if (buscar.Opcional() is { } b)
            q = q.Where(x => x.Codigo.Contains(b) || x.Nombres.Contains(b) || x.Apellidos.Contains(b) || (x.Nombres + " " + x.Apellidos).Contains(b));

        var esAdmin = User.EsAdmin();
        var pagina = await q.OrderBy(x => x.Apellidos).ThenBy(x => x.Nombres)
            .Select(x => new
            {
                x.Id, x.Codigo, x.Nombres, x.Apellidos, NombreCompleto = x.Nombres + " " + x.Apellidos,
                x.CategoriaId, Categoria = x.Categoria!.Nombre, x.Telefono, x.Email, x.FechaIngreso, x.Estado,
                FotoId = x.FotoPerfilId,
                SueldoMensual = esAdmin ? x.SueldoMensual : null,
                EnTurno = x.Jornadas.Any(j => j.FechaHoraSalida == null),
                Promedio = esAdmin && x.Evaluaciones.Any() ? x.Evaluaciones.Average(e => (double)e.Puntuacion) : (double?)null,
            })
            .PaginarAsync(p);

        pagina.Resumen = new
        {
            Total = pagina.Total,
            Activos = await q.CountAsync(x => x.Estado == "activo"),
            EnTurno = await q.CountAsync(x => x.Jornadas.Any(j => j.FechaHoraSalida == null)),
            PorCategoria = await q.Where(x => x.Estado == "activo")
                .GroupBy(x => x.Categoria!.Nombre)
                .Select(g => new { Categoria = g.Key, Total = g.Count(), EnTurno = g.Count(x => x.Jornadas.Any(j => j.FechaHoraSalida == null)) })
                .OrderBy(x => x.Categoria).ToListAsync(),
        };
        return Ok(pagina);
    }

    /// <summary>Ficha del empleado: datos, certificados, últimas jornadas y (admin) evaluaciones.</summary>
    [HttpGet("{id:int}")]
    public async Task<IActionResult> Ficha(int id)
    {
        var x = await _db.Personal.AsNoTracking().Include(e => e.Categoria)
            .FirstOrDefaultAsync(e => e.Id == id) ?? throw ReglaException.NoEncontrado("El empleado");
        var esAdmin = User.EsAdmin();

        var certificados = await _db.CertificadosPersonal.Where(c => c.PersonalId == id)
            .OrderByDescending(c => c.FechaEmision)
            .Select(c => new { c.Id, c.Titulo, c.Institucion, c.FechaEmision, c.ArchivoId, c.Archivo!.TipoMime, c.Archivo.NombreOriginal })
            .ToListAsync();

        var jornadas = await _db.JornadasPersonal.Where(j => j.PersonalId == id)
            .OrderByDescending(j => j.FechaHoraEntrada).Take(15)
            .Select(j => new
            {
                j.Id, Entrada = j.FechaHoraEntrada, Salida = j.FechaHoraSalida,
                Minutos = j.FechaHoraSalida == null ? (int?)null : EF.Functions.DateDiffMinute(j.FechaHoraEntrada, j.FechaHoraSalida.Value),
            })
            .ToListAsync();

        object? evaluaciones = null;
        if (esAdmin)
        {
            var lista = await _db.EvaluacionesPersonal.Where(e => e.PersonalId == id)
                .OrderByDescending(e => e.Fecha).ThenByDescending(e => e.Id)
                .Select(e => new { e.Id, e.Fecha, Aspecto = e.Aspecto!.Nombre, e.Puntuacion, e.Comentario, Evaluador = e.Administrador!.NombreCompleto })
                .ToListAsync();
            evaluaciones = new
            {
                Promedio = lista.Count > 0 ? Math.Round(lista.Average(e => e.Puntuacion), 2) : (double?)null,
                Cantidad = lista.Count,
                PorAspecto = lista.GroupBy(e => e.Aspecto)
                    .Select(g => new { Aspecto = g.Key, Cantidad = g.Count(), Promedio = Math.Round(g.Average(e => e.Puntuacion), 2) })
                    .OrderBy(a => a.Aspecto),
                Ultimas = lista.Take(10),
            };
        }

        // Calificación de los socios (aparte de la evaluación interna). El admin ve quién calificó.
        object? calificacionSocios = null;
        if (esAdmin)
        {
            var mes = Reloj.InicioMes(Reloj.Hoy);
            var cals = await _db.CalificacionesCoach.Where(c => c.PersonalId == id)
                .OrderByDescending(c => c.Periodo).ThenByDescending(c => c.FechaCambio ?? c.FechaCreacion)
                .Select(c => new
                {
                    c.Id, c.Periodo, c.Puntuacion, c.Comentario, Fecha = c.FechaCambio ?? c.FechaCreacion,
                    c.UsuarioId, Socio = c.Usuario!.Nombres + " " + c.Usuario.Apellidos, c.Usuario.Codigo,
                })
                .ToListAsync();
            var esteMes = cals.Where(c => c.Periodo == mes).ToList();
            calificacionSocios = new
            {
                Cantidad = cals.Count,
                Promedio = cals.Count > 0 ? Math.Round(cals.Average(c => (double)c.Puntuacion), 2) : (double?)null,
                CantidadMes = esteMes.Count,
                PromedioMes = esteMes.Count > 0 ? Math.Round(esteMes.Average(c => (double)c.Puntuacion), 2) : (double?)null,
                Ultimas = cals.Take(10),
            };
        }

        return Ok(new
        {
            x.Id, x.Codigo, x.Nombres, x.Apellidos, NombreCompleto = x.NombreCompleto,
            x.CategoriaId, Categoria = x.Categoria?.Nombre, x.Telefono, x.Email, x.FechaIngreso, x.Estado,
            FotoId = x.FotoPerfilId,
            SueldoMensual = esAdmin ? x.SueldoMensual : null,
            EnTurno = jornadas.Any(j => j.Salida == null),
            Certificados = certificados,
            Jornadas = jornadas,
            Evaluaciones = evaluaciones,
            CalificacionSocios = calificacionSocios,
        });
    }

    [HttpPost, Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Crear(PersonalDto dto)
    {
        var p = new Personal { Estado = "activo" };
        await Copiar(dto, p);
        _db.Personal.Add(p);
        await _db.SaveChangesAsync();
        return Ok(new { p.Id, mensaje = $"Empleado {p.NombreCompleto} registrado." });
    }

    [HttpPut("{id:int}"), Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> Editar(int id, PersonalDto dto)
    {
        var p = await _db.Personal.FindAsync(id) ?? throw ReglaException.NoEncontrado("El empleado");
        await Copiar(dto, p);
        await _db.SaveChangesAsync();
        return Ok(new { mensaje = "Datos actualizados." });
    }

    [HttpPut("{id:int}/foto"), Authorize(Roles = Roles.Administrador)]
    [Consumes("multipart/form-data")]
    public async Task<IActionResult> Foto(int id, IFormFile foto)
    {
        var p = await _db.Personal.FindAsync(id) ?? throw ReglaException.NoEncontrado("El empleado");
        _archivos.Validar(foto, soloImagenes: true);
        var archivo = await _archivos.GuardarAsync(foto, Valores.FotoPersonal, User.CuentaId());
        try
        {
            p.FotoPerfil = archivo;
            await _db.SaveChangesAsync();
        }
        catch
        {
            _archivos.EliminarFisico(archivo);
            throw;
        }
        return Ok(new { fotoId = archivo.Id, mensaje = "Foto actualizada." });
    }

    /// <summary>Activa o desactiva. No se desactiva a quien tiene una jornada abierta.</summary>
    [HttpPost("{id:int}/estado"), Authorize(Roles = Roles.Administrador)]
    public async Task<IActionResult> CambiarEstado(int id)
    {
        var p = await _db.Personal.FindAsync(id) ?? throw ReglaException.NoEncontrado("El empleado");
        if (p.Estado == "activo" && await _db.JornadasPersonal.AnyAsync(j => j.PersonalId == id && j.FechaHoraSalida == null))
            throw new ReglaException($"{p.NombreCompleto} tiene una jornada abierta: registra su salida primero.");
        p.Estado = p.Estado == "activo" ? "inactivo" : "activo";
        await _db.SaveChangesAsync();
        return Ok(new { p.Estado, mensaje = $"{p.NombreCompleto} ahora está {p.Estado}." });
    }

    /// <summary>Agrega un certificado (PDF o imagen hasta 5 MB).</summary>
    [HttpPost("{id:int}/certificados"), Authorize(Roles = Roles.Administrador)]
    [Consumes("multipart/form-data")]
    public async Task<IActionResult> AgregarCertificado(int id, [FromForm] CertificadoForm form)
    {
        if (!await _db.Personal.AnyAsync(x => x.Id == id)) throw ReglaException.NoEncontrado("El empleado");
        _archivos.Validar(form.Archivo, soloImagenes: false);
        var archivo = await _archivos.GuardarAsync(form.Archivo!, Valores.Certificado, User.CuentaId());
        try
        {
            _db.CertificadosPersonal.Add(new CertificadoPersonal
            {
                PersonalId = id,
                Titulo = form.Titulo.Trim(),
                Institucion = form.Institucion.Trim(),
                FechaEmision = form.FechaEmision!.Value,
                Archivo = archivo,
            });
            await _db.SaveChangesAsync();
        }
        catch
        {
            _archivos.EliminarFisico(archivo);
            throw;
        }
        return Ok(new { mensaje = "Certificado agregado." });
    }

    private async Task Copiar(PersonalDto dto, Personal p)
    {
        if (dto.Email.Opcional() is { } e && !new EmailAddressAttribute().IsValid(e))
            throw new ReglaException("El correo no es válido.");
        if (!await _db.CategoriasPersonal.AnyAsync(c => c.Id == dto.CategoriaId && c.Activa))
            throw new ReglaException("Elige una categoría válida.");
        if (dto.FechaIngreso > Reloj.Hoy)
            throw new ReglaException("La fecha de ingreso no puede ser futura.");
        p.Codigo = dto.Codigo.Trim();
        p.Nombres = dto.Nombres.Trim();
        p.Apellidos = dto.Apellidos.Trim();
        p.CategoriaId = dto.CategoriaId!.Value;
        p.Telefono = dto.Telefono.Opcional();
        p.Email = dto.Email.Opcional();
        p.FechaIngreso = dto.FechaIngreso!.Value;
        p.SueldoMensual = dto.SueldoMensual is decimal s ? Math.Round(s, 2) : null;
    }
}
