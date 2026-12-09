import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../coach/editor_rutina.dart';
import '../coach/socio_coach.dart';
import '../coach/socios_coach.dart';
import '../contrasena.dart';
import 'carnet_socio.dart';
import 'inicio_socio.dart';
import 'marco_socio.dart';
import 'opinion_socio.dart';
import 'plan_socio.dart';
import 'progreso_socio.dart';
import 'rutina_socio.dart';

Page<void> _sinTransicion(GoRouterState s, Widget hijo) => NoTransitionPage(key: s.pageKey, child: hijo);

/// Rutas de la app del socio (/socio/…). La contraseña y «Tu opinión» van fuera del marco.
List<RouteBase> rutasSocio(GlobalKey<NavigatorState> raiz) => [
      GoRoute(path: '/socio/contrasena', parentNavigatorKey: raiz, builder: (_, _) => const PantallaContrasenaApp()),
      GoRoute(
        path: '/socio/opinion',
        parentNavigatorKey: raiz,
        builder: (_, s) => PantallaOpinionSocio(pestana: s.uri.queryParameters['ver'] == 'buzon' ? 1 : 0),
      ),
      ShellRoute(
        builder: (context, estado, hijo) => MarcoSocio(ruta: estado.uri.path, child: hijo),
        routes: [
          GoRoute(path: '/socio', pageBuilder: (_, s) => _sinTransicion(s, const PantallaInicioSocio())),
          GoRoute(path: '/socio/carnet', pageBuilder: (_, s) => _sinTransicion(s, const PantallaCarnetSocio())),
          GoRoute(path: '/socio/progreso', pageBuilder: (_, s) => _sinTransicion(s, const PantallaProgresoSocio())),
          GoRoute(path: '/socio/rutina', pageBuilder: (_, s) => _sinTransicion(s, const PantallaRutinaSocio())),
          GoRoute(path: '/socio/plan', pageBuilder: (_, s) => _sinTransicion(s, const PantallaPlanSocio())),
        ],
      ),
    ];

/// Rutas de la app del instructor (/coach/…).
List<RouteBase> rutasCoach(GlobalKey<NavigatorState> raiz) => [
      GoRoute(path: '/coach', builder: (_, _) => const PantallaSociosCoach(), routes: [
        GoRoute(path: 'contrasena', builder: (_, _) => const PantallaContrasenaApp()),
        GoRoute(
          path: 'socio/:id',
          builder: (_, s) => PantallaSocioCoach(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0),
          routes: [
            GoRoute(
              path: 'rutina',
              builder: (_, s) => PantallaEditorRutina(
                usuarioId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0,
                base: int.tryParse(s.uri.queryParameters['base'] ?? ''),
              ),
            ),
          ],
        ),
      ]),
    ];
