import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/seguimiento.dart';
import 'estado_socio.dart';

/// Progreso del socio: gráficos de peso, IMC y medidas, metas e historial.
/// El historial se ve siempre (son sus datos); registrar y las metas exigen la app completa.
class PantallaProgresoSocio extends ConsumerStatefulWidget {
  const PantallaProgresoSocio({super.key});

  @override
  ConsumerState<PantallaProgresoSocio> createState() => _PantallaProgresoSocioState();
}

class _PantallaProgresoSocioState extends ConsumerState<PantallaProgresoSocio> {
  List<Map<String, dynamic>>? _mediciones;
  List<Map<String, dynamic>> _metas = const [];
  bool _metasBloqueadas = false;
  Object? _error;
  Metrica _metrica = Metrica.peso;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final mediciones = await api.getLista('/api/socio/mediciones');
      var metas = <Map<String, dynamic>>[];
      var bloqueadas = false;
      try {
        metas = await api.getLista('/api/socio/metas');
      } catch (e) {
        if (!esRestringido(e)) rethrow;
        bloqueadas = true;
      }
      if (!mounted) return;
      setState(() {
        _mediciones = mediciones;
        _metas = metas;
        _metasBloqueadas = bloqueadas;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _registrar() async {
    final ultima = _mediciones!.isEmpty ? null : _mediciones!.last;
    final datos = await pedirMedicion(context, oficial: false, ultima: ultima);
    if (datos == null) return;
    final r = await intentar(() => api.post('/api/socio/mediciones', datos));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
      ref.read(inicioSocioProvider.notifier).refrescar();
    }
  }

  Future<void> _borrar(Map<String, dynamic> m) async {
    if (!await confirmar(context, 'Borrar medición', '¿Borrar la medición del ${fecha(m['fecha'])}?', si: 'Borrar', peligro: true)) return;
    if (await intentar(() => api.delete('/api/socio/mediciones/${m['id']}')) != null) _cargar();
  }

  Future<void> _nuevaMeta() async {
    final datos = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => const _DialogoMeta());
    if (datos == null) return;
    final r = await intentar(() => api.post('/api/socio/metas', datos));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _cancelarMeta(Map<String, dynamic> m) async {
    if (!await confirmar(context, 'Cancelar meta', '¿Cancelar la meta de ${m['nombre'].toString().toLowerCase()}?', si: 'Cancelar meta', peligro: true)) return;
    if (await intentar(() => api.post('/api/socio/metas/${m['id']}/cancelar')) != null) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final mediciones = _mediciones;
    if (mediciones == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final inicio = ref.watch(inicioSocioProvider).value;
    final completo = inicio == null || accesoCompleto(Map<String, dynamic>.from(inicio['acceso'] as Map));
    final disponibles = Metrica.todas.where((m) => m.puntos(mediciones).isNotEmpty).toList();
    if (!disponibles.contains(_metrica) && disponibles.isNotEmpty) _metrica = disponibles.first;
    final puntos = _metrica.puntos(mediciones);
    final tipoMeta = switch (_metrica.clave) { 'pesoKg' => 'peso', 'grasaPct' => 'grasa', 'cinturaCm' => 'cintura', _ => null };
    final meta = _metas.where((m) => m['tipo'] == tipoMeta && m['estado'] == 'activa').firstOrNull;

    return Contenido(
      maxAncho: 680,
      alRefrescar: _cargar,
      children: [
        if (completo)
          FilledButton.icon(
            onPressed: _registrar,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            icon: const Icon(Icons.add),
            label: const Text('Registrar mi peso'),
          ),
        if (completo) separador,
        Tarjeta(
          titulo: 'Evolución',
          icono: Icons.show_chart,
          relleno: const EdgeInsets.fromLTRB(12, 12, 16, 16),
          child: disponibles.isEmpty
              ? const Vacio('Todavía no hay mediciones. Tu instructor hará tu evaluación inicial.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: [
                      for (final m in disponibles)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(m.nombre),
                            selected: m == _metrica,
                            onSelected: (_) => setState(() => _metrica = m),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  GraficoLinea(puntos: puntos, metrica: _metrica, objetivo: meta == null ? null : aDouble(meta['valorObjetivo'])),
                  const SizedBox(height: 10),
                  Padding(padding: const EdgeInsets.only(left: 4), child: Comparacion(metrica: _metrica, puntos: puntos)),
                  if (_metrica == Metrica.imc) ...[
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text('IMC: menos de 18,5 bajo peso · 18,5 a 24,9 normal · 25 a 29,9 sobrepeso · 30 o más obesidad.',
                          style: VG.cuerpo(size: 12, color: VG.gris)),
                    ),
                  ],
                ]),
        ),
        separador,
        Tarjeta(
          titulo: 'Mis metas',
          icono: Icons.flag_outlined,
          accion: completo && !_metasBloqueadas ? TextButton.icon(onPressed: _nuevaMeta, icon: const Icon(Icons.add), label: const Text('Nueva')) : null,
          child: _metasBloqueadas || !completo
              ? const Vacio('Renueva tu plan para ver y crear metas.')
              : _metas.isEmpty
                  ? const Vacio('Ponte una meta: bajar de peso, de % de grasa, de cintura o entrenar más días al mes.')
                  : Column(children: [
                      for (final m in _metas) ...[
                        TarjetaMeta(meta: m, alCancelar: () => _cancelarMeta(m)),
                        const Divider(),
                      ],
                    ]),
        ),
        separador,
        Tarjeta(
          titulo: 'Historial',
          icono: Icons.history,
          child: mediciones.isEmpty
              ? const Vacio('Sin mediciones.')
              : Column(children: [
                  for (final m in mediciones.reversed) ...[
                    FilaMedicion(m: m, alBorrar: completo && m['origen'] == 'socio' ? () => _borrar(m) : null),
                    const Divider(),
                  ],
                ]),
        ),
      ],
    );
  }
}

class _DialogoMeta extends StatefulWidget {
  const _DialogoMeta();

  @override
  State<_DialogoMeta> createState() => _DialogoMetaState();
}

class _DialogoMetaState extends State<_DialogoMeta> {
  final _form = GlobalKey<FormState>();
  final _valor = TextEditingController();
  String _tipo = 'peso';
  DateTime? _limite;

  static const _tipos = {
    'peso': ('Peso', 'kg'),
    'grasa': ('% de grasa', '%'),
    'cintura': ('Cintura', 'cm'),
    'asistencia': ('Entradas en el mes', 'entradas'),
  };

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva meta'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              initialValue: _tipo,
              decoration: const InputDecoration(labelText: 'Quiero mejorar'),
              items: [for (final e in _tipos.entries) DropdownMenuItem(value: e.key, child: Text(e.value.$1))],
              onChanged: (v) => setState(() => _tipo = v ?? 'peso'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _valor,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              decoration: InputDecoration(labelText: 'Valor objetivo', suffixText: _tipos[_tipo]!.$2),
              validator: (v) {
                final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                return n == null || n <= 0 ? 'Escribe el valor que quieres alcanzar.' : null;
              },
            ),
            const SizedBox(height: 12),
            CampoFecha(
              etiqueta: 'Fecha límite (opcional)',
              valor: _limite,
              opcional: true,
              desde: DateTime.now().add(const Duration(days: 1)),
              hasta: DateTime.now().add(const Duration(days: 730)),
              alCambiar: (d) => setState(() => _limite = d),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(
          onPressed: () {
            if (!_form.currentState!.validate()) return;
            Navigator.pop(context, {
              'tipo': _tipo,
              'valorObjetivo': double.parse(_valor.text.replaceAll(',', '.')),
              'fechaLimite': _limite == null ? null : isoFecha(_limite!),
            });
          },
          child: const Text('Crear meta'),
        ),
      ],
    );
  }
}
