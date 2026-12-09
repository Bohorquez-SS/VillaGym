import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import 'cuentas.dart' show validarContrasena;

/// Administración de la app móvil (solo administrador): días de gracia, WhatsApp de
/// recepción y cuentas de instructor (coaches que asignan rutinas y miden a los socios).
class PantallaAppMovil extends StatefulWidget {
  const PantallaAppMovil({super.key});

  @override
  State<PantallaAppMovil> createState() => _PantallaAppMovilState();
}

class _PantallaAppMovilState extends State<PantallaAppMovil> {
  Map<String, dynamic>? _config;
  List<Map<String, dynamic>>? _instructores;
  Object? _error;
  final _gracia = TextEditingController();
  final _whatsapp = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _gracia.dispose();
    _whatsapp.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final r = await Future.wait([api.getMapa('/api/configuracion/app'), api.getLista('/api/instructores')]);
      if (!mounted) return;
      final config = r[0] as Map<String, dynamic>;
      setState(() {
        _config = config;
        _instructores = r[1] as List<Map<String, dynamic>>;
        _error = null;
        _gracia.text = '${config['diasGracia'] ?? 5}';
        _whatsapp.text = config['whatsAppGimnasio']?.toString() ?? '';
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final r = await intentar(() => api.put('/api/configuracion/app', {
          'diasGracia': int.parse(_gracia.text.trim()),
          'whatsAppGimnasio': _whatsapp.text.trim(),
        }));
    if (mounted) setState(() => _guardando = false);
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _crear(Map<String, dynamic> p) async {
    final r = await showDialog<bool>(context: context, builder: (_) => _DialogoInstructor(personal: p));
    if (r == true) _cargar();
  }

  Future<void> _contrasena(Map<String, dynamic> p, Map<String, dynamic> c) async {
    final clave = await pedirTexto(context, 'Nueva contraseña',
        etiqueta: 'Contraseña para ${c['nombreUsuario']}',
        ayuda: 'Cierra sus sesiones abiertas y desbloquea la cuenta.',
        si: 'Guardar',
        oculto: true,
        validar: validarContrasena);
    if (clave == null) return;
    final r = await intentar(() => api.post('/api/instructores/${c['id']}/contrasena', {'contrasena': clave}));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _estado(Map<String, dynamic> p, Map<String, dynamic> c) async {
    final activo = c['activo'] == true;
    if (activo &&
        !await confirmar(context, 'Desactivar instructor', '${p['nombre']} ya no podrá entrar a la app. Sus rutinas asignadas se mantienen.',
            si: 'Desactivar', peligro: true)) {
      return;
    }
    final r = await intentar(() => api.post('/api/instructores/${c['id']}/estado'));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    final instructores = _instructores;
    if (config == null || instructores == null) {
      return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    }
    final dias = aInt(config['diasGracia']);

    final ajustes = Tarjeta(
      titulo: 'Acceso de los socios',
      icono: Icons.timer_outlined,
      relleno: const EdgeInsets.all(18),
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(
            'Cuando la mensualidad vence, la app sigue completa durante los días de gracia. Después queda restringida: '
            'el socio solo ve su mensualidad, sus pagos y el historial de medidas; las rutinas y el seguimiento se ocultan hasta que renueve.',
            style: VG.cuerpo(color: VG.gris),
          ),
          const SizedBox(height: 16),
          FilaCampos([
            TextFormField(
              controller: _gracia,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Días de gracia', suffixText: 'días', helperText: 'De 0 a 30. Por defecto 5.'),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return n == null || n < 0 || n > 30 ? 'Escribe un número de 0 a 30.' : null;
              },
            ),
            TextFormField(
              controller: _whatsapp,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'WhatsApp de recepción',
                prefixIcon: Icon(Icons.chat_outlined),
                helperText: 'El socio escribe a este número para renovar.',
              ),
            ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Text('${numero(config['sociosConApp'])} socios con la app activada · gracia actual: ${plural(dias, 'día', 'días')}',
                  style: VG.cuerpo(size: 13, color: VG.gris)),
            ),
            FilledButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar'),
            ),
          ]),
        ]),
      ),
    );

    final lista = Tarjeta(
      titulo: 'Instructores',
      icono: Icons.sports_gymnastics,
      child: instructores.isEmpty
          ? const Vacio('No hay personal activo.')
          : Column(children: [
              for (final p in instructores) ...[
                _FilaInstructor(
                  personal: p,
                  alCrear: () => _crear(p),
                  alContrasena: (c) => _contrasena(p, c),
                  alEstado: (c) => _estado(p, c),
                ),
                const Divider(),
              ],
            ]),
    );

    return Contenido(
      alRefrescar: _cargar,
      children: [
        const Cabecera('App móvil', subtitulo: 'Acceso de los socios y cuentas de los instructores'),
        ajustes,
        separador,
        Text(
          'Los instructores entran a la app con «Personal», buscan al socio, registran sus mediciones oficiales y le asignan rutinas. '
          'La app del socio se activa desde la ficha de cada socio.',
          style: VG.cuerpo(size: 13, color: VG.gris),
        ),
        separador,
        lista,
      ],
    );
  }
}

class _FilaInstructor extends StatelessWidget {
  const _FilaInstructor({required this.personal, required this.alCrear, required this.alContrasena, required this.alEstado});

  final Map<String, dynamic> personal;
  final VoidCallback alCrear;
  final void Function(Map<String, dynamic>) alContrasena, alEstado;

  @override
  Widget build(BuildContext context) {
    final c = personal['cuenta'] == null ? null : Map<String, dynamic>.from(personal['cuenta'] as Map);
    final activo = c?['activo'] == true;
    final detalle = c == null
        ? '${personal['categoria']} · sin cuenta de instructor'
        : 'Usuario «${c['nombreUsuario']}» · ${plural(aInt(personal['rutinas']), 'rutina activa', 'rutinas activas')}'
            '${c['ultimoAcceso'] == null ? '' : ' · último acceso ${haceCuanto(c['ultimoAcceso'])}'}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 260, maxWidth: 560),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Foto(archivoId: personal['fotoId'] as int?, nombre: personal['nombre'] ?? '', tamano: 42),
            const SizedBox(width: 12),
            Flexible(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(personal['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                  Text(personal['codigo'] ?? '', style: VG.cuerpo(size: 12.5, color: VG.gris)),
                  if (c != null) Etiqueta(activo ? 'Activa' : 'Desactivada', color: activo ? VG.aquaOscuro : VG.rojo),
                  if (c?['bloqueada'] == true) const Etiqueta('Bloqueada', color: VG.rojo, icono: Icons.lock_clock),
                ]),
                Text(detalle, style: VG.cuerpo(size: 13, color: VG.gris)),
              ]),
            ),
          ]),
        ),
        if (c == null)
          OutlinedButton.icon(onPressed: alCrear, icon: const Icon(Icons.person_add_alt), label: const Text('Crear cuenta'))
        else
          Wrap(spacing: 6, children: [
            TextButton.icon(onPressed: () => alContrasena(c), icon: const Icon(Icons.key, size: 18), label: const Text('Contraseña')),
            TextButton.icon(
              onPressed: () => alEstado(c),
              style: TextButton.styleFrom(foregroundColor: activo ? VG.rojo : VG.aquaOscuro),
              icon: Icon(activo ? Icons.block : Icons.check_circle_outline, size: 18),
              label: Text(activo ? 'Desactivar' : 'Reactivar'),
            ),
          ]),
      ]),
    );
  }
}

class _DialogoInstructor extends StatefulWidget {
  const _DialogoInstructor({required this.personal});

  final Map<String, dynamic> personal;

  @override
  State<_DialogoInstructor> createState() => _DialogoInstructorState();
}

class _DialogoInstructorState extends State<_DialogoInstructor> {
  final _form = GlobalKey<FormState>();
  late final _usuario = TextEditingController(text: _sugerido());
  final _clave = TextEditingController();
  bool _enviando = false;

  /// Usuario sugerido: el primer nombre en minúsculas y sin tildes.
  String _sugerido() {
    const tildes = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ñ': 'n', 'ü': 'u'};
    final nombre = (widget.personal['nombre']?.toString() ?? '').split(' ').first.toLowerCase();
    return nombre.split('').map((c) => tildes[c] ?? c).join();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _enviando = true);
    final r = await intentar(() => api.post('/api/instructores', {
          'personalId': widget.personal['personalId'],
          'usuario': _usuario.text.trim(),
          'contrasena': _clave.text,
        }));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (r != null) {
      avisar(mensajeDe(r));
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cuenta de instructor'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${widget.personal['nombre']} · ${widget.personal['categoria']}', style: VG.cuerpo(color: VG.gris)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _usuario,
              decoration: const InputDecoration(labelText: 'Usuario', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) {
                final t = (v ?? '').trim();
                if (t.length < 3) return 'Al menos 3 caracteres.';
                if (t.contains(' ')) return 'Sin espacios.';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _clave,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Contraseña', prefixIcon: Icon(Icons.lock_outline), helperText: 'Mínimo 8 caracteres, con letras y números.'),
              validator: (v) => validarContrasena(v ?? ''),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(onPressed: _enviando ? null : _guardar, child: const Text('Crear cuenta')),
      ],
    );
  }
}
