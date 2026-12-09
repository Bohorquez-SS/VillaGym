import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';

/// Valida la contraseña con la misma regla de la API: 8+ caracteres, letras y números.
String? validarContrasena(String v) {
  if (v.length < 8) return 'Debe tener al menos 8 caracteres.';
  if (!RegExp(r'[A-Za-zÁÉÍÓÚáéíóúÑñ]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) return 'Debe tener letras y números.';
  return null;
}

/// Cuentas de acceso (solo administración).
class PantallaCuentas extends ConsumerStatefulWidget {
  const PantallaCuentas({super.key});

  @override
  ConsumerState<PantallaCuentas> createState() => _PantallaCuentasState();
}

class _PantallaCuentasState extends ConsumerState<PantallaCuentas> {
  final _buscar = TextEditingController();
  final _demora = Demora();

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/cuentas', {'buscar': _buscar.text, 'pagina': pagina, 'tamano': tamano}));

  @override
  void initState() {
    super.initState();
    _p.reiniciar();
  }

  @override
  void dispose() {
    _p.dispose();
    _demora.cancelar();
    super.dispose();
  }

  Future<void> _editar([Map<String, dynamic>? c]) async {
    final yo = ref.read(sesionProvider).cuenta?.id;
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogoCuenta(cuenta: c, esYo: c != null && c['id'] == yo));
    if (ok == true) {
      _p.recargar();
      ref.read(sesionProvider.notifier).actualizarCuenta();
    }
  }

  Future<void> _restablecer(Map<String, dynamic> c) async {
    final nueva = await pedirTexto(context, 'Restablecer contraseña',
        etiqueta: 'Contraseña nueva',
        ayuda: 'Se quitará el bloqueo de «${c['usuario']}» y se cerrarán sus sesiones abiertas. Entrégale la contraseña en persona.',
        oculto: true,
        si: 'Restablecer',
        validar: validarContrasena);
    if (nueva == null) return;
    final r = await intentar(() => api.post('/api/cuentas/${c['id']}/restablecer', {'nueva': nueva}));
    if (r != null) {
      avisar(mensajeDe(r, 'Contraseña restablecida.'));
      _p.recargar();
    }
  }

  Future<void> _desbloquear(Map<String, dynamic> c) async {
    final r = await intentar(() => api.post('/api/cuentas/${c['id']}/desbloquear'));
    if (r != null) {
      avisar(mensajeDe(r, 'Cuenta desbloqueada.'));
      _p.recargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final yo = ref.watch(sesionProvider).cuenta?.id;
    return ListaPaginada(
      paginador: _p,
      titulo: 'Cuentas',
      vacio: 'Ninguna cuenta coincide.',
      encabezado: [
        Cabecera('Cuentas', subtitulo: 'Quién puede entrar al sistema y con qué rol', acciones: [
          FilledButton.icon(onPressed: () => _editar(), icon: const Icon(Icons.person_add_alt_1), label: const Text('Nueva cuenta')),
        ]),
        ListenableBuilder(
          listenable: _p,
          builder: (_, _) {
            final r = _p.resumen ?? const {};
            return RejillaKpis(maxColumnas: 4, hijos: [
              Kpi(titulo: 'Administradores', valor: numero(r['administradores'] ?? 0), icono: Icons.admin_panel_settings_outlined, color: VG.fucsia),
              Kpi(titulo: 'Recepción', valor: numero(r['recepcion'] ?? 0), icono: Icons.support_agent, color: VG.aquaOscuro),
              Kpi(titulo: 'Inactivas', valor: numero(r['inactivas'] ?? 0), icono: Icons.person_off_outlined, color: VG.gris),
              Kpi(titulo: 'Bloqueadas', valor: numero(r['bloqueadas'] ?? 0), icono: Icons.lock_clock, color: VG.rojo),
            ]);
          },
        ),
        separador,
        CampoBuscar(controller: _buscar, pista: 'Usuario, nombre o correo', alCambiar: (_) => _demora(_p.reiniciar)),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 40, principal: 'Cuenta', columnas: [(2, 'Rol'), (2, 'Último acceso'), (2, 'Estado')], fin: 150),
      fila: (context, c) {
        final bloqueada = c['bloqueada'] == true;
        final activo = c['activo'] == true;
        final esYo = c['id'] == yo;
        return FilaLista(
          tachada: !activo,
          inicio: CircleAvatar(
            backgroundColor: activo ? VG.aqua : const Color(0xFFE6E1F5),
            child: Text(iniciales(c['nombreCompleto']), style: VG.cuerpo(size: 13, color: VG.indigo, peso: FontWeight.w800)),
          ),
          titulo: Text('${c['nombreCompleto']}${esYo ? ' (tú)' : ''}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
          subtitulo: Text('${c['usuario']} · ${c['email']}'),
          columnas: [
            (2, Align(alignment: Alignment.centerLeft, child: Etiqueta(c['rol'] == Rol.administrador ? 'Administrador' : 'Recepción', color: c['rol'] == Rol.administrador ? VG.fucsia : VG.aquaOscuro))),
            (2, Text(c['ultimoAcceso'] == null ? 'Nunca entró' : fechaHora(c['ultimoAcceso']), style: VG.cuerpo(size: 13))),
            (
              2,
              Wrap(spacing: 6, runSpacing: 4, children: [
                Etiqueta(activo ? 'Activa' : 'Inactiva', color: activo ? VG.verde : VG.gris),
                if (bloqueada) Etiqueta('Bloqueada hasta ${hora(c['bloqueadoHasta'])}', color: VG.rojo, icono: Icons.lock_clock),
                if (!bloqueada && aInt(c['intentosFallidos']) > 0) Etiqueta('${c['intentosFallidos']} intentos fallidos', color: VG.amarilloTexto),
              ])
            ),
          ],
          fin: Wrap(spacing: 2, children: [
            IconButton(tooltip: 'Editar cuenta', onPressed: () => _editar(c), icon: const Icon(Icons.edit_outlined)),
            IconButton(tooltip: 'Restablecer contraseña', onPressed: esYo ? null : () => _restablecer(c), icon: const Icon(Icons.key_outlined)),
            if (bloqueada) IconButton(tooltip: 'Desbloquear', onPressed: () => _desbloquear(c), icon: const Icon(Icons.lock_open, color: VG.rojo)),
          ]),
        );
      },
    );
  }
}

class _DialogoCuenta extends StatefulWidget {
  const _DialogoCuenta({this.cuenta, this.esYo = false});

  final Map<String, dynamic>? cuenta;
  final bool esYo;

  @override
  State<_DialogoCuenta> createState() => _DialogoCuentaState();
}

class _DialogoCuentaState extends State<_DialogoCuenta> {
  final _form = GlobalKey<FormState>();
  late final _usuario = TextEditingController(text: widget.cuenta?['usuario'] ?? '');
  late final _nombre = TextEditingController(text: widget.cuenta?['nombreCompleto'] ?? '');
  late final _email = TextEditingController(text: widget.cuenta?['email'] ?? '');
  final _contrasena = TextEditingController();
  late String _rol = widget.cuenta?['rol'] ?? Rol.recepcion;
  late bool _activo = widget.cuenta?['activo'] ?? true;
  bool _guardando = false;

  bool get _nueva => widget.cuenta == null;

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final datos = {
      'usuario': _usuario.text.trim(),
      'nombreCompleto': _nombre.text.trim(),
      'email': _email.text.trim(),
      'rol': _rol,
      'activo': _activo,
      if (_nueva) 'contrasena': _contrasena.text,
    };
    final r = await intentar(() => _nueva ? api.post('/api/cuentas', datos) : api.put('/api/cuentas/${widget.cuenta!['id']}', datos));
    if (!mounted) return;
    if (r != null) {
      avisar(mensajeDe(r, 'Cuenta guardada.'));
      Navigator.pop(context, true);
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_nueva ? 'Nueva cuenta' : 'Editar cuenta'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextFormField(
                controller: _usuario,
                decoration: const InputDecoration(labelText: 'Usuario *'),
                maxLength: 50,
                validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el usuario.' : null,
              ),
              TextFormField(
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre completo *'),
                maxLength: 120,
                validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre completo.' : null,
              ),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo *'),
                maxLength: 120,
                validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'El correo no es válido.',
              ),
              if (_nueva)
                TextFormField(
                  controller: _contrasena,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Contraseña inicial *', helperText: 'Mínimo 8 caracteres, con letras y números.'),
                  validator: (v) => validarContrasena(v ?? ''),
                ),
              const SizedBox(height: 14),
              Text('Rol', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [
                ChoiceChip(label: const Text('Administrador'), selected: _rol == Rol.administrador, onSelected: widget.esYo ? null : (_) => setState(() => _rol = Rol.administrador)),
                ChoiceChip(label: const Text('Recepción'), selected: _rol == Rol.recepcion, onSelected: widget.esYo ? null : (_) => setState(() => _rol = Rol.recepcion)),
              ]),
              if (widget.esYo) Text('No puedes cambiar tu propio rol ni desactivarte.', style: VG.cuerpo(size: 12, color: VG.gris)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Cuenta activa'),
                subtitle: const Text('Una cuenta inactiva no puede entrar y su sesión se cierra.'),
                value: _activo,
                onChanged: widget.esYo ? null : (v) => setState(() => _activo = v),
              ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _guardando ? null : _guardar, child: const Text('Guardar')),
      ],
    );
  }
}
