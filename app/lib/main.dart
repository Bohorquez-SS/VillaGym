// ignore: deprecated_member_use
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalCupertinoLocalizations, GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'nucleo/rutas.dart';
import 'nucleo/sesion.dart';
import 'nucleo/tema.dart';
import 'widgets/comunes.dart';
import 'widgets/marco.dart';

void main() {
  // URLs normales en la web (/login, /socio) en vez de /#/login. El servidor debe
  // devolver index.html para cualquier ruta de la app (ver servir_web.py).
  usePathUrlStrategy();
  GoRouter.optionURLReflectsImperativeAPIs = true;
  // Sin reintentos automáticos: los errores de la API se muestran tal cual.
  runApp(ProviderScope(retry: (_, _) => null, child: const VillaGymApp()));
}

class VillaGymApp extends ConsumerWidget {
  const VillaGymApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final iniciando = ref.watch(sesionProvider.select((s) => s.fase == FaseSesion.iniciando));
    return MaterialApp.router(
      title: 'VillaGym',
      debugShowCheckedModeBanner: false,
      theme: temaVillaGym(),
      routerConfig: router,
      scaffoldMessengerKey: mensajero,
      locale: const Locale('es'),
      supportedLocales: const [Locale('es'), Locale('es', 'BO')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        // ignore: deprecated_member_use
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, hijo) {
        // Puente para los paquetes que todavía usan package:flutter/material.dart
        // (impresión de PDF, gráficos): les pasa el mismo tema y los textos en español.
        // El router queda siempre montado (así no pierde la ruta de la URL al arrancar);
        // mientras se recupera la sesión, la pantalla de carga lo tapa.
        // ignore: deprecated_member_use
        final app = MaterialUiCompatibilityBridge(child: hijo ?? const SizedBox.shrink());
        if (!iniciando) return app;
        return Stack(children: [
          app,
          const Positioned.fill(
            child: Scaffold(
              backgroundColor: VG.indigo,
              body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Marca(tamano: 34),
                  SizedBox(height: 24),
                  SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: VG.fucsia, strokeWidth: 3)),
                ]),
              ),
            ),
          ),
        ]);
      },
    );
  }
}
