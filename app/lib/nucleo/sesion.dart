import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../pantallas/socio/estado_socio.dart' show CacheRutina;
import '../widgets/comunes.dart' show olvidarFotos;
import 'api.dart';
import 'recordatorios.dart';

/// Roles del sistema (los mismos valores que guarda la base).
class Rol {
  static const administrador = 'administrador';
  static const recepcion = 'recepcion';
}

class Cuenta {
  Cuenta({required this.id, required this.usuario, required this.nombreCompleto, required this.email, required this.rol, required this.rolNombre});

  final int id;
  final String usuario, nombreCompleto, email, rol, rolNombre;

  bool get esAdmin => rol == Rol.administrador;

  factory Cuenta.deJson(Map<String, dynamic> j) => Cuenta(
        id: j['id'] as int,
        usuario: j['usuario']?.toString() ?? '',
        nombreCompleto: j['nombreCompleto']?.toString() ?? '',
        email: j['email']?.toString() ?? '',
        rol: j['rol']?.toString() ?? Rol.recepcion,
        rolNombre: j['rolNombre']?.toString() ?? '',
      );
}

/// Quién usa la app móvil: un socio o un instructor (coach).
class TipoCuenta {
  static const personal = 'personal';
  static const socio = 'socio';
  static const instructor = 'instructor';
}

/// Perfil de la app del socio o del instructor.
class PerfilApp {
  PerfilApp({required this.tipo, required this.personaId, required this.nombre, required this.usuario, this.fotoId, this.debeCambiar = false});

  final String tipo, nombre, usuario;
  final int personaId;
  final int? fotoId;
  final bool debeCambiar;

  bool get esSocio => tipo == TipoCuenta.socio;

  factory PerfilApp.deJson(Map<String, dynamic> j) => PerfilApp(
        tipo: j['tipo']?.toString() ?? TipoCuenta.socio,
        personaId: j['personaId'] as int,
        nombre: j['nombre']?.toString() ?? '',
        usuario: j['usuario']?.toString() ?? '',
        fotoId: j['fotoId'] as int?,
        debeCambiar: j['debeCambiar'] == true,
      );
}

enum FaseSesion { iniciando, anonima, activa }

class EstadoSesion {
  const EstadoSesion(this.fase, {this.cuenta, this.perfil, this.motivo});

  final FaseSesion fase;

  /// Cuenta del personal (administración o recepción).
  final Cuenta? cuenta;

  /// Perfil del socio o instructor (app móvil).
  final PerfilApp? perfil;

  /// Por qué se cerró la sesión (se muestra en el login).
  final String? motivo;

  bool get activa => fase == FaseSesion.activa && (cuenta != null || perfil != null);
  bool get esAdmin => cuenta?.esAdmin ?? false;
  bool get esPersonal => activa && cuenta != null;
  bool get esSocio => activa && perfil?.tipo == TipoCuenta.socio;
  bool get esInstructor => activa && perfil?.tipo == TipoCuenta.instructor;
  String get tipo => perfil?.tipo ?? TipoCuenta.personal;

  /// Pantalla de inicio según quién entró.
  String get inicio => esSocio ? '/socio' : (esInstructor ? '/coach' : '/panel');

  /// La web es para administración y recepción; la app móvil, para socios y coaches.
  bool get valeEnEsteEquipo => kIsWeb ? cuenta != null : perfil != null;
}

/// Mensajes para quien entra desde el equipo que no le corresponde.
const mensajeSoloApp = 'Los socios y coaches entran desde la app VillaGym del celular.';
const mensajeSoloWeb = 'Las cuentas de administración y recepción entran desde la página web del gimnasio.';

/// Cuenta o perfil a partir de la respuesta de login/renovar de cualquiera de las dos APIs.
EstadoSesion _estadoDe(Map<String, dynamic> s) => s['perfil'] is Map
    ? EstadoSesion(FaseSesion.activa, perfil: PerfilApp.deJson(Map<String, dynamic>.from(s['perfil'] as Map)))
    : EstadoSesion(FaseSesion.activa, cuenta: Cuenta.deJson(Map<String, dynamic>.from(s['cuenta'] as Map)));

class SesionNotifier extends Notifier<EstadoSesion> {
  Timer? _vigilante;

  @override
  EstadoSesion build() {
    api.alTerminarSesion = (motivo) {
      _vigilante?.cancel();
      _limpiarEquipo();
      state = EstadoSesion(FaseSesion.anonima, motivo: motivo);
    };
    api.alRenovar = (s) {
      if (state.activa) state = _estadoDe(s);
    };
    ref.onDispose(() => _vigilante?.cancel());
    Future.microtask(_restaurar);
    return const EstadoSesion(FaseSesion.iniciando);
  }

  /// Al abrir la app intenta recuperar la sesión (cookie en la web, almacén seguro en el celular).
  Future<void> _restaurar() async {
    try {
      final s = await api.renovar(silencioso: true);
      if (s == null) {
        state = const EstadoSesion(FaseSesion.anonima);
        return;
      }
      final nuevo = _estadoDe(s);
      // Sesión guardada de antes de separar web y app: se cierra.
      if (!nuevo.valeEnEsteEquipo) {
        await api.salir();
        state = EstadoSesion(FaseSesion.anonima, motivo: kIsWeb ? mensajeSoloApp : mensajeSoloWeb);
        return;
      }
      _activar(nuevo);
    } catch (_) {
      state = const EstadoSesion(FaseSesion.anonima, motivo: 'No se pudo conectar con el servidor.');
    }
  }

  void _activar(EstadoSesion nuevo) {
    state = nuevo;
    // Cada minuto revisa la cuenta: si el administrador cambió el rol,
    // el menú se ajusta sin volver a iniciar sesión.
    _vigilante?.cancel();
    _vigilante = Timer.periodic(const Duration(seconds: 60), (_) => actualizarCuenta());
  }

  Future<void> entrar(String usuario, String contrasena, String dispositivo) async {
    final r = Map<String, dynamic>.from(await api.post('/api/auth/login', {
      'usuario': usuario.trim(),
      'contrasena': contrasena,
      'dispositivo': dispositivo,
    }) as Map);
    await api.aplicar(r);
    _activar(_estadoDe(r));
  }

  /// Login de la app móvil: socio (código U-0001 o correo) o coach (usuario).
  /// Si el usuario es de administración o recepción, la API lo indica y se le
  /// dice que entre por la web.
  Future<void> entrarApp(String tipo, String usuario, String contrasena, String dispositivo) async {
    try {
      await _entrarApp(tipo, usuario, contrasena, dispositivo);
    } on ApiError catch (e) {
      if (e.codigo == 'no_es_instructor') throw ApiError(mensajeSoloWeb, estado: e.estado, codigo: e.codigo);
      rethrow;
    }
  }

  Future<void> _entrarApp(String tipo, String usuario, String contrasena, String dispositivo) async {
    final r = Map<String, dynamic>.from(await api.post('/api/app/login', {
      'tipo': tipo,
      'usuario': usuario.trim(),
      'contrasena': contrasena,
      'dispositivo': dispositivo,
    }) as Map);
    await api.aplicar(r);
    _activar(_estadoDe(r));
  }

  Future<void> actualizarCuenta() async {
    if (!state.activa) return;
    try {
      if (state.perfil != null) {
        final p = PerfilApp.deJson(await api.getMapa('/api/app/yo'));
        if (state.activa) state = EstadoSesion(FaseSesion.activa, perfil: p);
        return;
      }
      final c = Cuenta.deJson(await api.getMapa('/api/auth/yo'));
      if (state.activa) state = EstadoSesion(FaseSesion.activa, cuenta: c);
    } catch (_) {
      // Si fue 401, el cliente ya cerró la sesión.
    }
  }

  Future<void> salir() async {
    _vigilante?.cancel();
    await api.salir();
    await _limpiarEquipo();
    state = const EstadoSesion(FaseSesion.anonima);
  }

  /// Nada de la cuenta anterior queda en el teléfono: rutina guardada, recordatorios y fotos.
  Future<void> _limpiarEquipo() async {
    olvidarFotos();
    await CacheRutina.borrar();
    await Recordatorios.cancelar();
  }

  Future<String> cambiarContrasena(String actual, String nueva) async {
    final refresh = await api.almacen.leer();
    final ruta = state.perfil != null ? '/api/app/contrasena' : '/api/auth/contrasena';
    final r = await api.post(ruta, {'actual': actual, 'nueva': nueva, 'refreshToken': refresh});
    // El socio que tenía contraseña temporal ya puede usar la app
    if (state.perfil != null) await actualizarCuenta();
    return (r as Map)['mensaje']?.toString() ?? 'Contraseña actualizada.';
  }
}

final sesionProvider = NotifierProvider<SesionNotifier, EstadoSesion>(SesionNotifier.new);

/// Contador de avisos sin leer (para el menú). Se actualiza cada 30 s.
class ContadorAvisos extends Notifier<Map<String, dynamic>> {
  Timer? _t;

  @override
  Map<String, dynamic> build() {
    // Solo el personal ve los avisos del sistema
    final activa = ref.watch(sesionProvider.select((s) => s.esPersonal));
    _t?.cancel();
    if (activa) {
      Future.microtask(actualizar);
      _t = Timer.periodic(const Duration(seconds: 30), (_) => actualizar());
    }
    ref.onDispose(() => _t?.cancel());
    return const {'noLeidas': 0, 'vencidos': 0, 'limiteHoy': 0};
  }

  Future<void> actualizar() async {
    try {
      state = await api.getMapa('/api/avisos/contador');
    } catch (_) {}
  }
}

final avisosProvider = NotifierProvider<ContadorAvisos, Map<String, dynamic>>(ContadorAvisos.new);

/// Catálogos (planes activos, categorías, aspectos, personal activo…).
final catalogosProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(sesionProvider.select((s) => s.cuenta?.id));
  return api.getMapa('/api/catalogos');
});
