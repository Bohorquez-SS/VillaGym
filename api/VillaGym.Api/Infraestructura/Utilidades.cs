using System.Security.Claims;
using VillaGym.Api.Modelos;

namespace VillaGym.Api.Infraestructura;

public static class Extensiones
{
    /// <summary>Id de la cuenta que hace la petición (claim «sub» del token).</summary>
    public static int CuentaId(this ClaimsPrincipal user) =>
        int.Parse(user.FindFirstValue(Reclamos.Id)!);

    public static bool EsAdmin(this ClaimsPrincipal user) => user.IsInRole(Roles.Administrador);

    /// <summary>usuarios.id del socio o personal.id del instructor que usa la app.</summary>
    public static int PersonaId(this ClaimsPrincipal user) =>
        int.Parse(user.FindFirstValue(Reclamos.Persona)!);

    public static string TipoCuenta(this ClaimsPrincipal user) =>
        user.FindFirstValue(Reclamos.Tipo) ?? TiposCuenta.Personal;
}

/// <summary>Nombres cortos de los claims del token de acceso.</summary>
public static class Reclamos
{
    public const string Id = "sub";
    public const string Nombre = "name";
    public const string Rol = "role";
    public const string Usuario = "usuario";
    /// <summary>personal (web), socio o instructor. Los tokens viejos sin este claim son de personal.</summary>
    public const string Tipo = "tipo";
    /// <summary>Id del socio (usuarios.id) o del empleado (personal.id) de la cuenta de la app.</summary>
    public const string Persona = "persona";
}

public static class Textos
{

    /// <summary>Texto sin espacios sobrantes, o null si quedó vacío (campos opcionales).</summary>
    public static string? Opcional(this string? texto) =>
        string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();

    /// <summary>Recorta el texto al largo de la columna.</summary>
    public static string Max(this string texto, int largo) => texto.Length <= largo ? texto : texto[..largo];
}

/// <summary>Reglas de contraseña y de bloqueo por intentos fallidos.</summary>
public static class Contrasenas
{
    public const int MaxIntentos = 5;
    public static readonly TimeSpan Bloqueo = TimeSpan.FromMinutes(15);

    /// <summary>Devuelve null si la contraseña es aceptable, o el motivo.</summary>
    public static string? Validar(string? clave)
    {
        if (string.IsNullOrEmpty(clave) || clave.Length < 8) return "La contraseña debe tener al menos 8 caracteres.";
        if (clave.Length > 100) return "La contraseña es demasiado larga (máximo 100 caracteres).";
        if (!clave.Any(char.IsLetter) || !clave.Any(char.IsDigit)) return "La contraseña debe tener letras y números.";
        return null;
    }
}

/// <summary>
/// Enlaces wa.me para recordar la mensualidad por WhatsApp. No envía nada solo:
/// abre WhatsApp con el mensaje escrito y la recepción lo envía.
/// </summary>
public static class WhatsApp
{
    public const string Gimnasio = "VillaGym";

    /// <summary>
    /// Número en formato internacional sin "+", o null si no parece un celular válido.
    /// Un número boliviano de 8 dígitos (6xxxxxxx o 7xxxxxxx) recibe el prefijo 591.
    /// </summary>
    public static string? Numero(string? telefono)
    {
        if (string.IsNullOrWhiteSpace(telefono)) return null;
        var d = new string(telefono.Where(char.IsDigit).ToArray());
        if (d.StartsWith("00")) d = d[2..];
        if (d.Length == 8 && (d[0] == '6' || d[0] == '7')) return "591" + d;
        if (d.Length is >= 10 and <= 15) return d;
        return null;
    }

    /// <summary>Enlace para abrir el chat con el mensaje escrito, o null si no hay número válido.</summary>
    public static string? Enlace(string? telefono, string nombres, DateOnly? vence)
    {
        var n = Numero(telefono);
        return n is null ? null : $"https://wa.me/{n}?text={Uri.EscapeDataString(Recordatorio(nombres, vence, Reloj.Hoy))}";
    }

    /// <summary>Mensaje según si la mensualidad ya venció, vence hoy o vence pronto.</summary>
    public static string Recordatorio(string nombres, DateOnly? vence, DateOnly hoy)
    {
        var nombre = nombres.Split(' ', StringSplitOptions.RemoveEmptyEntries).FirstOrDefault() ?? nombres;
        if (vence is null)
            return $"Hola {nombre}, te escribimos de {Gimnasio}. Aún no tienes un plan activo: pásate por recepción para inscribirte y empezar a entrenar. ¡Te esperamos!";
        if (vence.Value < hoy)
            return $"Hola {nombre}, te escribimos de {Gimnasio}. Tu plan venció el {vence.Value:dd/MM/yyyy}. Renuévalo en recepción para seguir entrenando. ¡Te esperamos!";
        if (vence.Value == hoy)
            return $"Hola {nombre}, te escribimos de {Gimnasio}. Tu plan vence hoy. Renuévalo en recepción para no perder ningún día de entrenamiento.";
        var dias = vence.Value.DayNumber - hoy.DayNumber;
        return $"Hola {nombre}, te escribimos de {Gimnasio}. Tu plan vence el {vence.Value:dd/MM/yyyy} ({(dias == 1 ? "mañana" : $"en {dias} días")}). Si renuevas antes, los meses nuevos empiezan cuando termine el actual y no pierdes ningún día.";
    }
}
