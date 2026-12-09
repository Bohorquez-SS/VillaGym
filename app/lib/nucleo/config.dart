import 'package:flutter/foundation.dart';

/// Dirección de la API.
///
/// Se puede fijar al compilar: `--dart-define=API_URL=http://192.168.1.50:5080`.
/// Si no se fija:
///  * web: el mismo equipo desde donde se abrió la página, puerto 5080;
///  * emulador de Android: 10.0.2.2 (así ve el emulador a la PC);
///  * resto: localhost.
const _apiDefinida = String.fromEnvironment('API_URL');

String get apiBase {
  if (_apiDefinida.isNotEmpty) return _apiDefinida;
  if (kIsWeb) {
    final host = Uri.base.host.isEmpty ? 'localhost' : Uri.base.host;
    return '${Uri.base.scheme == 'https' ? 'https' : 'http'}://$host:5080';
  }
  if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:5080';
  return 'http://localhost:5080';
}

/// Datos fijos del gimnasio (landing y comprobantes).
class Gimnasio {
  static const nombre = 'VillaGym';
  static const direccion = 'Av. América 1234, Cochabamba';
  static const telefono = '+591 700 00000';
  static const email = 'hola@villagym.test';
}
