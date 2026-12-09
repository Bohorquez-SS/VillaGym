import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';

/// Un ejercicio dentro de un día de la rutina que se está armando.
class _Item {
  _Item({required this.ejercicioId, required this.nombre, required this.grupo, this.series = 3, this.reps = '12', this.peso, this.descanso = 60, this.nota});

  final int ejercicioId;
  final String nombre, grupo;
  int series;
  String reps;
  double? peso;
  int? descanso;
  String? nota;

  factory _Item.deJson(Map<String, dynamic> e) => _Item(
        ejercicioId: aInt(e['ejercicioId']),
        nombre: e['nombre']?.toString() ?? '',
        grupo: e['grupo']?.toString() ?? '',
        series: aInt(e['series']),
        reps: e['repeticiones']?.toString() ?? '',
        peso: e['pesoKg'] == null ? null : aDouble(e['pesoKg']),
        descanso: e['descansoSeg'] == null ? null : aInt(e['descansoSeg']),
        nota: e['nota']?.toString(),
      );

  String get resumen => [
        '$series × $reps',
        if (peso != null) '${numero(peso!)} kg',
        if (descanso != null) 'descanso ${descanso! >= 60 && descanso! % 60 == 0 ? '${descanso! ~/ 60} min' : '$descanso s'}',
      ].join(' · ');
}

/// Editor de rutinas del instructor. Guardar asigna la rutina al socio y archiva la anterior.
/// Con [base] se parte de una rutina existente (para ajustarla o reutilizarla).
class PantallaEditorRutina extends StatefulWidget {
  const PantallaEditorRutina({super.key, required this.usuarioId, this.base});

  final int usuarioId;
  final int? base;

  @override
  State<PantallaEditorRutina> createState() => _PantallaEditorRutinaState();
}

class _PantallaEditorRutinaState extends State<PantallaEditorRutina> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _indicaciones = TextEditingController();
  String? _objetivo;
  int _dias = 3, _dia = 1;
  final Map<int, List<_Item>> _items = {for (var d = 1; d <= 7; d++) d: <_Item>[]};
  List<Map<String, dynamic>> _catalogo = [];
  List<String> _objetivos = [], _grupos = [];
  String? _socio;
  bool _cargado = false, _guardando = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _indicaciones.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final r = await Future.wait([
        api.getLista('/api/instructor/ejercicios'),
        api.getMapa('/api/instructor/inicio'),
        api.getMapa('/api/instructor/socios/${widget.usuarioId}'),
        if (widget.base != null) api.getMapa('/api/instructor/rutinas/${widget.base}'),
      ]);
      if (!mounted) return;
      final inicio = r[1] as Map<String, dynamic>;
      setState(() {
        _catalogo = r[0] as List<Map<String, dynamic>>;
        _objetivos = (inicio['objetivos'] as List).map((e) => e.toString()).toList();
        _grupos = (inicio['grupos'] as List).map((e) => e.toString()).toList();
        _socio = (r[2] as Map)['nombreCompleto']?.toString();
        if (r.length > 3) _copiar(r[3] as Map<String, dynamic>);
        _cargado = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _copiar(Map<String, dynamic> base) {
    _nombre.text = base['nombre']?.toString() ?? '';
    _indicaciones.text = base['indicaciones']?.toString() ?? '';
    _objetivo = base['objetivo']?.toString();
    _dias = aInt(base['dias']).clamp(1, 7);
    for (final d in (base['diasRutina'] as List).map((e) => Map<String, dynamic>.from(e as Map))) {
      _items[aInt(d['dia'])] = (d['ejercicios'] as List).map((e) => _Item.deJson(Map<String, dynamic>.from(e as Map))).toList();
    }
  }

  Future<void> _agregar() async {
    final e = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SelectorEjercicio(catalogo: _catalogo, grupos: _grupos, alCrear: (n) => setState(() => _catalogo = [..._catalogo, n])),
    );
    if (e == null) return;
    final item = _Item(ejercicioId: aInt(e['id']), nombre: e['nombre']?.toString() ?? '', grupo: e['grupoMuscular']?.toString() ?? '');
    if (!mounted) return;
    if (await _editar(item, nuevo: true)) setState(() => _items[_dia]!.add(item));
  }

  /// Edita series, repeticiones, peso, descanso y nota. Devuelve true si se aceptó.
  Future<bool> _editar(_Item item, {bool nuevo = false}) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogoItem(item: item, nuevo: nuevo));
    if (ok == true) setState(() {});
    return ok == true;
  }

  void _mover(int i, int delta) {
    final l = _items[_dia]!;
    final j = i + delta;
    if (j < 0 || j >= l.length) return;
    setState(() => l.insert(j, l.removeAt(i)));
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    for (var d = 1; d <= _dias; d++) {
      if (_items[d]!.isEmpty) {
        setState(() => _dia = d);
        avisar('El día $d no tiene ejercicios.', error: true);
        return;
      }
    }
    setState(() => _guardando = true);
    final r = await intentar(() => api.post('/api/instructor/socios/${widget.usuarioId}/rutinas', {
          'nombre': _nombre.text.trim(),
          'objetivo': _objetivo,
          'indicaciones': _indicaciones.text.trim(),
          'dias': _dias,
          'ejercicios': [
            for (var d = 1; d <= _dias; d++)
              for (final it in _items[d]!)
                {
                  'dia': d,
                  'ejercicioId': it.ejercicioId,
                  'series': it.series,
                  'repeticiones': it.reps,
                  'pesoKg': it.peso,
                  'descansoSeg': it.descanso,
                  'nota': it.nota,
                },
          ],
        }));
    if (!mounted) return;
    setState(() => _guardando = false);
    if (r != null) {
      avisar(mensajeDe(r));
      context.pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: VG.fondo,
      appBar: AppBar(
        backgroundColor: VG.indigo,
        foregroundColor: Colors.white,
        title: Text(widget.base == null ? 'Nueva rutina' : 'Ajustar rutina', style: VG.titulo(size: 20, color: Colors.white)),
        actions: [
          if (_cargado)
            TextButton(
              onPressed: _guardando ? null : _guardar,
              style: TextButton.styleFrom(foregroundColor: VG.amarillo),
              child: const Text('Asignar'),
            ),
        ],
      ),
      body: !_cargado ? (_error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando()) : _cuerpo(),
    );
  }

  Widget _cuerpo() {
    final items = _items[_dia]!;
    return Form(
      key: _form,
      child: Contenido(maxAncho: 760, children: [
        Text('Para ${_socio ?? 'el socio'}. Al asignarla, su rutina anterior queda archivada.', style: VG.cuerpo(color: VG.gris)),
        separador,
        Tarjeta(
          relleno: const EdgeInsets.all(16),
          child: Column(children: [
            TextFormField(
              controller: _nombre,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'Nombre de la rutina', hintText: 'Ej.: Fuerza 3 días'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el nombre.' : null,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _objetivos.contains(_objetivo) ? _objetivo : null,
              decoration: const InputDecoration(labelText: 'Objetivo'),
              items: [for (final o in _objetivos) DropdownMenuItem(value: o, child: Text(o))],
              onChanged: (v) => setState(() => _objetivo = v),
              validator: (v) => v == null ? 'Elige el objetivo.' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _indicaciones,
              maxLength: 500,
              maxLines: 3,
              minLines: 1,
              decoration: const InputDecoration(labelText: 'Indicaciones generales (opcional)', hintText: 'Calentamiento, hidratación, técnica…'),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Text('Días por semana', style: VG.cuerpo(peso: FontWeight.w600)),
              const Spacer(),
              IconButton.outlined(
                tooltip: 'Menos días',
                onPressed: _dias > 1
                    ? () => setState(() {
                          _dias--;
                          _dia = _dia.clamp(1, _dias);
                        })
                    : null,
                icon: const Icon(Icons.remove),
              ),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text('$_dias', style: VG.cifra(size: 24))),
              IconButton.outlined(tooltip: 'Más días', onPressed: _dias < 7 ? () => setState(() => _dias++) : null, icon: const Icon(Icons.add)),
            ]),
          ]),
        ),
        separador,
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (var d = 1; d <= _dias; d++)
            ChoiceChip(
              label: Text('Día $d (${_items[d]!.length})'),
              selected: d == _dia,
              avatar: _items[d]!.isEmpty ? const Icon(Icons.warning_amber, size: 18, color: VG.amarilloTexto) : null,
              onSelected: (_) => setState(() => _dia = d),
            ),
        ]),
        separador,
        if (items.isEmpty) const Tarjeta(relleno: EdgeInsets.all(18), child: Vacio('Agrega los ejercicios de este día.')),
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                onTap: () => _editar(items[i]),
                leading: CircleAvatar(backgroundColor: VG.indigo, child: Text('${i + 1}', style: VG.cuerpo(color: Colors.white, peso: FontWeight.w800))),
                title: Text(items[i].nombre, style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                subtitle: Text('${items[i].grupo} · ${items[i].resumen}${(items[i].nota ?? '').isEmpty ? '' : '\n${items[i].nota}'}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'Subir', onPressed: i > 0 ? () => _mover(i, -1) : null, icon: const Icon(Icons.arrow_upward, size: 20)),
                  IconButton(tooltip: 'Bajar', onPressed: i < items.length - 1 ? () => _mover(i, 1) : null, icon: const Icon(Icons.arrow_downward, size: 20)),
                  IconButton(tooltip: 'Quitar', onPressed: () => setState(() => items.removeAt(i)), icon: const Icon(Icons.close, size: 20, color: VG.rojo)),
                ]),
              ),
            ),
          ),
        const SizedBox(height: 6),
        OutlinedButton.icon(onPressed: _agregar, icon: const Icon(Icons.add), label: Text('Agregar ejercicio al día $_dia')),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _guardando ? null : _guardar,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.send),
          label: const Text('Asignar rutina'),
        ),
      ]),
    );
  }
}

class _DialogoItem extends StatefulWidget {
  const _DialogoItem({required this.item, required this.nuevo});

  final _Item item;
  final bool nuevo;

  @override
  State<_DialogoItem> createState() => _DialogoItemState();
}

class _DialogoItemState extends State<_DialogoItem> {
  final _form = GlobalKey<FormState>();
  late final _series = TextEditingController(text: '${widget.item.series}');
  late final _reps = TextEditingController(text: widget.item.reps);
  late final _peso = TextEditingController(text: widget.item.peso == null ? '' : numero(widget.item.peso!));
  late final _descanso = TextEditingController(text: widget.item.descanso?.toString() ?? '');
  late final _nota = TextEditingController(text: widget.item.nota ?? '');

  void _aceptar() {
    if (!_form.currentState!.validate()) return;
    final it = widget.item;
    it.series = int.parse(_series.text.trim());
    it.reps = _reps.text.trim();
    it.peso = _peso.text.trim().isEmpty ? null : double.parse(_peso.text.trim().replaceAll(',', '.'));
    it.descanso = _descanso.text.trim().isEmpty ? null : int.parse(_descanso.text.trim());
    it.nota = _nota.text.trim().isEmpty ? null : _nota.text.trim();
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final numeros = [FilteringTextInputFormatter.digitsOnly];
    return AlertDialog(
      title: Text(widget.item.nombre),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _series,
                    keyboardType: TextInputType.number,
                    inputFormatters: numeros,
                    decoration: const InputDecoration(labelText: 'Series'),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 20 ? 'De 1 a 20.' : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _reps,
                    maxLength: 20,
                    decoration: const InputDecoration(labelText: 'Repeticiones', hintText: '12, 8-10, 30 s', counterText: ''),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio.' : null,
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: TextFormField(
                    controller: _peso,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: const InputDecoration(labelText: 'Peso', suffixText: 'kg'),
                    validator: (v) {
                      if ((v ?? '').trim().isEmpty) return null;
                      final n = double.tryParse(v!.trim().replaceAll(',', '.'));
                      return n == null || n < 0 || n > 500 ? 'De 0 a 500.' : null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _descanso,
                    keyboardType: TextInputType.number,
                    inputFormatters: numeros,
                    decoration: const InputDecoration(labelText: 'Descanso', suffixText: 's'),
                    validator: (v) {
                      if ((v ?? '').trim().isEmpty) return null;
                      final n = int.tryParse(v!.trim());
                      return n == null || n > 900 ? 'Hasta 900 s.' : null;
                    },
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              TextFormField(controller: _nota, maxLength: 200, decoration: const InputDecoration(labelText: 'Nota (opcional)', hintText: 'Técnica, tempo…')),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _aceptar, child: Text(widget.nuevo ? 'Agregar' : 'Guardar')),
      ],
    );
  }
}

/// Catálogo de ejercicios con buscador y filtro por grupo. Permite crear uno nuevo.
class _SelectorEjercicio extends StatefulWidget {
  const _SelectorEjercicio({required this.catalogo, required this.grupos, required this.alCrear});

  final List<Map<String, dynamic>> catalogo;
  final List<String> grupos;
  final ValueChanged<Map<String, dynamic>> alCrear;

  @override
  State<_SelectorEjercicio> createState() => _SelectorEjercicioState();
}

class _SelectorEjercicioState extends State<_SelectorEjercicio> {
  final _buscar = TextEditingController();
  String? _grupo;

  Future<void> _crear() async {
    final nombre = await pedirTexto(context, 'Nuevo ejercicio',
        etiqueta: 'Nombre del ejercicio', si: 'Siguiente', validar: (v) => v.trim().length < 3 ? 'Escribe el nombre.' : null);
    if (nombre == null || !mounted) return;
    final grupo = await showDialog<String>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('Grupo muscular'),
        children: [for (final g in widget.grupos) SimpleDialogOption(onPressed: () => Navigator.pop(c, g), child: Text(g))],
      ),
    );
    if (grupo == null) return;
    final r = await intentar(() => api.post('/api/instructor/ejercicios', {'nombre': nombre.trim(), 'grupoMuscular': grupo}));
    if (r is Map && mounted) {
      final nuevo = Map<String, dynamic>.from(r);
      widget.alCrear(nuevo);
      Navigator.pop(context, nuevo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _buscar.text.trim().toLowerCase();
    final lista = widget.catalogo
        .where((e) => (_grupo == null || e['grupoMuscular'] == _grupo) && (q.isEmpty || e['nombre'].toString().toLowerCase().contains(q)))
        .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .8,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            controller: _buscar,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Buscar ejercicio'),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            ChoiceChip(label: const Text('Todos'), selected: _grupo == null, onSelected: (_) => setState(() => _grupo = null)),
            for (final g in widget.grupos)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(label: Text(g), selected: _grupo == g, onSelected: (_) => setState(() => _grupo = g)),
              ),
          ]),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ListView(children: [
            for (final e in lista)
              ListTile(
                title: Text(e['nombre']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w600)),
                subtitle: Text([e['grupoMuscular'], if ((e['descripcion'] ?? '').toString().isNotEmpty) e['descripcion']].join(' · '),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(context, e),
              ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: VG.fucsia),
              title: const Text('Crear un ejercicio nuevo'),
              onTap: _crear,
            ),
          ]),
        ),
      ]),
    );
  }
}
