import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../nucleo/api.dart';
import '../../nucleo/recordatorios.dart';
import '../../nucleo/sesion.dart';

/// Copia local de la rutina, para verla sin conexión en el gimnasio.
/// Se borra al cerrar sesión y en cuanto la app queda restringida (mensualidad
/// vencida y sin días de gracia): así no se puede seguir usando sin renovar.
class CacheRutina {
  CacheRutina._();

  static const _clave = 'vg_rutina';
  static const _almacen = FlutterSecureStorage();

  static Future<Map<String, dynamic>?> leer() async {
    try {
      final t = await _almacen.read(key: _clave);
      return t == null ? null : Map<String, dynamic>.from(jsonDecode(t) as Map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> guardar(Map<String, dynamic>? rutina) async {
    try {
      if (rutina == null) {
        await _almacen.delete(key: _clave);
      } else {
        await _almacen.write(key: _clave, value: jsonEncode(rutina));
      }
    } catch (_) {}
  }

  static Future<void> borrar() => guardar(null);
}

/// Estado de acceso a la app: «al_dia», «por_vencer», «gracia», «restringido» o «sin_plan».
bool accesoCompleto(Map<String, dynamic>? acceso) => acceso?['completo'] == true;

/// Pantalla de inicio del socio (con el estado de acceso). Se vuelve a leer cada
/// minuto y al regresar a la app: si recepción registra la renovación, la app se
/// desbloquea sola, sin volver a iniciar sesión.
class InicioSocio extends AsyncNotifier<Map<String, dynamic>> {
  Timer? _t;

  @override
  Future<Map<String, dynamic>> build() async {
    ref.watch(sesionProvider.select((s) => s.perfil?.personaId));
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 60), (_) => refrescar());
    ref.onDispose(() => _t?.cancel());
    return _leer();
  }

  Future<Map<String, dynamic>> _leer() async {
    final d = await api.getMapa('/api/socio/inicio');
    await aplicarAcceso(Map<String, dynamic>.from(d['acceso'] as Map));
    return d;
  }

  Future<void> refrescar() async {
    try {
      final d = await _leer();
      state = AsyncData(d);
    } catch (e, st) {
      // Sin conexión se conserva lo último que se vio
      if (!state.hasValue) state = AsyncError(e, st);
    }
  }

  /// Reprograma los recordatorios y, si la app quedó restringida, borra la rutina guardada.
  static Future<void> aplicarAcceso(Map<String, dynamic> acceso) async {
    unawaited(Recordatorios.programar(acceso));
    if (!accesoCompleto(acceso)) await CacheRutina.borrar();
  }
}

final inicioSocioProvider = AsyncNotifierProvider<InicioSocio, Map<String, dynamic>>(InicioSocio.new);

/// ¿La API respondió que la app está restringida? (403 «acceso_restringido»)
bool esRestringido(Object e) => e is ApiError && e.codigo == 'acceso_restringido';
