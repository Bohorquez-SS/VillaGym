import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import 'cuentas.dart' show validarContrasena;

/// Cada persona cambia su propia contraseña (cierra sus otras sesiones).
class PantallaContrasena extends ConsumerStatefulWidget {
  const PantallaContrasena({super.key, this.temporal = false});

  /// El socio entra con la contraseña temporal que le dio recepción y debe elegir la suya.
  final bool temporal;

  @override
  ConsumerState<PantallaContrasena> createState() => _PantallaContrasenaState();
}

class _PantallaContrasenaState extends ConsumerState<PantallaContrasena> {
  final _form = GlobalKey<FormState>();
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  final _repetir = TextEditingController();
  bool _guardando = false, _ver = false;

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      final m = await ref.read(sesionProvider.notifier).cambiarContrasena(_actual.text, _nueva.text);
      avisar(m);
      if (widget.temporal && mounted) {
        context.go(ref.read(sesionProvider).inicio);
        return;
      }
      _actual.clear();
      _nueva.clear();
      _repetir.clear();
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
    }
    if (mounted) setState(() => _guardando = false);
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sesionProvider);
    final cuenta = sesion.cuenta, perfil = sesion.perfil;
    InputDecoration deco(String t) => InputDecoration(
          labelText: t,
          suffixIcon: IconButton(
            tooltip: _ver ? 'Ocultar' : 'Mostrar',
            onPressed: () => setState(() => _ver = !_ver),
            icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
          ),
        );
    return Contenido(maxAncho: 560, children: [
      Cabecera(widget.temporal ? 'Elige tu contraseña' : 'Mi contraseña',
          subtitulo: perfil != null ? '${perfil.nombre} · ${perfil.usuario}' : '${cuenta?.nombreCompleto ?? ''} · ${cuenta?.rolNombre ?? ''}'),
      if (widget.temporal)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text('Entraste con la contraseña temporal que te dio recepción. Escríbela como «actual» y elige una nueva que solo tú conozcas.',
              style: VG.cuerpo(color: VG.gris)),
        ),
      Form(
        key: _form,
        child: Tarjeta(
          relleno: const EdgeInsets.all(18),
          child: AutofillGroup(
            child: Column(children: [
              TextFormField(
                controller: _actual,
                obscureText: !_ver,
                autofillHints: const [AutofillHints.password],
                decoration: deco(widget.temporal ? 'Contraseña temporal' : 'Contraseña actual'),
                validator: (v) => (v ?? '').isEmpty ? 'Escribe tu contraseña actual.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nueva,
                obscureText: !_ver,
                autofillHints: const [AutofillHints.newPassword],
                decoration: deco('Contraseña nueva').copyWith(helperText: 'Mínimo 8 caracteres, con letras y números.'),
                validator: (v) => validarContrasena(v ?? '') ?? (v == _actual.text ? 'Debe ser distinta de la actual.' : null),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _repetir,
                obscureText: !_ver,
                decoration: deco('Repite la contraseña nueva'),
                validator: (v) => v != _nueva.text ? 'Las contraseñas no coinciden.' : null,
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(onPressed: _guardando ? null : _guardar, icon: const Icon(Icons.key), label: const Text('Cambiar contraseña')),
              ),
              const SizedBox(height: 10),
              Text('Al cambiarla se cierran tus sesiones en otros equipos.', style: VG.cuerpo(size: 12.5, color: VG.gris)),
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// La misma pantalla dentro de la app del socio o del instructor (fuera del marco del personal).
class PantallaContrasenaApp extends ConsumerWidget {
  const PantallaContrasenaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perfil = ref.watch(sesionProvider).perfil;
    final temporal = perfil?.debeCambiar ?? false;
    return Scaffold(
      backgroundColor: VG.fondo,
      appBar: AppBar(
        backgroundColor: VG.indigo,
        foregroundColor: Colors.white,
        automaticallyImplyLeading: !temporal,
        title: const Text('Contraseña'),
        actions: [
          if (temporal)
            TextButton(
              onPressed: () => ref.read(sesionProvider.notifier).salir(),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Salir'),
            ),
        ],
      ),
      body: PantallaContrasena(temporal: temporal),
    );
  }
}
