import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

/// Paleta de VillaGym (la misma del sistema web).
/// Colores con significado: fucsia = socios/entradas, aqua = personal/jornadas,
/// amarillo = evaluaciones/advertencias, violeta = mantenimiento.
class VG {
  static const indigo = Color(0xFF160B33);
  static const indigo2 = Color(0xFF24124F);
  static const indigo3 = Color(0xFF34206B);
  static const fucsia = Color(0xFFFF2E88);
  static const fucsiaOscuro = Color(0xFFC2186A);
  static const amarillo = Color(0xFFFFD23F);
  static const amarilloTexto = Color(0xFFF5B700);
  static const aqua = Color(0xFF00E5C7);
  static const aquaOscuro = Color(0xFF00957F);
  static const violeta = Color(0xFF8B5CF6);
  static const rojo = Color(0xFFF43F5E);
  static const fondo = Color(0xFFF4F2FB);
  static const borde = Color(0xFFE6E1F5);
  static const texto = Color(0xFF221A3B);
  static const gris = Color(0xFF6B6585);
  static const verde = Color(0xFF00B89E);
  static const whatsapp = Color(0xFF25D366);

  /// Títulos: Archivo, grueso y apretado.
  static TextStyle titulo({double size = 28, Color color = indigo, FontWeight peso = FontWeight.w900}) =>
      GoogleFonts.archivo(fontSize: size, fontWeight: peso, color: color, letterSpacing: -0.6, height: 1.05);

  /// Números grandes de los indicadores.
  static TextStyle cifra({double size = 34, Color color = indigo}) => GoogleFonts.archivo(
      fontSize: size, fontWeight: FontWeight.w900, color: color, letterSpacing: -1, height: 1,
      fontFeatures: const [FontFeature.tabularFigures()]);

  static TextStyle cuerpo({double size = 14, Color color = texto, FontWeight peso = FontWeight.w400}) =>
      GoogleFonts.figtree(fontSize: size, color: color, fontWeight: peso);
}

ThemeData temaVillaGym() {
  final esquema = ColorScheme.fromSeed(
    seedColor: VG.fucsia,
    primary: VG.fucsia,
    onPrimary: Colors.white,
    secondary: VG.indigo,
    onSecondary: Colors.white,
    tertiary: VG.aqua,
    error: VG.rojo,
    surface: Colors.white,
    onSurface: VG.texto,
    outline: const Color(0xFFD9D2EF),
    outlineVariant: VG.borde,
  );
  final texto = GoogleFonts.figtreeTextTheme().apply(bodyColor: VG.texto, displayColor: VG.indigo);
  final redondo = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  const tamanoBoton = Size(48, 48);

  return ThemeData(
    useMaterial3: true,
    colorScheme: esquema,
    scaffoldBackgroundColor: VG.fondo,
    textTheme: texto.copyWith(
      headlineLarge: VG.titulo(size: 32),
      headlineMedium: VG.titulo(size: 28),
      headlineSmall: VG.titulo(size: 22),
      titleLarge: VG.titulo(size: 19, peso: FontWeight.w800),
      titleMedium: GoogleFonts.figtree(fontSize: 15, fontWeight: FontWeight.w700, color: VG.indigo),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: VG.fondo,
      foregroundColor: VG.indigo,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: VG.titulo(size: 21),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: VG.borde)),
      clipBehavior: Clip.antiAlias,
    ),
    dividerTheme: const DividerThemeData(color: VG.borde, space: 1, thickness: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: VG.fucsia,
        foregroundColor: Colors.white,
        minimumSize: tamanoBoton,
        shape: redondo,
        textStyle: GoogleFonts.figtree(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(minimumSize: tamanoBoton, shape: redondo, elevation: 0),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: VG.indigo,
        minimumSize: tamanoBoton,
        shape: redondo,
        side: const BorderSide(color: Color(0xFFCFC7EA)),
        textStyle: GoogleFonts.figtree(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: VG.fucsiaOscuro,
        minimumSize: tamanoBoton,
        shape: redondo,
        textStyle: GoogleFonts.figtree(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: tamanoBoton)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD9D2EF))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD9D2EF))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: VG.fucsia, width: 2)),
      labelStyle: const TextStyle(color: VG.gris, fontWeight: FontWeight.w600),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: const BorderSide(color: VG.borde),
      backgroundColor: Colors.white,
      selectedColor: VG.indigo,
      labelStyle: GoogleFonts.figtree(fontWeight: FontWeight.w600, color: VG.indigo),
      secondaryLabelStyle: GoogleFonts.figtree(fontWeight: FontWeight.w600, color: Colors.white),
      checkmarkColor: Colors.white,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xFFFFE0EE),
      surfaceTintColor: Colors.transparent,
      labelTextStyle: WidgetStatePropertyAll(GoogleFonts.figtree(fontSize: 12, fontWeight: FontWeight.w700, color: VG.indigo)),
      iconTheme: const WidgetStatePropertyAll(IconThemeData(color: VG.indigo)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: VG.indigo,
      contentTextStyle: GoogleFonts.figtree(color: Colors.white, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: VG.titulo(size: 22),
    ),
    listTileTheme: const ListTileThemeData(iconColor: VG.indigo, minVerticalPadding: 10),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: VG.indigo, borderRadius: BorderRadius.circular(8)),
      textStyle: GoogleFonts.figtree(color: Colors.white, fontSize: 12),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: VG.fucsia),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? VG.fucsia : null),
    ),
  );
}
