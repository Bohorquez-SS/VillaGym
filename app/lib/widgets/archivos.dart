import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../nucleo/api.dart';
import '../nucleo/plataforma/descarga.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';

/// Archivo elegido en el equipo, listo para subir.
class ArchivoLocal {
  ArchivoLocal(this.bytes, this.nombre);

  final Uint8List bytes;
  final String nombre;

  String get extension => nombre.contains('.') ? nombre.split('.').last.toLowerCase() : '';
  bool get esPdf => extension == 'pdf';
  String get tipo => esPdf ? 'application/pdf' : (extension == 'png' ? 'image/png' : 'image/jpeg');

  MultipartFile parte() => MultipartFile.fromBytes(bytes, filename: nombre, contentType: DioMediaType.parse(tipo));
}

const maxBytes = 5 * 1024 * 1024;

/// Revisa tamaño y tipo antes de subir (la API vuelve a validar la firma real del archivo).
String? validarLocal(ArchivoLocal a, {bool soloImagenes = false}) {
  final permitidas = soloImagenes ? ['jpg', 'jpeg', 'png'] : ['jpg', 'jpeg', 'png', 'pdf'];
  if (!permitidas.contains(a.extension)) {
    return soloImagenes ? 'La foto debe ser JPG o PNG.' : 'El archivo debe ser JPG, PNG o PDF.';
  }
  if (a.bytes.length > maxBytes) return '«${a.nombre}» pesa más de 5 MB.';
  return null;
}

/// Elige una foto: en el celular pregunta si usar la cámara o la galería.
Future<ArchivoLocal?> elegirFoto(BuildContext context) async {
  ImageSource fuente = ImageSource.gallery;
  if (!kIsWeb) {
    final f = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera), title: const Text('Tomar foto'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library), title: const Text('Elegir de la galería'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      ),
    );
    if (f == null) return null;
    fuente = f;
  }
  try {
    final x = await ImagePicker().pickImage(source: fuente, maxWidth: 1200, maxHeight: 1200, imageQuality: 85);
    if (x == null) return null;
    var nombre = x.name;
    if (!nombre.contains('.')) nombre = '$nombre.jpg';
    final a = ArchivoLocal(await x.readAsBytes(), nombre);
    final error = validarLocal(a, soloImagenes: true);
    if (error != null) {
      avisar(error, error: true);
      return null;
    }
    return a;
  } catch (e) {
    avisar('No se pudo abrir la cámara o la galería: $e', error: true);
    return null;
  }
}

/// Elige uno o varios archivos JPG, PNG o PDF (certificados, evidencias).
Future<List<ArchivoLocal>> elegirArchivos({bool varios = false, bool conCamara = false, BuildContext? context}) async {
  if (conCamara && !kIsWeb && context != null) {
    final usarCamara = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera), title: const Text('Tomar foto'), onTap: () => Navigator.pop(c, true)),
          ListTile(leading: const Icon(Icons.attach_file), title: const Text('Elegir archivo (foto o PDF)'), onTap: () => Navigator.pop(c, false)),
        ]),
      ),
    );
    if (usarCamara == null) return [];
    if (usarCamara) {
      final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1600, imageQuality: 85);
      if (x == null) return [];
      final a = ArchivoLocal(await x.readAsBytes(), x.name.contains('.') ? x.name : '${x.name}.jpg');
      final error = validarLocal(a);
      if (error != null) {
        avisar(error, error: true);
        return [];
      }
      return [a];
    }
  }
  const extensiones = ['jpg', 'jpeg', 'png', 'pdf'];
  final elegidos = varios
      ? await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: extensiones)
      : [?await FilePicker.pickFile(type: FileType.custom, allowedExtensions: extensiones)];
  final lista = <ArchivoLocal>[];
  for (final f in elegidos) {
    final a = ArchivoLocal(await f.readAsBytes(), f.name);
    final error = validarLocal(a);
    if (error != null) {
      avisar(error, error: true);
      return [];
    }
    lista.add(a);
  }
  return lista;
}

/// Abre un archivo guardado en la API: imágenes en un visor, PDF en el visor de impresión.
Future<void> abrirArchivo(BuildContext context, int id, {String? nombre, String? tipo}) async {
  try {
    final r = await api.bytes('/api/archivos/$id');
    final t = (r.tipo ?? tipo ?? '').toLowerCase();
    final n = r.nombre ?? nombre ?? 'archivo-$id';
    if (t.contains('pdf') || n.toLowerCase().endsWith('.pdf')) {
      await Printing.layoutPdf(onLayout: (_) async => r.bytes, name: n);
      return;
    }
    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (c) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: InteractiveViewer(child: Image.memory(r.bytes, semanticLabel: n))),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton.icon(onPressed: () => guardarArchivo(r.bytes, n, t.isEmpty ? 'image/jpeg' : t), icon: const Icon(Icons.download), label: const Text('Descargar')),
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cerrar')),
            ]),
          ),
        ]),
      ),
    );
  } catch (e) {
    avisar(ApiError.desde(e).mensaje, error: true);
  }
}

/// Miniatura de un archivo de la API (imagen) o ícono de PDF.
class Miniatura extends StatelessWidget {
  const Miniatura({super.key, required this.id, required this.nombre, this.esPdf = false, this.tamano = 110});

  final int id;
  final String nombre;
  final bool esPdf;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => abrirArchivo(context, id, nombre: nombre),
      child: Container(
        width: tamano,
        height: tamano,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: VG.borde), color: const Color(0xFFFAF9FE)),
        clipBehavior: Clip.antiAlias,
        child: esPdf
            ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.picture_as_pdf, color: VG.rojo, size: 36),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(nombre, maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: VG.cuerpo(size: 11)),
                ),
              ])
            : FutureBuilder<Uint8List?>(
                future: cargarArchivo(id),
                builder: (_, s) => s.data == null
                    ? const Center(child: Icon(Icons.image_outlined, color: VG.gris))
                    : Image.memory(s.data!, fit: BoxFit.cover, semanticLabel: nombre),
              ),
      ),
    );
  }
}
