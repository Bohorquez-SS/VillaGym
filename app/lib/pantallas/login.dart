import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/marco.dart';

class PantallaLogin extends ConsumerStatefulWidget {
  const PantallaLogin({super.key, this.desde});

  final String? desde;

  @override
  ConsumerState<PantallaLogin> createState() => _PantallaLoginState();
}

class _PantallaLoginState extends ConsumerState<PantallaLogin> {
  final _form = GlobalKey<FormState>();
  final _usuario = TextEditingController();
  final _clave = TextEditingController();
  bool _ver = false, _enviando = false;
  String? _error;
  bool _bloqueada = false;

  /// La web es solo para el personal (administración y recepción). En el
  /// celular se elige entre socio y coach.
  String _tipo = kIsWeb ? TipoCuenta.personal : TipoCuenta.socio;
  bool get _esSocio => _tipo == TipoCuenta.socio;
  bool get _esCoach => _tipo == TipoCuenta.instructor;

  @override
  void initState() {
    super.initState();
    _error = ref.read(sesionProvider).motivo;
  }

  String get _dispositivo => kIsWeb
      ? 'Navegador web'
      : switch (defaultTargetPlatform) {
          TargetPlatform.android => 'App Android',
          TargetPlatform.iOS => 'App iOS',
          _ => 'App',
        };

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _enviando = true;
      _error = null;
      _bloqueada = false;
    });
    try {
      final sesion = ref.read(sesionProvider.notifier);
      if (kIsWeb) {
        await sesion.entrar(_usuario.text, _clave.text, _dispositivo);
      } else {
        await sesion.entrarApp(_tipo, _usuario.text, _clave.text, _dispositivo);
      }
      // El router redirige solo al panel (o a la página que se quería abrir).
    } catch (e) {
      final err = ApiError.desde(e);
      setState(() {
        _error = err.mensaje;
        _bloqueada = err.estado == 423;
        _clave.clear();
      });
    }
    if (mounted) setState(() => _enviando = false);
  }

  @override
  Widget build(BuildContext context) {
    final ancho = MediaQuery.sizeOf(context).width >= 900;
    final caja = _caja(context);
    return Scaffold(
      backgroundColor: VG.indigo,
      body: ancho
          ? Row(children: [
              Expanded(flex: 11, child: _foto()),
              Expanded(flex: 10, child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(32), child: caja))),
            ])
          : SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: caja))),
    );
  }

  Widget _foto() {
    return Stack(fit: StackFit.expand, children: [
      Image.asset('assets/media/hero.jpg', fit: BoxFit.cover, semanticLabel: 'Personas entrenando en VillaGym'),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xE6160B33), Color(0x33160B33)],
            stops: [0, .6],
          ),
        ),
      ),
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Colors.transparent, VG.indigo], stops: [.6, 1]),
        ),
      ),
      Positioned(
        left: 48,
        bottom: 48,
        right: 48,
        child: Text('ENTRENA\nCON TODO\nEL BARRIO.', style: VG.titulo(size: 64, color: Colors.white).copyWith(height: .92, letterSpacing: -2)),
      ),
    ]);
  }

  Widget _selector() {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: TipoCuenta.socio, label: Text('Soy socio'), icon: Icon(Icons.badge_outlined)),
        ButtonSegment(value: TipoCuenta.instructor, label: Text('Soy coach'), icon: Icon(Icons.sports_gymnastics)),
      ],
      selected: {_tipo},
      showSelectedIcon: false,
      onSelectionChanged: _enviando
          ? null
          : (v) => setState(() {
                _tipo = v.first;
                _error = null;
              }),
      style: SegmentedButton.styleFrom(
        backgroundColor: VG.indigo2,
        foregroundColor: Colors.white70,
        selectedBackgroundColor: VG.fucsia,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: VG.indigo3),
        minimumSize: const Size.fromHeight(46),
        textStyle: VG.cuerpo(peso: FontWeight.w700),
      ),
    );
  }

  Widget _caja(BuildContext context) {
    final campo = InputDecoration(
      filled: true,
      fillColor: VG.indigo2,
      labelStyle: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w600),
      floatingLabelStyle: const TextStyle(color: VG.amarillo, fontWeight: FontWeight.w700),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: VG.indigo3)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: VG.fucsia, width: 2)),
      errorStyle: const TextStyle(color: Color(0xFFFF9BB0), fontWeight: FontWeight.w600),
      prefixIconColor: Colors.white60,
      suffixIconColor: Colors.white70,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 390),
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Align(alignment: Alignment.centerLeft, child: Marca(tamano: 30)),
            const SizedBox(height: 36),
            Semantics(header: true, child: Text('Hola de nuevo', style: VG.titulo(size: 34, color: Colors.white))),
            const SizedBox(height: 6),
            Text(
                _esSocio
                    ? 'Entra con tu código de socio (U-0001) o tu correo.'
                    : _esCoach
                        ? 'Coach: entra con tu usuario.'
                        : 'Administración y recepción: entra con tu usuario o tu correo.',
                style: VG.cuerpo(color: Colors.white.withValues(alpha: .7), size: 15)),
            const SizedBox(height: 22),
            if (!kIsWeb) ...[
              _selector(),
              const SizedBox(height: 22),
            ],
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_bloqueada ? VG.amarillo : VG.rojo).withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _bloqueada ? VG.amarillo : VG.rojo),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(_bloqueada ? Icons.lock_clock : Icons.error_outline, color: _bloqueada ? VG.amarillo : const Color(0xFFFF9BB0)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(_error!, style: VG.cuerpo(color: Colors.white, peso: FontWeight.w600))),
                ]),
              ),
              const SizedBox(height: 18),
            ],
            TextFormField(
              controller: _usuario,
              style: const TextStyle(color: Colors.white),
              autofillHints: const [AutofillHints.username, AutofillHints.email],
              textInputAction: TextInputAction.next,
              textCapitalization: _esSocio ? TextCapitalization.characters : TextCapitalization.none,
              decoration: campo.copyWith(
                labelText: _esSocio ? 'Código o correo' : (_esCoach ? 'Usuario' : 'Usuario o correo'),
                hintText: _esSocio ? 'U-0001' : null,
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: Icon(_esSocio ? Icons.qr_code : Icons.person_outline),
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? (_esSocio ? 'Escribe tu código de socio.' : (_esCoach ? 'Escribe tu usuario.' : 'Escribe tu usuario o correo.')) : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _clave,
              obscureText: !_ver,
              style: const TextStyle(color: Colors.white),
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _entrar(),
              decoration: campo.copyWith(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _ver ? 'Ocultar contraseña' : 'Mostrar contraseña',
                  onPressed: () => setState(() => _ver = !_ver),
                  icon: Icon(_ver ? Icons.visibility_off : Icons.visibility),
                ),
              ),
              validator: (v) => (v ?? '').isEmpty ? 'Escribe tu contraseña.' : null,
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: _enviando ? null : _entrar,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), textStyle: VG.cuerpo(size: 16.5, peso: FontWeight.w700)),
              child: _enviando
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Text('Entrar'),
            ),
            const SizedBox(height: 18),
            Text(
                _esSocio
                    ? '¿Aún no tienes contraseña? Pídela en recepción. Tras 5 intentos fallidos la cuenta se bloquea 15 minutos.'
                    : 'Tras 5 intentos fallidos la cuenta se bloquea 15 minutos.',
                textAlign: TextAlign.center, style: VG.cuerpo(color: Colors.white.withValues(alpha: .5), size: 12.5)),
            if (kIsWeb) ...[
              const SizedBox(height: 14),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.phone_android, size: 18, color: Colors.white60),
                const SizedBox(width: 8),
                Flexible(
                    child: Text('¿Eres socio o coach? Usa la app VillaGym en tu celular.',
                        textAlign: TextAlign.center, style: VG.cuerpo(color: Colors.white.withValues(alpha: .7), size: 13))),
              ]),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: () => context.go('/'),
                style: TextButton.styleFrom(foregroundColor: VG.amarillo),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Volver a la página del gimnasio'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
