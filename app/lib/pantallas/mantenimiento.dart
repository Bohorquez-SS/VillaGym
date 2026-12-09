import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/archivos.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';

const _prioridades = ['alta', 'media', 'baja'];
const _estados = ['abierto', 'en_proceso', 'cerrado'];
const _areas = ['Pesas libres', 'Funcional', 'Cardio', 'Spinning', 'Yoga', 'Vestidores', 'Recepción', 'Baños', 'Otra'];

List<Map<String, dynamic>> _personalActivo(Map<String, dynamic>? cat) =>
    ((cat?['personalActivo'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

// ===================================================================== Lista

class PantallaMantenimiento extends StatefulWidget {
  const PantallaMantenimiento({super.key});

  @override
  State<PantallaMantenimiento> createState() => _PantallaMantenimientoState();
}

class _PantallaMantenimientoState extends State<PantallaMantenimiento> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  String? _estado = 'pendientes';
  String? _prioridad;

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/mantenimiento', {
        'estado': _estado,
        'prioridad': _prioridad,
        'buscar': _buscar.text,
        'pagina': pagina,
        'tamano': tamano,
      }));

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

  Future<void> _abrir(String ruta) async {
    await context.push(ruta);
    _p.recargar();
  }

  void _filtrarEstado(String? e) {
    setState(() => _estado = e);
    _p.reiniciar();
  }

  @override
  Widget build(BuildContext context) {
    return ListaPaginada(
      paginador: _p,
      titulo: 'Reportes',
      vacio: 'No hay reportes con estos filtros.',
      encabezado: [
        Cabecera('Mantenimiento', subtitulo: 'Fallas de equipos e instalaciones', acciones: [
          FilledButton.icon(onPressed: () => _abrir('/mantenimiento/nuevo'), icon: const Icon(Icons.report_problem_outlined), label: const Text('Reportar falla')),
        ]),
        ListenableBuilder(
          listenable: _p,
          builder: (_, _) {
            final r = _p.resumen ?? const {};
            return RejillaKpis(maxColumnas: 4, hijos: [
              Kpi(titulo: 'Abiertos', valor: numero(r['abiertos'] ?? 0), icono: Icons.error_outline, color: VG.amarilloTexto, alTocar: () => _filtrarEstado('abierto')),
              Kpi(titulo: 'En proceso', valor: numero(r['enProceso'] ?? 0), icono: Icons.engineering_outlined, color: VG.violeta, alTocar: () => _filtrarEstado('en_proceso')),
              Kpi(titulo: 'Alta prioridad pendientes', valor: numero(r['altaPendientes'] ?? 0), icono: Icons.priority_high, color: VG.rojo),
              Kpi(titulo: 'Cerrados', valor: numero(r['cerrados'] ?? 0), icono: Icons.check_circle_outline, color: VG.verde, alTocar: () => _filtrarEstado('cerrado')),
            ]);
          },
        ),
        separador,
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          CampoBuscar(controller: _buscar, pista: 'Código, título, área o equipo', alCambiar: (_) => _demora(_p.reiniciar)),
          for (final (v, t) in const [('pendientes', 'Pendientes'), ('abierto', 'Abiertos'), ('en_proceso', 'En proceso'), ('cerrado', 'Cerrados'), (null, 'Todos')])
            ChoiceChip(label: Text(t), selected: _estado == v, onSelected: (_) => _filtrarEstado(v)),
          SizedBox(
            width: 170,
            child: DropdownButtonFormField<String?>(
              initialValue: _prioridad,
              decoration: const InputDecoration(labelText: 'Prioridad'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas')),
                for (final p in _prioridades) DropdownMenuItem(value: p, child: Text(mayuscula(p))),
              ],
              onChanged: (v) {
                setState(() => _prioridad = v);
                _p.reiniciar();
              },
            ),
          ),
        ]),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 24, principal: 'Reporte', columnas: [(2, 'Área / equipo'), (1, 'Prioridad'), (1, 'Estado'), (2, 'Responsable'), (2, 'Fecha')]),
      fila: (context, r) => FilaLista(
        alTocar: () => _abrir('/mantenimiento/${r['id']}'),
        inicio: Icon(Icons.warning_amber_rounded, color: colorPrioridad(r['prioridad']), semanticLabel: 'Prioridad ${r['prioridad']}'),
        titulo: Text('${r['codigo']} · ${r['titulo']}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
        subtitulo: Text('Reportó ${r['reportadoPor'] ?? '—'}${aInt(r['adjuntos']) > 0 ? ' · 📎 ${r['adjuntos']}' : ''}'),
        columnas: [
          (2, Text('${r['area']}${r['equipo'] == null ? '' : ' · ${r['equipo']}'}', style: VG.cuerpo(size: 13.5))),
          (1, Align(alignment: Alignment.centerLeft, child: Etiqueta(mayuscula(r['prioridad'] ?? ''), color: colorPrioridad(r['prioridad'])))),
          (1, Align(alignment: Alignment.centerLeft, child: Etiqueta(textoEstado(r['estado']), color: colorEstado(r['estado'])))),
          (2, Text(r['responsable'] ?? 'Sin responsable', style: VG.cuerpo(size: 13.5, color: r['responsable'] == null ? VG.gris : VG.texto))),
          (2, Text(r['fechaCierre'] != null ? 'Cerrado ${fecha(r['fechaCierre'])}' : fechaHora(r['fechaReporte']), style: VG.cuerpo(size: 13, color: VG.gris))),
        ],
      ),
    );
  }
}

// ===================================================================== Nuevo reporte

class PantallaFormReporte extends ConsumerStatefulWidget {
  const PantallaFormReporte({super.key, this.sugerenciaId});

  /// Si viene de una sugerencia del buzón, el reporte queda ligado a ella.
  final int? sugerenciaId;

  @override
  ConsumerState<PantallaFormReporte> createState() => _PantallaFormReporteState();
}

class _PantallaFormReporteState extends ConsumerState<PantallaFormReporte> {
  final _form = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _descripcion = TextEditingController();
  final _equipo = TextEditingController();
  String _area = _areas.first;
  String _prioridad = 'media';
  int? _reporto, _responsable;
  final _archivos = <ArchivoLocal>[];
  bool _guardando = false;
  Map<String, dynamic>? _sugerencia;

  @override
  void initState() {
    super.initState();
    if (widget.sugerenciaId != null) _cargarSugerencia();
  }

  /// Copia el texto de la sugerencia al reporte (se puede editar antes de guardar).
  Future<void> _cargarSugerencia() async {
    final s = await intentar(() => api.getMapa('/api/sugerencias/${widget.sugerenciaId}'));
    if (s == null || !mounted) return;
    final mensaje = (s['mensaje'] ?? '').toString();
    setState(() {
      _sugerencia = s;
      _titulo.text = mensaje.length <= 80 ? mensaje : '${mensaje.substring(0, 77)}...';
      final autor = s['anonima'] == true ? 'un socio (anónima)' : '${s['socio']} (${s['codigo']})';
      _descripcion.text = '$mensaje\n\nSugerencia de $autor del ${fecha(s['fecha'])}.';
      if (s['categoria'] == 'limpieza') _area = 'Vestidores';
    });
  }

  Future<void> _agregar() async {
    final a = await elegirArchivos(varios: true, conCamara: true, context: context);
    if (a.isEmpty) return;
    if (_archivos.length + a.length > 5) {
      avisar('Puedes adjuntar hasta 5 archivos por envío.', error: true);
      return;
    }
    setState(() => _archivos.addAll(a));
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      final r = Map<String, dynamic>.from(await api.post('/api/mantenimiento', {
        'titulo': _titulo.text.trim(),
        'descripcion': _descripcion.text.trim(),
        'area': _area,
        'equipo': _equipo.text.trim(),
        'prioridad': _prioridad,
        'reportadoPor': _reporto,
        'asignadoA': _responsable,
        'sugerenciaId': ?widget.sugerenciaId,
      }) as Map);
      final id = r['id'] as int;
      var mensaje = mensajeDe(r, 'Reporte creado.');
      var error = false;
      if (_archivos.isNotEmpty) {
        try {
          await api.post('/api/mantenimiento/$id/adjuntos', FormData.fromMap({
            'archivos': [for (final a in _archivos) a.parte()],
            'descripcion': 'Evidencia inicial',
          }));
        } catch (e) {
          mensaje = '$mensaje Pero no se subieron las evidencias: ${ApiError.desde(e).mensaje}';
          error = true;
        }
      }
      avisar(mensaje, error: error);
      ref.read(avisosProvider.notifier).actualizar();
      if (mounted) context.pushReplacement('/mantenimiento/$id');
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final personal = _personalActivo(ref.watch(catalogosProvider).value);
    final itemsPersonal = [for (final p in personal) DropdownMenuItem(value: p['id'] as int, child: Text('${p['nombre']} (${p['categoria']})', overflow: TextOverflow.ellipsis))];
    return Contenido(maxAncho: 900, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => context.canPop() ? context.pop() : context.go('/mantenimiento'), icon: const Icon(Icons.arrow_back), label: const Text('Volver')),
      ),
      const Cabecera('Reportar falla'),
      if (_sugerencia != null) ...[
        Card(
          color: const Color(0xFFF1ECFF),
          child: ListTile(
            leading: const Icon(Icons.mark_email_read_outlined, color: VG.violeta),
            title: const Text('Desde el buzón de sugerencias'),
            subtitle: const Text('El reporte quedará ligado a la sugerencia y el socio verá que pasó a mantenimiento.'),
          ),
        ),
        separador,
      ],
      Form(
        key: _form,
        child: Tarjeta(
          relleno: const EdgeInsets.all(18),
          child: Column(children: [
            TextFormField(
              controller: _titulo,
              decoration: const InputDecoration(labelText: 'Título *', helperText: 'Ej.: Cinta 3 no enciende'),
              maxLength: 150,
              validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el título.' : null,
            ),
            TextFormField(
              controller: _descripcion,
              decoration: const InputDecoration(labelText: 'Descripción *'),
              maxLines: 4,
              maxLength: 1000,
              validator: (v) => (v ?? '').trim().isEmpty ? 'Describe la falla.' : null,
            ),
            FilaCampos([
              DropdownButtonFormField<String>(
                initialValue: _area,
                decoration: const InputDecoration(labelText: 'Área *'),
                items: [for (final a in _areas) DropdownMenuItem(value: a, child: Text(a))],
                onChanged: (v) => setState(() => _area = v!),
              ),
              TextFormField(controller: _equipo, decoration: const InputDecoration(labelText: 'Equipo'), maxLength: 100),
            ]),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text('Prioridad: ', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
                for (final p in _prioridades)
                  ChoiceChip(
                    label: Text(mayuscula(p)),
                    selected: _prioridad == p,
                    selectedColor: colorPrioridad(p),
                    onSelected: (_) => setState(() => _prioridad = p),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            FilaCampos([
              DropdownButtonFormField<int>(
                initialValue: _reporto,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Quién reportó *'),
                items: itemsPersonal,
                onChanged: (v) => setState(() => _reporto = v),
                validator: (v) => v == null ? 'Indica quién reportó la falla.' : null,
              ),
              DropdownButtonFormField<int?>(
                initialValue: _responsable,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Responsable'),
                items: [const DropdownMenuItem<int?>(value: null, child: Text('Sin asignar')), ...itemsPersonal],
                onChanged: (v) => setState(() => _responsable = v),
              ),
            ]),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                OutlinedButton.icon(onPressed: _archivos.length >= 5 ? null : _agregar, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Agregar evidencia')),
                for (var i = 0; i < _archivos.length; i++)
                  InputChip(
                    avatar: Icon(_archivos[i].esPdf ? Icons.picture_as_pdf : Icons.image_outlined, size: 18),
                    label: Text(_archivos[i].nombre, overflow: TextOverflow.ellipsis),
                    onDeleted: () => setState(() => _archivos.removeAt(i)),
                  ),
                Text('Fotos o PDF, hasta 5 archivos de 5 MB', style: VG.cuerpo(size: 12, color: VG.gris)),
              ]),
            ),
          ]),
        ),
      ),
      separador,
      Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
        OutlinedButton(onPressed: () => context.canPop() ? context.pop() : context.go('/mantenimiento'), child: const Text('Cancelar')),
        FilledButton.icon(onPressed: _guardando ? null : _guardar, icon: const Icon(Icons.send_outlined), label: const Text('Crear reporte')),
      ]),
    ]);
  }
}

// ===================================================================== Detalle

class PantallaFichaReporte extends ConsumerStatefulWidget {
  const PantallaFichaReporte({super.key, required this.id});

  final int id;

  @override
  ConsumerState<PantallaFichaReporte> createState() => _PantallaFichaReporteState();
}

class _PantallaFichaReporteState extends ConsumerState<PantallaFichaReporte> {
  Map<String, dynamic>? _r;
  Object? _error;
  String? _estado;
  int? _responsable;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await api.getMapa('/api/mantenimiento/${widget.id}');
      if (mounted) {
        setState(() {
          _r = r;
          _estado = r['estado'];
          _responsable = r['asignadoA'] as int?;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _actualizar() async {
    if (_estado == 'cerrado' && _r!['estado'] != 'cerrado') {
      if (!await confirmar(context, 'Cerrar reporte', 'Se registrará la fecha de cierre de ${_r!['codigo']}.', si: 'Cerrar reporte')) return;
    }
    setState(() => _guardando = true);
    final r = await intentar(() => api.put('/api/mantenimiento/${widget.id}', {'estado': _estado, 'asignadoA': _responsable}));
    if (r != null) {
      avisar(mensajeDe(r, 'Reporte actualizado.'));
      await _cargar();
    }
    if (mounted) setState(() => _guardando = false);
  }

  Future<void> _adjuntar() async {
    final a = await elegirArchivos(varios: true, conCamara: true, context: context);
    if (a.isEmpty || !mounted) return;
    if (a.length > 5) {
      avisar('Puedes adjuntar hasta 5 archivos por envío.', error: true);
      return;
    }
    final desc = await pedirTexto(context, 'Describir evidencia', etiqueta: 'Descripción (opcional)', validar: (_) => null, si: 'Subir');
    if (desc == null) return;
    final r = await intentar(() => api.post('/api/mantenimiento/${widget.id}/adjuntos', FormData.fromMap({
          'archivos': [for (final x in a) x.parte()],
          'descripcion': desc,
        })));
    if (r != null) {
      avisar(mensajeDe(r, 'Evidencias agregadas.'));
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final personal = _personalActivo(ref.watch(catalogosProvider).value);
    if (_responsable != null && !personal.any((p) => p['id'] == _responsable)) {
      personal.add({'id': _responsable, 'nombre': r['responsableNombre'] ?? 'Responsable actual', 'categoria': 'inactivo'});
    }
    final adjuntos = ((r['adjuntos'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final cambio = _estado != r['estado'] || _responsable != r['asignadoA'];

    return Contenido(maxAncho: 1100, alRefrescar: _cargar, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => context.canPop() ? context.pop() : context.go('/mantenimiento'), icon: const Icon(Icons.arrow_back), label: const Text('Mantenimiento')),
      ),
      Cabecera('${r['codigo']} · ${r['titulo']}', acciones: [
        Etiqueta('Prioridad ${r['prioridad']}', color: colorPrioridad(r['prioridad'])),
        Etiqueta(textoEstado(r['estado']), color: colorEstado(r['estado'])),
      ]),
      DosColumnas(
        flexIzq: 3,
        flexDer: 2,
        izquierda: Tarjeta(
          titulo: 'Detalle',
          relleno: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(r['descripcion'] ?? '', style: VG.cuerpo(size: 15)),
            const Divider(height: 24),
            Dato('Área', r['area']),
            Dato('Equipo', r['equipo']),
            Dato('Reportó', r['reportadoPorNombre']),
            Dato('Fecha de reporte', fechaHora(r['fechaReporte'])),
            Dato('Responsable', r['responsableNombre'] ?? 'Sin asignar'),
            Dato('Fecha de cierre', r['fechaCierre'] == null ? null : fechaHora(r['fechaCierre'])),
          ]),
        ),
        derecha: Tarjeta(
          titulo: 'Seguimiento',
          relleno: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in _estados) ChoiceChip(label: Text(textoEstado(e)), selected: _estado == e, onSelected: (_) => setState(() => _estado = e)),
            ]),
            const SizedBox(height: 14),
            DropdownButtonFormField<int?>(
              initialValue: _responsable,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Responsable'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Sin asignar')),
                for (final p in personal) DropdownMenuItem(value: p['id'] as int, child: Text('${p['nombre']} (${p['categoria']})', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _responsable = v),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(onPressed: cambio && !_guardando ? _actualizar : null, icon: const Icon(Icons.save_outlined), label: const Text('Guardar cambios')),
          ]),
        ),
      ),
      separador,
      Tarjeta(
        titulo: 'Evidencias (${adjuntos.length})',
        icono: Icons.attach_file,
        accion: TextButton.icon(onPressed: _adjuntar, icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Agregar')),
        relleno: const EdgeInsets.all(16),
        child: adjuntos.isEmpty
            ? const Vacio('Sin evidencias.')
            : Wrap(spacing: 12, runSpacing: 12, children: [
                for (final a in adjuntos)
                  SizedBox(
                    width: 130,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Miniatura(id: a['archivoId'] as int, nombre: a['nombreOriginal'] ?? '', esPdf: (a['tipoMime'] ?? '').toString().contains('pdf'), tamano: 130),
                      const SizedBox(height: 4),
                      Text(a['descripcion'] ?? a['nombreOriginal'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: VG.cuerpo(size: 12)),
                      Text(fecha(a['fechaSubida']), style: VG.cuerpo(size: 11, color: VG.gris)),
                    ]),
                  ),
              ]),
      ),
    ]);
  }
}
