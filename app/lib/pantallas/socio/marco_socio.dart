import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/config.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/recordatorios.dart';
import '../../nucleo/sesion.dart';
import '../../nucleo/tema.dart';
import '../../widgets/app_socio.dart';
import '../../widgets/comunes.dart';
import '../../widgets/marco.dart';
import 'estado_socio.dart';

/// Secciones de la app del socio (barra inferior).
const _secciones = [
  ('/socio', 'Inicio', Icons.home_outlined, Icons.home),
  ('/socio/carnet', 'Carnet', Icons.badge_outlined, Icons.badge),
  ('/socio/progreso', 'Progreso', Icons.monitor_weight_outlined, Icons.monitor_weight),
  ('/socio/rutina', 'Rutina', Icons.fitness_center_outlined, Icons.fitness_center),
  ('/socio/plan', 'Mi plan', Icons.receipt_long_outlined, Icons.receipt_long),
];

/// Marco de la app del socio: barra superior, aviso de vencimiento/gracia y barra inferior.
class MarcoSocio extends ConsumerStatefulWidget {
  const MarcoSocio({super.key, required this.ruta, required this.child});

  final String ruta;
  final Widget child;

  @override
  ConsumerState<MarcoSocio> createState() => _MarcoSocioState();
}

class _MarcoSocioState extends ConsumerState<MarcoSocio> {
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    // Al volver a la app se revisa el acceso (por si renovó en recepción)
    _ciclo = AppLifecycleListener(onResume: () => ref.read(inicioSocioProvider.notifier).refrescar());
    Recordatorios.pedirPermiso();
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  int get _indice {
    final i = _secciones.lastIndexWhere((s) => widget.ruta == s.$1 || widget.ruta.startsWith('${s.$1}/'));
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final perfil = ref.watch(sesionProvider).perfil;
    final inicio = ref.watch(inicioSocioProvider).value;
    final acceso = inicio == null ? null : Map<String, dynamic>.from(inicio['acceso'] as Map);
    final completo = acceso == null || accesoCompleto(acceso);
    final i = _indice;

    return Scaffold(
      backgroundColor: VG.fondo,
      appBar: AppBar(
        backgroundColor: VG.indigo,
        foregroundColor: Colors.white,
        titleSpacing: 16,
        title: i == 0 ? const Marca(tamano: 22) : Text(_secciones[i].$2, style: VG.titulo(size: 22, color: Colors.white)),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Mi cuenta',
            offset: const Offset(0, 48),
            onSelected: (v) async {
              if (v == 'clave') context.push('/socio/contrasena');
              if (v == 'opinion') context.push('/socio/opinion?ver=buzon');
              if (v == 'salir' && await confirmar(context, 'Cerrar sesión', '¿Quieres salir de la app?', si: 'Salir')) {
                await ref.read(sesionProvider.notifier).salir();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text('${perfil?.nombre ?? ''}\n${perfil?.usuario ?? ''}', style: VG.cuerpo(color: VG.gris, size: 13))),
              const PopupMenuItem(value: 'opinion', child: ListTile(leading: Icon(Icons.mark_email_unread_outlined), title: Text('Buzón y calificaciones'))),
              const PopupMenuItem(value: 'clave', child: ListTile(leading: Icon(Icons.key), title: Text('Cambiar contraseña'))),
              const PopupMenuItem(value: 'salir', child: ListTile(leading: Icon(Icons.logout), title: Text('Cerrar sesión'))),
            ],
            child: Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Foto(ruta: '/api/socio/foto', nombre: perfil?.nombre ?? '', tamano: 36),
            ),
          ),
        ],
      ),
      body: Column(children: [
        if (acceso != null) BannerAcceso(acceso: acceso, whatsapp: inicio?['whatsAppRenovar'] as String?),
        Expanded(child: widget.child),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (n) => context.go(_secciones[n].$1),
        indicatorColor: const Color(0xFFFCE4F0),
        destinations: [
          for (final (ruta, texto, icono, activo) in _secciones)
            NavigationDestination(
              icon: Icon(!completo && ruta == '/socio/rutina' ? Icons.lock_outline : icono),
              selectedIcon: Icon(activo, color: VG.fucsia),
              label: texto,
            ),
        ],
      ),
    );
  }
}

/// Franja fija arriba cuando el plan está por vencer, en gracia o restringido.
class BannerAcceso extends StatelessWidget {
  const BannerAcceso({super.key, required this.acceso, this.whatsapp});

  final Map<String, dynamic> acceso;
  final String? whatsapp;

  @override
  Widget build(BuildContext context) {
    final estado = acceso['estado']?.toString();
    if (estado == 'al_dia') return const SizedBox.shrink();
    final color = colorAcceso(estado);
    final icono = switch (estado) {
      'por_vencer' => Icons.event_busy_outlined,
      'gracia' => Icons.hourglass_bottom,
      _ => Icons.lock_outline,
    };
    return Semantics(
      liveRegion: true,
      child: Material(
        color: color.withValues(alpha: .12),
        child: InkWell(
          onTap: () => context.go('/socio/plan'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(children: [
              Icon(icono, color: color),
              const SizedBox(width: 10),
              Expanded(child: Text(acceso['mensaje']?.toString() ?? '', style: VG.cuerpo(size: 13.5, peso: FontWeight.w600, color: VG.texto))),
              Icon(Icons.chevron_right, color: color),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Pantalla de bloqueo en las secciones que exigen la app completa.
class VistaBloqueo extends ConsumerWidget {
  const VistaBloqueo({super.key, this.titulo = 'Tus rutinas están en pausa'});

  final String titulo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inicio = ref.watch(inicioSocioProvider).value;
    final acceso = inicio == null ? null : Map<String, dynamic>.from(inicio['acceso'] as Map);
    final sinPlan = acceso?['estado'] == 'sin_plan';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              width: 88,
              height: 88,
              alignment: Alignment.center,
              margin: const EdgeInsets.symmetric(horizontal: 110),
              decoration: const BoxDecoration(color: Color(0xFFFCE4F0), shape: BoxShape.circle),
              child: const Icon(Icons.lock_outline, size: 42, color: VG.fucsia),
            ),
            const SizedBox(height: 20),
            Text(sinPlan ? 'Aún no tienes un plan' : titulo, textAlign: TextAlign.center, style: VG.titulo(size: 26)),
            const SizedBox(height: 10),
            Text(
              sinPlan
                  ? 'Inscríbete en recepción para recibir tu rutina y el seguimiento de tu instructor.'
                  : 'Tu mensualidad venció${acceso?['vence'] == null ? '' : ' el ${fecha(acceso!['vence'])}'} y terminaron tus días de gracia. '
                      'Renueva para volver a ver tus rutinas, metas y seguimiento. Tu historial de medidas sigue en «Progreso».',
              textAlign: TextAlign.center,
              style: VG.cuerpo(color: VG.gris, size: 15),
            ),
            const SizedBox(height: 24),
            if (inicio?['whatsAppRenovar'] != null)
              BotonWhatsApp(inicio!['whatsAppRenovar'] as String, texto: sinPlan ? 'Inscribirme por WhatsApp' : 'Renovar por WhatsApp'),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => context.go('/socio/plan'),
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('Ver planes y precios'),
            ),
            const SizedBox(height: 18),
            Text('O pasa por recepción: ${Gimnasio.direccion}. Al renovar, la app se desbloquea sola.',
                textAlign: TextAlign.center, style: VG.cuerpo(size: 12.5, color: VG.gris)),
          ]),
        ),
      ),
    );
  }
}
