import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/sesion.dart';
import '../../nucleo/tema.dart';
import '../../widgets/archivos.dart';
import '../../widgets/comunes.dart';
import '../../widgets/planes.dart';

/// Alta (con su primer pago) o edición de un socio. El código es automático.
class PantallaFormUsuario extends ConsumerStatefulWidget {
  const PantallaFormUsuario({super.key, this.id});

  final int? id;

  @override
  ConsumerState<PantallaFormUsuario> createState() => _PantallaFormUsuarioState();
}

class _PantallaFormUsuarioState extends ConsumerState<PantallaFormUsuario> {
  final _form = GlobalKey<FormState>();
  final _nombres = TextEditingController();
  final _apellidos = TextEditingController();
  final _telefono = TextEditingController();
  final _email = TextEditingController();
  DateTime? _nacimiento;
  String? _codigo;
  int? _plan;
  String _metodo = 'efectivo';
  ArchivoLocal? _foto;
  int? _fotoId;
  bool _cargando = true, _guardando = false;
  Object? _error;

  bool get _nuevo => widget.id == null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      if (_nuevo) {
        final r = await api.getMapa('/api/usuarios/siguiente-codigo');
        _codigo = r['codigo']?.toString();
        final cat = await ref.read(catalogosProvider.future);
        final planes = planesDe(cat);
        if (planes.isNotEmpty) _plan = planes.first['id'] as int;
        _metodo = metodosDe(cat).first;
      } else {
        final u = await api.getMapa('/api/usuarios/${widget.id}');
        _codigo = u['codigo']?.toString();
        _nombres.text = u['nombres'] ?? '';
        _apellidos.text = u['apellidos'] ?? '';
        _telefono.text = u['telefono'] ?? '';
        _email.text = u['email'] ?? '';
        _nacimiento = leerFecha(u['fechaNacimiento']);
        _fotoId = u['fotoId'] as int?;
      }
      _error = null;
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    if (_nuevo && _plan == null) {
      avisar('Elige el plan que paga.', error: true);
      return;
    }
    setState(() => _guardando = true);
    final datos = {
      'nombres': _nombres.text.trim(),
      'apellidos': _apellidos.text.trim(),
      'telefono': _telefono.text.trim(),
      'email': _email.text.trim(),
      'fechaNacimiento': _nacimiento == null ? null : isoFecha(_nacimiento!),
      if (_nuevo) 'planId': _plan,
      if (_nuevo) 'metodoPago': _metodo,
    };
    try {
      int id;
      String mensaje;
      if (_nuevo) {
        final r = Map<String, dynamic>.from(await api.post('/api/usuarios', datos) as Map);
        id = r['id'] as int;
        mensaje = mensajeDe(r, 'Socio registrado.');
      } else {
        id = widget.id!;
        mensaje = mensajeDe(await api.put('/api/usuarios/$id', datos), 'Datos actualizados.');
      }
      if (_foto != null) {
        try {
          await api.put('/api/usuarios/$id/foto', FormData.fromMap({'foto': _foto!.parte()}));
        } catch (e) {
          avisar('Se guardaron los datos, pero no la foto: ${ApiError.desde(e).mensaje}', error: true);
          mensaje = '';
        }
      }
      if (mensaje.isNotEmpty) avisar(mensaje);
      ref.invalidate(catalogosProvider);
      if (!mounted) return;
      if (_nuevo) {
        context.pushReplacement('/usuarios/$id');
      } else {
        context.pop(true);
      }
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Cargando();
    if (_error != null) return VistaError(_error!, reintentar: _cargar);
    final cat = ref.watch(catalogosProvider).value;

    final foto = Column(children: [
      _foto != null
          ? ClipOval(child: Image.memory(_foto!.bytes, width: 110, height: 110, fit: BoxFit.cover, semanticLabel: 'Foto elegida'))
          : Foto(archivoId: _fotoId, nombre: '${_nombres.text} ${_apellidos.text}', tamano: 110),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          final a = await elegirFoto(context);
          if (a != null) setState(() => _foto = a);
        },
        icon: const Icon(Icons.photo_camera_outlined),
        label: Text(_foto == null && _fotoId == null ? 'Agregar foto' : 'Cambiar foto'),
      ),
      Text('JPG o PNG, hasta 5 MB', style: VG.cuerpo(size: 12, color: VG.gris)),
    ]);

    final campos = Column(children: [
      InputDecorator(
        decoration: const InputDecoration(labelText: 'Código (automático)', prefixIcon: Icon(Icons.qr_code)),
        child: Text(_codigo ?? '—', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
      ),
      const SizedBox(height: 12),
      FilaCampos([
        TextFormField(
          controller: _nombres,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombres *'),
          maxLength: 80,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe los nombres.' : null,
          onChanged: (_) => setState(() {}),
        ),
        TextFormField(
          controller: _apellidos,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Apellidos *'),
          maxLength: 80,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe los apellidos.' : null,
          onChanged: (_) => setState(() {}),
        ),
      ]),
      FilaCampos([
        TextFormField(
          controller: _telefono,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Teléfono (WhatsApp)', helperText: 'Ej.: 70012345'),
          maxLength: 20,
        ),
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Correo'),
          maxLength: 120,
          validator: (v) {
            final t = (v ?? '').trim();
            if (t.isEmpty) return null;
            return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'El correo no es válido.';
          },
        ),
      ]),
      CampoFecha(
        etiqueta: 'Fecha de nacimiento',
        valor: _nacimiento,
        opcional: true,
        hasta: DateTime.now(),
        desde: DateTime(1920),
        alCambiar: (d) => setState(() => _nacimiento = d),
      ),
    ]);

    return Contenido(maxAncho: 980, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => context.canPop() ? context.pop() : context.go('/usuarios'), icon: const Icon(Icons.arrow_back), label: const Text('Volver')),
      ),
      Cabecera(_nuevo ? 'Nuevo socio' : 'Editar socio', subtitulo: _nuevo ? 'Se registra con su primer pago y queda activo.' : null),
      Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Tarjeta(
            titulo: 'Datos personales',
            relleno: const EdgeInsets.all(18),
            child: LayoutBuilder(
              builder: (context, c) => c.maxWidth < 640
                  ? Column(children: [foto, const SizedBox(height: 16), campos])
                  : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [foto, const SizedBox(width: 24), Expanded(child: campos)]),
            ),
          ),
          if (_nuevo) ...[
            separador,
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFFCFBFF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE3D9FA), width: 2),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Primer pago', style: VG.titulo(size: 19, peso: FontWeight.w800)),
                const SizedBox(height: 10),
                SelectorPlan(planes: planesDe(cat), valor: _plan, alCambiar: (v) => setState(() => _plan = v)),
                const SizedBox(height: 14),
                Text('Método de pago', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
                const SizedBox(height: 8),
                SelectorMetodo(metodos: metodosDe(cat), valor: _metodo, alCambiar: (v) => setState(() => _metodo = v)),
              ]),
            ),
          ],
          separador,
          Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: [
            OutlinedButton(onPressed: () => context.canPop() ? context.pop() : context.go('/usuarios'), child: const Text('Cancelar')),
            FilledButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_outlined),
              label: Text(_nuevo ? 'Registrar y cobrar' : 'Guardar cambios'),
            ),
          ]),
        ]),
      ),
    ]);
  }
}
