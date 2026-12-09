import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';

/// Planes de mensualidad (solo administración).
/// Un plan con pagos no se borra: se desactiva. Siempre queda al menos uno activo.
class PantallaPlanes extends ConsumerStatefulWidget {
  const PantallaPlanes({super.key});

  @override
  ConsumerState<PantallaPlanes> createState() => _PantallaPlanesState();
}

class _PantallaPlanesState extends ConsumerState<PantallaPlanes> {
  List<Map<String, dynamic>>? _planes;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await api.getLista('/api/planes');
      if (mounted) {
        setState(() {
          _planes = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    ref.invalidate(catalogosProvider);
  }

  Future<void> _editar([Map<String, dynamic>? plan]) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogoPlan(plan: plan));
    if (ok == true) _cargar();
  }

  Future<void> _estado(Map<String, dynamic> p) async {
    final r = await intentar(() => api.post('/api/planes/${p['id']}/estado'));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _borrar(Map<String, dynamic> p) async {
    if (!await confirmar(context, 'Eliminar plan', '¿Eliminar el plan «${p['nombre']}»? No tiene pagos registrados.', si: 'Eliminar', peligro: true)) return;
    final r = await intentar(() => api.delete('/api/planes/${p['id']}'));
    if (r != null) avisar(mensajeDe(r, 'Plan eliminado.'));
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final planes = _planes;
    return Contenido(
      alRefrescar: _cargar,
      children: [
        Cabecera('Planes', subtitulo: 'Precios de la mensualidad', acciones: [
          FilledButton.icon(onPressed: () => _editar(), icon: const Icon(Icons.add), label: const Text('Nuevo plan')),
        ]),
        if (planes == null)
          _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando()
        else if (planes.isEmpty)
          const Vacio('No hay planes.')
        else
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth >= 1100 ? 3 : c.maxWidth >= 680 ? 2 : 1;
            final ancho = (c.maxWidth - 14 * (cols - 1)) / cols;
            return Wrap(spacing: 14, runSpacing: 14, children: [
              for (final p in planes) SizedBox(width: ancho, child: _tarjeta(p)),
            ]);
          }),
      ],
    );
  }

  Widget _tarjeta(Map<String, dynamic> p) {
    final activo = p['activo'] == true;
    final ahorro = aDouble(p['ahorro']) ?? 0;
    final meses = aInt(p['meses']);
    return Card(
      child: Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: activo ? VG.fucsia : VG.gris, width: 5))),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(p['nombre'] ?? '', style: VG.titulo(size: 22))),
            Etiqueta(activo ? 'Activo' : 'Inactivo', color: activo ? VG.verde : VG.gris),
          ]),
          const SizedBox(height: 6),
          Text(bs(p['precio']), style: VG.cifra(size: 32, color: activo ? VG.indigo : VG.gris)),
          Text(meses == 1 ? '1 mes' : '$meses meses · ${bs(p['precioPorMes'])} por mes', style: VG.cuerpo(color: VG.gris, peso: FontWeight.w600)),
          if (ahorro > 0) ...[
            const SizedBox(height: 6),
            Etiqueta('Ahorra ${bs(ahorro)} (${numero(p['ahorroPorcentaje'], decimales: 0)}%) frente al mensual', color: VG.aquaOscuro, icono: Icons.savings_outlined),
          ],
          if ((p['descripcion'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(p['descripcion'], style: VG.cuerpo(size: 13.5)),
          ],
          const SizedBox(height: 10),
          Text('${plural(aInt(p['pagos']), 'pago')} · ${bs(p['totalCobrado'])} cobrados', style: VG.cuerpo(size: 12.5, color: VG.gris)),
          const Divider(height: 22),
          Wrap(spacing: 6, runSpacing: 6, children: [
            OutlinedButton.icon(onPressed: () => _editar(p), icon: const Icon(Icons.edit_outlined, size: 18), label: const Text('Editar')),
            OutlinedButton.icon(
              onPressed: () => _estado(p),
              icon: Icon(activo ? Icons.pause_circle_outline : Icons.play_circle_outline, size: 18),
              label: Text(activo ? 'Desactivar' : 'Activar'),
            ),
            if (p['sePuedeBorrar'] == true)
              TextButton.icon(
                onPressed: () => _borrar(p),
                style: TextButton.styleFrom(foregroundColor: VG.rojo),
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('Eliminar'),
              ),
          ]),
        ]),
      ),
    );
  }
}

class _DialogoPlan extends StatefulWidget {
  const _DialogoPlan({this.plan});

  final Map<String, dynamic>? plan;

  @override
  State<_DialogoPlan> createState() => _DialogoPlanState();
}

class _DialogoPlanState extends State<_DialogoPlan> {
  final _form = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.plan?['nombre'] ?? '');
  late final _meses = TextEditingController(text: '${widget.plan?['meses'] ?? 1}');
  late final _precio = TextEditingController(text: widget.plan == null ? '' : numero(widget.plan!['precio']).replaceAll('.', ''));
  late final _descripcion = TextEditingController(text: widget.plan?['descripcion'] ?? '');
  late bool _activo = widget.plan?['activo'] ?? true;
  bool _guardando = false;

  double? get _valorPrecio => double.tryParse(_precio.text.trim().replaceAll('.', '').replaceAll(',', '.'));

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final datos = {
      'nombre': _nombre.text.trim(),
      'meses': int.parse(_meses.text.trim()),
      'precio': _valorPrecio,
      'descripcion': _descripcion.text.trim(),
      'activo': _activo,
    };
    final id = widget.plan?['id'];
    final r = await intentar(() => id == null ? api.post('/api/planes', datos) : api.put('/api/planes/$id', datos));
    if (!mounted) return;
    if (r != null) {
      avisar(mensajeDe(r, 'Plan guardado.'));
      Navigator.pop(context, true);
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.plan == null ? 'Nuevo plan' : 'Editar plan'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: _nombre,
                decoration: const InputDecoration(labelText: 'Nombre *', helperText: 'Ej.: Mensual, Trimestral'),
                maxLength: 60,
                validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre del plan.' : null,
              ),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: TextFormField(
                    controller: _meses,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Meses *'),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 24 ? 'Entre 1 y 24 meses.' : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _precio,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Precio (Bs) *', prefixText: 'Bs '),
                    validator: (_) => (_valorPrecio ?? 0) <= 0 ? 'Escribe un precio mayor a 0.' : null,
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(controller: _descripcion, decoration: const InputDecoration(labelText: 'Descripción'), maxLines: 2, maxLength: 200),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Plan activo'),
                subtitle: const Text('Solo los planes activos se pueden cobrar.'),
                value: _activo,
                onChanged: (v) => setState(() => _activo = v),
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
