import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../pantallas/app_movil.dart';
import '../pantallas/avisos.dart';
import '../pantallas/contrasena.dart';
import '../pantallas/cuentas.dart';
import '../pantallas/entradas.dart';
import '../pantallas/evaluaciones.dart';
import '../pantallas/finanzas.dart';
import '../pantallas/jornadas.dart';
import '../pantallas/landing.dart';
import '../pantallas/login.dart';
import '../pantallas/mantenimiento.dart';
import '../pantallas/opinion.dart';
import '../pantallas/mensualidades.dart';
import '../pantallas/panel.dart';
import '../pantallas/personal.dart';
import '../pantallas/planes.dart';
import '../pantallas/reporte.dart';
import '../pantallas/usuarios/carnet.dart';
import '../pantallas/usuarios/ficha.dart';
import '../pantallas/usuarios/formulario.dart';
import '../pantallas/usuarios/lista.dart';
import '../pantallas/socio/rutas_socio.dart';
import '../widgets/marco.dart';
import 'sesion.dart';

/// Rutas que solo puede abrir el administrador (la API igual responde 403).
const rutasSoloAdmin = ['/finanzas', '/evaluaciones', '/opinion', '/planes', '/reporte', '/cuentas', '/app-movil', '/personal/nuevo'];

bool _soloAdmin(String ruta) =>
    rutasSoloAdmin.any((r) => ruta == r || ruta.startsWith('$r/')) || RegExp(r'^/personal/\d+/editar$').hasMatch(ruta);

/// Cada tipo de cuenta solo abre sus pantallas: el socio /socio/…, el instructor
/// /coach/… y el personal el resto (y lo de administración solo el administrador).
bool _permitida(EstadoSesion s, String ruta) {
  final socio = ruta == '/socio' || ruta.startsWith('/socio/');
  final coach = ruta == '/coach' || ruta.startsWith('/coach/');
  if (s.esSocio) return socio;
  if (s.esInstructor) return coach;
  if (socio || coach) return false;
  return !_soloAdmin(ruta) || s.esAdmin;
}

final _raiz = GlobalKey<NavigatorState>(debugLabel: 'raiz');
final _marco = GlobalKey<NavigatorState>(debugLabel: 'marco');

int _id(GoRouterState s) => int.tryParse(s.pathParameters['id'] ?? '') ?? 0;

Page<void> _pagina(GoRouterState s, Widget hijo) => NoTransitionPage(key: s.pageKey, child: hijo);

final routerProvider = Provider<GoRouter>((ref) {
  final cambio = ValueNotifier<int>(0);
  ref.listen(sesionProvider, (_, _) => cambio.value++);
  ref.onDispose(cambio.dispose);

  return GoRouter(
    navigatorKey: _raiz,
    initialLocation: kIsWeb ? null : '/panel',
    refreshListenable: cambio,
    redirect: (context, estado) {
      final s = ref.read(sesionProvider);
      final ruta = estado.uri.path;
      if (s.fase == FaseSesion.iniciando) return null;
      final publica = ruta == '/login' || (kIsWeb && ruta == '/');
      if (!kIsWeb && ruta == '/') return s.activa ? s.inicio : '/login';
      if (!s.activa) {
        if (publica) return null;
        return Uri(path: '/login', queryParameters: {'desde': estado.uri.toString()}).toString();
      }
      if (ruta == '/login') {
        final desde = estado.uri.queryParameters['desde'];
        return desde != null && desde.startsWith('/') && desde != '/login' && _permitida(s, Uri.parse(desde).path) ? desde : s.inicio;
      }
      if (kIsWeb && ruta == '/') return null;
      // El socio con contraseña temporal primero elige la suya
      if (s.esSocio && s.perfil!.debeCambiar && ruta != '/socio/contrasena') return '/socio/contrasena';
      return _permitida(s, ruta) ? null : s.inicio;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const PantallaLanding()),
      GoRoute(path: '/login', builder: (_, s) => PantallaLogin(desde: s.uri.queryParameters['desde'])),
      ...rutasSocio(_raiz),
      ...rutasCoach(_raiz),
      ShellRoute(
        navigatorKey: _marco,
        builder: (context, estado, hijo) => Marco(ruta: estado.uri.path, child: hijo),
        routes: [
          GoRoute(path: '/panel', pageBuilder: (_, s) => _pagina(s, const PantallaPanel())),
          GoRoute(
            path: '/usuarios',
            pageBuilder: (_, s) => _pagina(s, const PantallaUsuarios()),
            routes: [
              GoRoute(path: 'nuevo', builder: (_, _) => const PantallaFormUsuario()),
              GoRoute(path: ':id', builder: (_, s) => PantallaFichaUsuario(id: _id(s)), routes: [
                GoRoute(path: 'editar', builder: (_, s) => PantallaFormUsuario(id: _id(s))),
                GoRoute(path: 'carnet', builder: (_, s) => PantallaCarnet(id: _id(s))),
              ]),
            ],
          ),
          GoRoute(path: '/mensualidades', pageBuilder: (_, s) => _pagina(s, const PantallaMensualidades())),
          GoRoute(path: '/planes', pageBuilder: (_, s) => _pagina(s, const PantallaPlanes())),
          GoRoute(path: '/entradas', pageBuilder: (_, s) => _pagina(s, const PantallaEntradas())),
          GoRoute(
            path: '/personal',
            pageBuilder: (_, s) => _pagina(s, const PantallaPersonal()),
            routes: [
              GoRoute(path: 'nuevo', builder: (_, _) => const PantallaFormPersonal()),
              GoRoute(path: ':id', builder: (_, s) => PantallaFichaPersonal(id: _id(s)), routes: [
                GoRoute(path: 'editar', builder: (_, s) => PantallaFormPersonal(id: _id(s))),
              ]),
            ],
          ),
          GoRoute(path: '/jornadas', pageBuilder: (_, s) => _pagina(s, const PantallaJornadas())),
          GoRoute(
            path: '/mantenimiento',
            pageBuilder: (_, s) => _pagina(s, const PantallaMantenimiento()),
            routes: [
              GoRoute(path: 'nuevo', builder: (_, s) => PantallaFormReporte(sugerenciaId: int.tryParse(s.uri.queryParameters['sugerencia'] ?? ''))),
              GoRoute(path: ':id', builder: (_, s) => PantallaFichaReporte(id: _id(s))),
            ],
          ),
          GoRoute(path: '/avisos', pageBuilder: (_, s) => _pagina(s, const PantallaAvisos())),
          GoRoute(path: '/finanzas', pageBuilder: (_, s) => _pagina(s, const PantallaFinanzas())),
          GoRoute(
            path: '/evaluaciones',
            pageBuilder: (_, s) => _pagina(s, const PantallaEvaluaciones()),
            routes: [
              GoRoute(path: 'nueva', builder: (_, s) => PantallaFormEvaluacion(personalId: int.tryParse(s.uri.queryParameters['personal'] ?? ''))),
            ],
          ),
          GoRoute(
            path: '/opinion',
            pageBuilder: (_, s) => _pagina(s, const PantallaBuzon()),
            routes: [
              GoRoute(path: 'coaches', pageBuilder: (_, s) => _pagina(s, const PantallaCalificacionesCoach())),
              GoRoute(path: ':id', builder: (_, s) => PantallaSugerencia(id: _id(s))),
            ],
          ),
          GoRoute(path: '/reporte', pageBuilder: (_, s) => _pagina(s, const PantallaReporte())),
          GoRoute(path: '/cuentas', pageBuilder: (_, s) => _pagina(s, const PantallaCuentas())),
          GoRoute(path: '/app-movil', pageBuilder: (_, s) => _pagina(s, const PantallaAppMovil())),
          GoRoute(path: '/contrasena', pageBuilder: (_, s) => _pagina(s, const PantallaContrasena())),
        ],
      ),
    ],
    errorBuilder: (context, s) => Scaffold(
      body: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Esta página no existe.'),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => context.go(ref.read(sesionProvider).inicio), child: const Text('Ir al inicio')),
        ]),
      ),
    ),
  );
});
