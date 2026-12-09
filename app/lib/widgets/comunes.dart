import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/tema.dart';

/// Mensajero global (toasts de éxito y error).
final mensajero = GlobalKey<ScaffoldMessengerState>();

void avisar(String mensaje, {bool error = false}) {
  final m = mensajero.currentState;
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    backgroundColor: error ? VG.rojo : VG.indigo,
    duration: Duration(seconds: error ? 6 : 3),
    content: Row(children: [
      Icon(error ? Icons.error_outline : Icons.check_circle, color: error ? Colors.white : VG.aqua),
      const SizedBox(width: 10),
      Expanded(child: Text(mensaje)),
    ]),
  ));
}

/// Ejecuta una acción contra la API: muestra el mensaje de éxito o el error traducido.
/// Devuelve null si falló.
Future<T?> intentar<T>(Future<T> Function() accion, {String? exito}) async {
  try {
    final r = await accion();
    if (exito != null) avisar(exito);
    return r;
  } catch (e) {
    avisar(ApiError.desde(e).mensaje, error: true);
    return null;
  }
}

/// Mensaje que devuelve la API en {mensaje}.
String mensajeDe(Object? r, [String otro = 'Listo.']) => r is Map && r['mensaje'] != null ? r['mensaje'].toString() : otro;

bool esAncho(BuildContext c) => MediaQuery.sizeOf(c).width >= 1000;
bool esAngosto(BuildContext c) => MediaQuery.sizeOf(c).width < 600;

/// Cabecera de cada pantalla: título grande y acciones.
class Cabecera extends StatelessWidget {
  const Cabecera(this.titulo, {super.key, this.subtitulo, this.acciones = const []});

  final String titulo;
  final String? subtitulo;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) {
    final angosto = esAngosto(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 10,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Semantics(header: true, child: Text(titulo, style: VG.titulo(size: angosto ? 26 : 32))),
            if (subtitulo != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(subtitulo!, style: VG.cuerpo(color: VG.gris))),
          ]),
          if (acciones.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: acciones),
        ],
      ),
    );
  }
}

/// Tarjeta blanca con encabezado.
class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, this.titulo, this.accion, required this.child, this.relleno = EdgeInsets.zero, this.icono});

  final String? titulo;
  final IconData? icono;
  final Widget? accion;
  final Widget child;
  final EdgeInsets relleno;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (titulo != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
            child: Row(children: [
              if (icono != null) ...[Icon(icono, size: 20, color: VG.fucsia), const SizedBox(width: 8)],
              Expanded(child: Text(titulo!, style: VG.titulo(size: 18, peso: FontWeight.w800))),
              ?accion,
            ]),
          ),
          const Divider(),
        ],
        Padding(padding: relleno, child: child),
      ]),
    );
  }
}

/// Indicador con franja de color a la izquierda.
class Kpi extends StatelessWidget {
  const Kpi({super.key, required this.titulo, required this.valor, this.sub, this.color = VG.fucsia, this.icono, this.alTocar});

  final String titulo;
  final String valor;
  final Widget? sub;
  final Color color;
  final IconData? icono;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: alTocar,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 5))),
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Text(titulo, style: VG.cuerpo(size: 13, color: VG.gris, peso: FontWeight.w600), maxLines: 2)),
              if (icono != null) Icon(icono, color: color, size: 20),
            ]),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(valor, style: VG.cifra(size: esAngosto(context) ? 28 : 34))),
            if (sub != null) ...[const SizedBox(height: 4), DefaultTextStyle(style: VG.cuerpo(size: 12.5, color: VG.gris), child: sub!)],
          ]),
        ),
      ),
    );
  }
}

/// Rejilla de KPIs que se adapta al ancho (2, 3, 4 o 6 columnas).
class RejillaKpis extends StatelessWidget {
  const RejillaKpis({super.key, required this.hijos, this.maxColumnas = 6});

  final List<Widget> hijos;
  final int maxColumnas;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      var cols = c.maxWidth >= 1250 ? 6 : c.maxWidth >= 900 ? 4 : c.maxWidth >= 640 ? 3 : 2;
      if (cols > maxColumnas) cols = maxColumnas;
      if (cols > hijos.length) cols = hijos.length;
      const sep = 12.0;
      final ancho = (c.maxWidth - sep * (cols - 1)) / cols;
      return Wrap(spacing: sep, runSpacing: sep, children: [for (final h in hijos) SizedBox(width: ancho, child: h)]);
    });
  }
}

/// Distribuye tarjetas en dos columnas en pantallas anchas.
class DosColumnas extends StatelessWidget {
  const DosColumnas({super.key, required this.izquierda, required this.derecha, this.flexIzq = 2, this.flexDer = 1});

  final Widget izquierda, derecha;
  final int flexIzq, flexDer;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 900) return Column(children: [izquierda, const SizedBox(height: 14), derecha]);
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: flexIzq, child: izquierda),
        const SizedBox(width: 14),
        Expanded(flex: flexDer, child: derecha),
      ]);
    });
  }
}

class Cargando extends StatelessWidget {
  const Cargando({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
}

class VistaError extends StatelessWidget {
  const VistaError(this.error, {super.key, this.reintentar});

  final Object error;
  final VoidCallback? reintentar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off, size: 44, color: VG.rojo),
          const SizedBox(height: 10),
          Text(ApiError.desde(error).mensaje, textAlign: TextAlign.center, style: VG.cuerpo(peso: FontWeight.w600)),
          if (reintentar != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(onPressed: reintentar, icon: const Icon(Icons.refresh), label: const Text('Reintentar')),
          ],
        ]),
      ),
    );
  }
}

class Vacio extends StatelessWidget {
  const Vacio(this.texto, {super.key, this.icono = Icons.inbox_outlined});

  final String texto;
  final IconData icono;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(children: [
          Icon(icono, size: 36, color: const Color(0xFFA99CD3)),
          const SizedBox(height: 8),
          Text(texto, textAlign: TextAlign.center, style: VG.cuerpo(color: VG.gris)),
        ]),
      );
}

/// Etiqueta redondeada de color (estado, prioridad, categoría).
class Etiqueta extends StatelessWidget {
  const Etiqueta(this.texto, {super.key, this.color = VG.violeta, this.icono});

  final String texto;
  final Color color;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    final fondo = Color.alphaBlend(color.withValues(alpha: 0.14), Colors.white);
    final tinta = Color.lerp(color, Colors.black, 0.35)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icono != null) ...[Icon(icono, size: 13, color: tinta), const SizedBox(width: 4)],
        Text(texto, style: VG.cuerpo(size: 12, color: tinta, peso: FontWeight.w700)),
      ]),
    );
  }
}

Color colorEstado(String? estado) => switch (estado) {
      'activo' || 'al_dia' || 'cerrado' => VG.verde,
      'inactivo' || 'vencido' => VG.rojo,
      'en_proceso' => VG.violeta,
      'abierto' => VG.amarilloTexto,
      _ => VG.gris,
    };

String textoEstado(String? estado) => switch (estado) {
      'en_proceso' => 'En proceso',
      'abierto' => 'Abierto',
      'cerrado' => 'Cerrado',
      'activo' => 'Activo',
      'inactivo' => 'Inactivo',
      null => '—',
      _ => mayuscula(estado.replaceAll('_', ' ')),
    };

Color colorPrioridad(String? p) => switch (p) { 'alta' => VG.rojo, 'media' => VG.amarilloTexto, _ => VG.verde };

/// Caché en memoria de las fotos (se piden con la sesión).
final _cacheFotos = <int, Uint8List>{};
final _pidiendo = <int, Future<Uint8List?>>{};

Future<Uint8List?> cargarArchivo(int id) {
  final c = _cacheFotos[id];
  if (c != null) return Future.value(c);
  return _pidiendo[id] ??= api.bytes('/api/archivos/$id').then<Uint8List?>((r) {
    if (_cacheFotos.length > 200) _cacheFotos.remove(_cacheFotos.keys.first);
    return _cacheFotos[id] = r.bytes;
  }).catchError((_) => null).whenComplete(() => _pidiendo.remove(id));
}

/// Fotos que se piden por una ruta de la API con sesión (app del socio o del instructor).
final _cacheRutas = <String, Uint8List?>{};
final _pidiendoRutas = <String, Future<Uint8List?>>{};

Future<Uint8List?> cargarRuta(String ruta) {
  if (_cacheRutas.containsKey(ruta)) return Future.value(_cacheRutas[ruta]);
  return _pidiendoRutas[ruta] ??= api.bytes(ruta).then<Uint8List?>((r) => _cacheRutas[ruta] = r.bytes).catchError((_) {
    _cacheRutas[ruta] = null; // sin foto (404): no se vuelve a pedir
    return null;
  }).whenComplete(() => _pidiendoRutas.remove(ruta));
}

/// Olvida las fotos pedidas por ruta (al cerrar sesión o cambiar de cuenta).
void olvidarFotos() => _cacheRutas.clear();

/// Foto redonda de una persona, o sus iniciales si no tiene.
class Foto extends StatelessWidget {
  const Foto({super.key, this.archivoId, required this.nombre, this.tamano = 40, this.url, this.ruta});

  /// Ruta de la API que entrega la foto (p. ej. /api/socio/foto).
  final String? ruta;

  final int? archivoId;
  final String nombre;
  final double tamano;

  /// Ruta alternativa (fotos públicas de la landing).
  final String? url;

  @override
  Widget build(BuildContext context) {
    final iniciales = Container(
      width: tamano,
      height: tamano,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: Color(0xFFEDE7FB), shape: BoxShape.circle),
      child: Text(iniciales_(nombre), style: VG.cuerpo(size: tamano * 0.36, color: const Color(0xFF7D6CB8), peso: FontWeight.w800)),
    );
    Widget img(Uint8List b) => ClipOval(
          child: Image.memory(b, width: tamano, height: tamano, fit: BoxFit.cover, gaplessPlayback: true, semanticLabel: 'Foto de $nombre',
              errorBuilder: (_, _, _) => iniciales),
        );
    if (url != null) {
      return ClipOval(
          child: Image.network(url!, width: tamano, height: tamano, fit: BoxFit.cover, semanticLabel: 'Foto de $nombre', errorBuilder: (_, _, _) => iniciales));
    }
    if (ruta != null) {
      if (_cacheRutas.containsKey(ruta)) return _cacheRutas[ruta] == null ? iniciales : img(_cacheRutas[ruta]!);
      return FutureBuilder<Uint8List?>(
        future: cargarRuta(ruta!),
        builder: (_, s) => s.data == null ? iniciales : img(s.data!),
      );
    }
    final id = archivoId;
    if (id == null) return Semantics(label: 'Sin foto: $nombre', child: iniciales);
    final c = _cacheFotos[id];
    if (c != null) return img(c);
    return FutureBuilder<Uint8List?>(
      future: cargarArchivo(id),
      builder: (_, s) => s.data == null ? iniciales : img(s.data!),
    );
  }

  static String iniciales_(String n) => iniciales(n);
}

/// Botón verde que abre WhatsApp con el mensaje armado por la API.
/// No se muestra si no hay un número válido.
class BotonWhatsApp extends StatelessWidget {
  const BotonWhatsApp(this.enlace, {super.key, this.texto = 'WhatsApp', this.compacto = false});

  final String? enlace;
  final String texto;
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    final e = enlace;
    if (e == null || e.isEmpty) return const SizedBox.shrink();
    void abrir() => launchUrl(Uri.parse(e), mode: LaunchMode.externalApplication);
    if (compacto) {
      return IconButton(
        tooltip: 'Enviar recordatorio por WhatsApp',
        onPressed: abrir,
        style: IconButton.styleFrom(backgroundColor: VG.whatsapp, foregroundColor: Colors.white),
        icon: const Icon(Icons.chat),
      );
    }
    return FilledButton.icon(
      onPressed: abrir,
      style: FilledButton.styleFrom(backgroundColor: VG.whatsapp),
      icon: const Icon(Icons.chat),
      label: Text(texto),
    );
  }
}

class Estrellas extends StatelessWidget {
  const Estrellas(this.valor, {super.key, this.tamano = 16});

  final double? valor;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    final v = valor ?? 0;
    return Semantics(
      label: valor == null ? 'Sin calificación' : 'Calificación ${numero(v, decimales: 1)} de 5',
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= v + 0.25 ? Icons.star : (i - v <= 0.75 ? Icons.star_half : Icons.star_border), size: tamano, color: VG.amarilloTexto),
        ]),
      ),
    );
  }
}

/// Pide confirmación. Devuelve true si la persona aceptó.
Future<bool> confirmar(BuildContext context, String titulo, String texto, {String si = 'Sí, continuar', bool peligro = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: Text(texto),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(
          style: peligro ? FilledButton.styleFrom(backgroundColor: VG.rojo) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(si),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Pide un texto (motivo de anulación, contraseña nueva…).
Future<String?> pedirTexto(BuildContext context, String titulo,
    {String etiqueta = '', String? ayuda, String si = 'Aceptar', bool oculto = false, int lineas = 1, String? Function(String)? validar}) {
  final ctrl = TextEditingController();
  final clave = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(titulo),
      content: SizedBox(
        width: 420,
        child: Form(
          key: clave,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (ayuda != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(ayuda)),
            TextFormField(
              controller: ctrl,
              autofocus: true,
              obscureText: oculto,
              maxLines: oculto ? 1 : lineas,
              decoration: InputDecoration(labelText: etiqueta),
              validator: (v) => validar?.call(v ?? '') ?? ((v ?? '').trim().isEmpty ? 'Este dato es obligatorio.' : null),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        FilledButton(
            onPressed: () {
              if (clave.currentState!.validate()) Navigator.pop(c, ctrl.text.trim());
            },
            child: Text(si)),
      ],
    ),
  );
}

/// Fila de dato: etiqueta gris y valor.
class Dato extends StatelessWidget {
  const Dato(this.etiqueta, this.valor, {super.key, this.ancho = 150});

  final String etiqueta;
  final Object? valor;
  final double ancho;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: ancho, child: Text(etiqueta, style: VG.cuerpo(color: VG.gris, peso: FontWeight.w600, size: 13))),
        Expanded(
            child: valor is Widget
                ? valor as Widget
                : SelectableText(valor == null || valor.toString().isEmpty ? '—' : valor.toString(), style: VG.cuerpo(peso: FontWeight.w600))),
      ]),
    );
  }
}

/// Campo de búsqueda con lupa.
class CampoBuscar extends StatelessWidget {
  const CampoBuscar({super.key, required this.controller, this.alCambiar, this.alEnviar, this.pista = 'Buscar…', this.ancho = 320, this.focus});

  final TextEditingController controller;
  final ValueChanged<String>? alCambiar;
  final ValueChanged<String>? alEnviar;
  final String pista;
  final double ancho;
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: esAngosto(context) ? double.infinity : ancho,
      child: TextField(
        controller: controller,
        focusNode: focus,
        onChanged: alCambiar,
        onSubmitted: alEnviar,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search, color: VG.gris),
          hintText: pista,
          suffixIcon: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => controller.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    tooltip: 'Limpiar',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      controller.clear();
                      alCambiar?.call('');
                      alEnviar?.call('');
                    }),
          ),
        ),
      ),
    );
  }
}

/// Selector de fecha en español.
Future<DateTime?> elegirFecha(BuildContext context, {DateTime? inicial, DateTime? desde, DateTime? hasta}) {
  final hoy = DateTime.now();
  return showDatePicker(
    context: context,
    locale: const Locale('es'),
    initialDate: inicial ?? hoy,
    firstDate: desde ?? DateTime(2015),
    lastDate: hasta ?? DateTime(hoy.year + 2),
  );
}

/// Campo de solo lectura que abre el calendario.
class CampoFecha extends StatelessWidget {
  const CampoFecha({super.key, required this.etiqueta, required this.valor, required this.alCambiar, this.desde, this.hasta, this.opcional = false});

  final String etiqueta;
  final DateTime? valor;
  final ValueChanged<DateTime?> alCambiar;
  final DateTime? desde, hasta;
  final bool opcional;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final d = await elegirFecha(context, inicial: valor, desde: desde, hasta: hasta);
        if (d != null) alCambiar(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixIcon: const Icon(Icons.event, color: VG.gris),
          suffixIcon: opcional && valor != null
              ? IconButton(tooltip: 'Quitar fecha', icon: const Icon(Icons.close, size: 18), onPressed: () => alCambiar(null))
              : null,
        ),
        child: Text(valor == null ? 'dd/mm/aaaa' : fecha(valor), style: VG.cuerpo(color: valor == null ? VG.gris : VG.texto)),
      ),
    );
  }
}

/// Contenedor con ancho máximo y relleno estándar para el contenido de cada pantalla.
class Contenido extends StatelessWidget {
  const Contenido({super.key, required this.children, this.alRefrescar, this.maxAncho = 1500, this.controller});

  final List<Widget> children;
  final Future<void> Function()? alRefrescar;
  final double maxAncho;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final p = esAngosto(context) ? 14.0 : 24.0;
    Widget lista = ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(p, p, p, p + 24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxAncho),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    );
    if (alRefrescar != null) lista = RefreshIndicator(onRefresh: alRefrescar!, child: lista);
    return lista;
  }
}

const separador = SizedBox(height: 14);

/// Dos campos lado a lado en pantallas anchas; uno debajo del otro en el celular.
class FilaCampos extends StatelessWidget {
  const FilaCampos(this.hijos, {super.key});

  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 520) return Column(children: [for (final h in hijos) Padding(padding: const EdgeInsets.only(bottom: 6), child: h)]);
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < hijos.length; i++) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: hijos[i])],
        ]),
      );
    });
  }
}
