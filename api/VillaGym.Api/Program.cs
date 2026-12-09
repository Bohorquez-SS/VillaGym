using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi;
using VillaGym.Api.Datos;
using VillaGym.Api.Infraestructura;
using VillaGym.Api.Servicios;

// Cultura fija (español de Bolivia) para los textos de los mensajes, sin depender del servidor
var cultura = System.Globalization.CultureInfo.GetCultureInfo("es-BO");
System.Globalization.CultureInfo.DefaultThreadCurrentCulture = cultura;
System.Globalization.CultureInfo.DefaultThreadCurrentUICulture = cultura;

var builder = WebApplication.CreateBuilder(args);

// ---------- Base de datos (database-first: el esquema lo crean los scripts de database/) ----------
builder.Services.AddDbContext<VillaGymContext>(o =>
    o.UseSqlServer(builder.Configuration.GetConnectionString("VillaGymDb")));

// ---------- Servicios del dominio ----------
builder.Services.AddScoped<ArchivoService>();
builder.Services.AddScoped<NotificacionService>();
builder.Services.AddScoped<MembresiaService>();
builder.Services.AddScoped<AsistenciaService>();
builder.Services.AddScoped<TokenService>();
builder.Services.AddScoped<TokenAppService>();
builder.Services.AddScoped<AccesoSocioService>();
builder.Services.AddScoped<SeguimientoService>();
builder.Services.AddHostedService<MembresiasWorker>();   // sp_actualizar_membresias al arrancar y cada 30 min

// ---------- JWT ----------
var jwt = builder.Configuration.GetSection("Jwt").Get<OpcionesJwt>() ?? new OpcionesJwt();
if (jwt.Clave.Length < 32)
    throw new InvalidOperationException("Configura Jwt:Clave con al menos 32 caracteres (appsettings o User Secrets).");
builder.Services.Configure<OpcionesJwt>(builder.Configuration.GetSection("Jwt"));

builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(o =>
    {
        o.MapInboundClaims = false;   // conserva los nombres cortos: sub, name, role
        o.TokenValidationParameters = new TokenValidationParameters
        {
            ValidIssuer = jwt.Emisor,
            ValidAudience = jwt.Audiencia,
            IssuerSigningKey = jwt.Llave(),
            ValidateIssuerSigningKey = true,
            ClockSkew = TimeSpan.FromSeconds(30),
            NameClaimType = Reclamos.Nombre,
            RoleClaimType = Reclamos.Rol,
        };
        o.Events = new JwtBearerEvents
        {
            // En cada petición se lee la cuenta de la base: si la desactivaron responde 401,
            // y si le cambiaron el rol se usa el rol nuevo sin volver a iniciar sesión.
            OnTokenValidated = SesionActiva.ValidarAsync,
            OnChallenge = async ctx =>
            {
                ctx.HandleResponse();
                ctx.Response.StatusCode = StatusCodes.Status401Unauthorized;
                await ctx.Response.WriteAsJsonAsync(new RespuestaError(
                    ctx.AuthenticateFailure?.Message == SesionActiva.CuentaInactiva
                        ? "Tu cuenta fue desactivada. Habla con el administrador."
                        : "Tu sesión terminó. Vuelve a iniciar sesión."));
            },
            OnForbidden = async ctx =>
            {
                ctx.Response.StatusCode = StatusCodes.Status403Forbidden;
                await ctx.Response.WriteAsJsonAsync(new RespuestaError("Tu rol no tiene permiso para esta acción."));
            },
        };
    });

// Todo exige sesión DEL PERSONAL (administrador o recepción), salvo lo marcado con
// [AllowAnonymous] (login, landing). Los controladores de la app del socio y del
// instructor declaran su propio [Authorize(Roles = ...)], que reemplaza esta regla:
// así un token de socio nunca sirve para las pantallas del personal.
builder.Services.AddAuthorization(o =>
    o.FallbackPolicy = new AuthorizationPolicyBuilder()
        .RequireAuthenticatedUser()
        .RequireRole(VillaGym.Api.Modelos.Roles.Todos)
        .Build());

// ---------- Controladores y JSON ----------
builder.Services.AddControllers()
    .AddJsonOptions(o =>
    {
        o.JsonSerializerOptions.PropertyNamingPolicy = JsonNamingPolicy.CamelCase;
        o.JsonSerializerOptions.DefaultIgnoreCondition = JsonIgnoreCondition.Never;
    })
    .ConfigureApiBehaviorOptions(o =>
    {
        // Errores de validación con el mismo formato { mensaje, errores }
        o.InvalidModelStateResponseFactory = ctx =>
        {
            // JSON mal formado o con tipos equivocados: un solo mensaje claro (sin detalles técnicos en inglés)
            if (ctx.ModelState.Keys.Any(k => k.StartsWith('$')))
                return new BadRequestObjectResult(new RespuestaError("Los datos enviados no tienen el formato correcto."));
            var errores = ctx.ModelState.Where(e => e.Value?.Errors.Count > 0)
                .ToDictionary(e => JsonNamingPolicy.CamelCase.ConvertName(e.Key),
                              e => e.Value!.Errors.Select(x => string.IsNullOrEmpty(x.ErrorMessage) ? "Valor no válido." : x.ErrorMessage).ToArray());
            var primero = errores.Values.SelectMany(v => v).FirstOrDefault() ?? "Revisa los datos.";
            return new BadRequestObjectResult(new RespuestaError(primero, null, errores));
        };
    });
builder.Services.AddExceptionHandler<ManejadorErrores>();
builder.Services.AddProblemDetails();

// Archivos: hasta 5 MB cada uno (varias evidencias por envío)
builder.Services.Configure<FormOptions>(o => o.MultipartBodyLengthLimit = 30 * 1024 * 1024);
builder.WebHost.ConfigureKestrel(o => o.Limits.MaxRequestBodySize = 30 * 1024 * 1024);

// ---------- CORS para la app web ----------
var origenes = builder.Configuration.GetSection("Cors:Origenes").Get<string[]>() ?? Array.Empty<string>();
builder.Services.AddCors(o => o.AddDefaultPolicy(p => p
    .SetIsOriginAllowed(origen =>
        origenes.Contains(origen, StringComparer.OrdinalIgnoreCase) ||
        // En desarrollo, Flutter web usa un puerto distinto en cada ejecución
        (builder.Environment.IsDevelopment() && Uri.TryCreate(origen, UriKind.Absolute, out var u) && u.IsLoopback))
    .AllowAnyHeader()
    .AllowAnyMethod()
    .AllowCredentials()
    .WithExposedHeaders("Content-Disposition")));

// ---------- Swagger (solo en desarrollo) ----------
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen(o =>
{
    o.SwaggerDoc("v1", new OpenApiInfo
    {
        Title = "VillaGym API",
        Version = "v1",
        Description = "API del sistema de gestión de gimnasio VillaGym (Programación Móvil III · Univalle).",
    });
    o.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
    {
        Type = SecuritySchemeType.Http,
        Scheme = "bearer",
        BearerFormat = "JWT",
        Description = "Pega aquí el accessToken que devuelve POST /api/auth/login.",
    });
    o.AddSecurityRequirement(doc => new OpenApiSecurityRequirement
    {
        [new OpenApiSecuritySchemeReference("Bearer", doc)] = new List<string>(),
    });
    var xml = Path.Combine(AppContext.BaseDirectory, "VillaGym.Api.xml");
    if (File.Exists(xml)) o.IncludeXmlComments(xml);
});

var app = builder.Build();

app.UseExceptionHandler();
if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI(o => o.DocumentTitle = "VillaGym API");
}

app.UseCors();
app.UseAuthentication();
app.UseAuthorization();
app.MapControllers();
app.MapGet("/", () => Results.Redirect(app.Environment.IsDevelopment() ? "/swagger" : "/api/publico/estado")).AllowAnonymous();

app.Run();
