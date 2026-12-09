import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'config.dart';
import 'plataforma/adaptador.dart';

/// Error de la API ya traducido: la API siempre responde {mensaje, codigo?, errores?}.
class ApiError implements Exception {
  ApiError(this.mensaje, {this.estado, this.codigo, this.errores, this.datos});

  final String mensaje;
  final int? estado;
  final String? codigo;
  final Map<String, dynamic>? errores;
  final Map<String, dynamic>? datos;

  bool get sinConexion => estado == null;

  factory ApiError.desde(Object e) {
    if (e is ApiError) return e;
    if (e is DioException) {
      final r = e.response;
      final d = r?.data;
      if (r == null) {
        return ApiError('No se pudo conectar con el servidor. Revisa que la API esté encendida y tu conexión.');
      }
      if (d is Map) {
        final m = Map<String, dynamic>.from(d);
        final codigo = m['codigo']?.toString();
        var mensaje = m['mensaje']?.toString() ?? 'Ocurrió un error (${r.statusCode}).';
        // Los errores inesperados traen un código de 6 caracteres para buscarlo en el log;
        // los códigos de regla (p. ej. «acceso_restringido») son para la app, no para mostrar.
        final esRastreo = codigo != null && RegExp(r'^[0-9A-F]{6}$').hasMatch(codigo);
        if (esRastreo && !mensaje.contains(codigo)) mensaje = '$mensaje (código $codigo)';
        return ApiError(mensaje,
            estado: r.statusCode,
            codigo: codigo,
            errores: m['errores'] is Map ? Map<String, dynamic>.from(m['errores']) : null,
            datos: m);
      }
      return ApiError(switch (r.statusCode) {
        401 => 'Tu sesión terminó. Vuelve a iniciar sesión.',
        403 => 'Tu rol no tiene permiso para esta acción.',
        404 => 'No se encontró lo que buscabas.',
        _ => 'Ocurrió un error en el servidor (${r.statusCode}).',
      }, estado: r.statusCode);
    }
    return ApiError('Ocurrió un error inesperado: $e');
  }

  @override
  String toString() => mensaje;
}

/// Una página de resultados: {items, pagina, tamano, total, paginas, resumen?}.
class Paginado<T> {
  Paginado({required this.items, required this.pagina, required this.tamano, required this.total, required this.paginas, this.resumen});

  final List<T> items;
  final int pagina, tamano, total, paginas;
  final Map<String, dynamic>? resumen;

  static Paginado<Map<String, dynamic>> deJson(dynamic j) {
    final m = Map<String, dynamic>.from(j as Map);
    return Paginado(
      items: (m['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      pagina: m['pagina'] ?? 1,
      tamano: m['tamano'] ?? 20,
      total: m['total'] ?? 0,
      paginas: m['paginas'] ?? 0,
      resumen: m['resumen'] is Map ? Map<String, dynamic>.from(m['resumen']) : null,
    );
  }
}

/// ¿El refresh token es de la app (socio «s.» o instructor «i.»)?
bool esTokenApp(String? refresh) => refresh != null && (refresh.startsWith('s.') || refresh.startsWith('i.'));

/// Guarda el refresh token. En el celular va cifrado (Keystore / Keychain).
/// En la web, el del personal no se guarda: lo lleva una cookie HttpOnly que el
/// JavaScript no puede leer. El de la app del socio/instructor sí se guarda.
class AlmacenSesion {
  static const _clave = 'vg_refresh';
  final _seguro = const FlutterSecureStorage();
  String? _memoria;

  Future<String?> leer() async {
    if (_memoria != null) return _memoria;
    try {
      return _memoria = await _seguro.read(key: _clave);
    } catch (_) {
      return null;
    }
  }

  Future<void> guardar(String? token) async {
    _memoria = token;
    try {
      if (token == null) {
        await _seguro.delete(key: _clave);
      } else {
        await _seguro.write(key: _clave, value: token);
      }
    } catch (_) {}
  }
}

/// Cliente HTTP de la app.
///  * Agrega «Authorization: Bearer …» a cada petición.
///  * Si la API responde 401, renueva el token una sola vez (aunque fallen varias
///    peticiones a la vez) y repite la petición.
///  * Si la renovación falla o la cuenta fue desactivada, avisa con [alTerminarSesion].
class Api {
  Api() {
    dio = Dio(BaseOptions(
      baseUrl: apiBase,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 40),
      headers: {'Accept': 'application/json'},
    ));
    configurarAdaptador(dio);
    dio.interceptors.add(InterceptorsWrapper(onRequest: _alPedir, onError: _alFallar));
  }

  late final Dio dio;
  final almacen = AlmacenSesion();
  String? _acceso;
  Future<Map<String, dynamic>?>? _renovando;

  /// Se llama cuando la sesión ya no sirve (con el motivo para mostrar en el login).
  void Function(String motivo)? alTerminarSesion;

  /// Se llama cada vez que se renueva el token (trae la cuenta con el rol actual).
  void Function(Map<String, dynamic> sesion)? alRenovar;

  bool get tieneAcceso => _acceso != null;

  void _alPedir(RequestOptions o, RequestInterceptorHandler h) {
    if (_acceso != null && o.headers['Authorization'] == null) {
      o.headers['Authorization'] = 'Bearer $_acceso';
    }
    h.next(o);
  }

  Future<void> _alFallar(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    final esAuth = o.path.startsWith('/api/auth/') || const ['/api/app/login', '/api/app/renovar', '/api/app/salir'].contains(o.path);
    if (e.response?.statusCode != 401 || esAuth || o.extra['reintento'] == true) {
      return h.next(e);
    }
    final mensaje = e.response?.data is Map ? (e.response!.data['mensaje']?.toString() ?? '') : '';
    if (mensaje.contains('desactivada')) {
      await _cerrarLocal(mensaje);
      return h.next(e);
    }
    final sesion = await renovar();
    if (sesion == null) return h.next(e);
    try {
      o.extra['reintento'] = true;
      o.headers['Authorization'] = 'Bearer $_acceso';
      // Un FormData ya enviado no se puede reenviar: se clona.
      if (o.data is FormData) o.data = (o.data as FormData).clone();
      final r = await dio.fetch(o);
      h.resolve(r);
    } on DioException catch (e2) {
      h.next(e2);
    }
  }

  /// Aplica una sesión recién emitida por la API (login o renovación).
  Future<void> aplicar(Map<String, dynamic> sesion) async {
    _acceso = sesion['accessToken'] as String?;
    final refresh = sesion['refreshToken'] as String?;
    await almacen.guardar(kIsWeb && !esTokenApp(refresh) ? null : refresh);
  }

  /// Renueva el token. Si ya hay una renovación en curso, espera esa misma.
  Future<Map<String, dynamic>?> renovar({bool silencioso = false}) {
    return _renovando ??= _renovarAhora(silencioso).whenComplete(() => _renovando = null);
  }

  Future<Map<String, dynamic>?> _renovarAhora(bool silencioso) async {
    final refresh = await almacen.leer();
    if (!kIsWeb && refresh == null) {
      if (!silencioso) await _cerrarLocal('Tu sesión terminó. Vuelve a iniciar sesión.');
      return null;
    }
    try {
      final ruta = esTokenApp(refresh) ? '/api/app/renovar' : '/api/auth/renovar';
      final r = await dio.post(ruta, data: {'refreshToken': refresh});
      final sesion = Map<String, dynamic>.from(r.data as Map);
      await aplicar(sesion);
      alRenovar?.call(sesion);
      return sesion;
    } on DioException catch (e) {
      final err = ApiError.desde(e);
      // Sin conexión no se cierra la sesión: puede ser un corte momentáneo.
      if (err.sinConexion) {
        if (silencioso) return null;
        throw err;
      }
      if (!silencioso) await _cerrarLocal(err.mensaje);
      _acceso = null;
      await almacen.guardar(null);
      return null;
    }
  }

  Future<void> _cerrarLocal(String motivo) async {
    _acceso = null;
    await almacen.guardar(null);
    alTerminarSesion?.call(motivo);
  }

  /// Cierra la sesión en el servidor (revoca el refresh token) y en el equipo.
  Future<void> salir() async {
    final refresh = await almacen.leer();
    try {
      await dio.post(esTokenApp(refresh) ? '/api/app/salir' : '/api/auth/salir', data: {'refreshToken': refresh});
    } catch (_) {}
    _acceso = null;
    await almacen.guardar(null);
  }

  // ---------- Atajos que devuelven el JSON o lanzan ApiError ----------

  Map<String, dynamic>? _limpiar(Map<String, dynamic>? q) {
    if (q == null) return null;
    final r = <String, dynamic>{};
    q.forEach((k, v) {
      if (v == null) return;
      if (v is String && v.trim().isEmpty) return;
      r[k] = v is DateTime ? '${v.year}-${v.month.toString().padLeft(2, '0')}-${v.day.toString().padLeft(2, '0')}' : v;
    });
    return r;
  }

  Future<T> _hacer<T>(Future<Response> Function() f) async {
    try {
      final r = await f();
      final d = r.data;
      // 204 sin cuerpo: se devuelve un mapa vacío para distinguirlo de un error.
      if (d == null || (d is String && d.isEmpty)) return <String, dynamic>{} as T;
      return d as T;
    } catch (e) {
      throw ApiError.desde(e);
    }
  }

  Future<dynamic> get(String ruta, [Map<String, dynamic>? q]) =>
      _hacer(() => dio.get(ruta, queryParameters: _limpiar(q)));

  Future<Map<String, dynamic>> getMapa(String ruta, [Map<String, dynamic>? q]) async =>
      Map<String, dynamic>.from(await get(ruta, q) as Map);

  Future<List<Map<String, dynamic>>> getLista(String ruta, [Map<String, dynamic>? q]) async =>
      (await get(ruta, q) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<Paginado<Map<String, dynamic>>> getPagina(String ruta, Map<String, dynamic> q) async =>
      Paginado.deJson(await get(ruta, q));

  Future<dynamic> post(String ruta, [Object? cuerpo]) => _hacer(() => dio.post(ruta, data: cuerpo ?? {}));

  Future<dynamic> put(String ruta, [Object? cuerpo]) => _hacer(() => dio.put(ruta, data: cuerpo ?? {}));

  Future<dynamic> delete(String ruta) => _hacer(() => dio.delete(ruta));

  /// Descarga bytes (fotos, certificados, CSV) con la sesión.
  Future<({Uint8List bytes, String? tipo, String? nombre})> bytes(String ruta, [Map<String, dynamic>? q]) async {
    try {
      final r = await dio.get<List<int>>(ruta, queryParameters: _limpiar(q), options: Options(responseType: ResponseType.bytes));
      final disp = r.headers.value('content-disposition') ?? '';
      final m = RegExp(r"filename\*=UTF-8''([^;]+)").firstMatch(disp) ?? RegExp(r'filename="?([^";]+)"?').firstMatch(disp);
      return (
        bytes: Uint8List.fromList(r.data ?? const []),
        tipo: r.headers.value('content-type'),
        nombre: m == null ? null : Uri.decodeComponent(m.group(1)!),
      );
    } catch (e) {
      throw ApiError.desde(e);
    }
  }
}

/// Única instancia del cliente (la usan la sesión y todas las pantallas).
final api = Api();
