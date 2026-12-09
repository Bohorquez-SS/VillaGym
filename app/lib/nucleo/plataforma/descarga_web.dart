import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// En la web se descarga con un enlace temporal.
Future<void> guardarArchivo(Uint8List bytes, String nombre, String tipo) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: tipo));
  final url = web.URL.createObjectURL(blob);
  final a = web.HTMLAnchorElement()
    ..href = url
    ..download = nombre;
  web.document.body?.append(a);
  a.click();
  a.remove();
  web.URL.revokeObjectURL(url);
}
