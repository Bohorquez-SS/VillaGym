import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// En el celular el archivo se entrega con el menú «Compartir»
/// (guardar en Archivos, enviar por WhatsApp, correo…).
Future<void> guardarArchivo(Uint8List bytes, String nombre, String tipo) async {
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: nombre, mimeType: tipo)], fileNameOverrides: [nombre]));
}
