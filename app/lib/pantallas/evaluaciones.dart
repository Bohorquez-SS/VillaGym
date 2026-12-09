import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';

List<Map<String, dynamic>> _lista(Object? v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

/// Evaluaciones del personal (solo administración).
class PantallaEvaluaciones extends ConsumerStatefulWidget {
  const PantallaEvaluaciones({super.key});

  @override
  ConsumerState<PantallaEvaluaciones> createState() => _PantallaEvaluacionesState();
}

class _PantallaEvaluacionesState extends ConsumerState<PantallaEvaluaciones> {
  int? _personal, _aspecto;

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/evaluaciones', {
        'personalId': _personal,
        'aspectoId': _aspecto,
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cat = ref.watch(catalogosProvider).value;
    final personal = _lista(cat?['personalActivo']);
    final aspectos = _lista(cat?['aspectos']);
    return ListaPaginada(
      paginador: _p,
      titulo: 'Evaluaciones',
      vacio: 'No hay evaluaciones con estos filtros.',
      encabezado: [
        Cabecera('Evaluaciones', subtitulo: 'Calificación del equipo de 1 a 5', acciones: [
          FilledButton.icon(
            onPressed: () async {
              await context.push('/evaluaciones/nueva${_personal == null ? '' : '?personal=$_personal'}');
              _p.recargar();
            },
            icon: const Icon(Icons.star_outline),
            label: const Text('Nueva evaluación'),
          ),
        ]),
        Wrap(spacing: 10, runSpacing: 10, children: [
          SizedBox(
            width: 280,
            child: DropdownButtonFormField<int?>(
              initialValue: _personal,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Empleado'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todos')),
                for (final p in personal) DropdownMenuItem(value: p['id'] as int, child: Text(p['nombre'] ?? '', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) {
                setState(() => _personal = v);
                _p.reiniciar();
              },
            ),
          ),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<int?>(
              initialValue: _aspecto,
              decoration: const InputDecoration(labelText: 'Aspecto'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todos')),
                for (final a in aspectos) DropdownMenuItem(value: a['id'] as int, child: Text(a['nombre'] ?? '')),
              ],
              onChanged: (v) {
                setState(() => _aspecto = v);
                _p.reiniciar();
              },
            ),
          ),
        ]),
        separador,
        ListenableBuilder(listenable: _p, builder: (_, _) => _resumen()),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 40, principal: 'Empleado', columnas: [(2, 'Aspecto'), (2, 'Puntuación'), (4, 'Comentario'), (2, 'Evaluó')]),
      fila: (context, e) => FilaLista(
        alTocar: () => context.push('/personal/${e['personalId']}'),
        inicio: Foto(archivoId: e['fotoId'] as int?, nombre: e['empleado'] ?? '', tamano: 40),
        titulo: Text(e['empleado'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
        subtitulo: Text(fecha(e['fecha'])),
        columnas: [
          (2, Text(e['aspecto'] ?? '', style: VG.cuerpo(size: 13.5, peso: FontWeight.w600))),
          (2, Estrellas(aDouble(e['puntuacion']))),
          (4, Text(e['comentario'] ?? '', style: VG.cuerpo(size: 13.5))),
          (2, Text(e['evaluador'] ?? '', style: VG.cuerpo(size: 12.5, color: VG.gris))),
        ],
      ),
    );
  }

  Widget _resumen() {
    final r = _p.resumen;
    if (r == null) return const SizedBox.shrink();
    final empleados = _lista(r['porEmpleado']);
    final aspectos = _lista(r['porAspecto']);
    return Column(children: [
      RejillaKpis(maxColumnas: 2, hijos: [
        Kpi(titulo: 'Evaluaciones', valor: numero(r['total'] ?? 0), icono: Icons.fact_check_outlined, color: VG.violeta),
        Kpi(
          titulo: 'Promedio',
          valor: r['promedio'] == null ? '—' : numero(aDouble(r['promedio']), decimales: 1),
          icono: Icons.star_outline,
          color: VG.amarilloTexto,
          sub: Estrellas(aDouble(r['promedio']), tamano: 14),
        ),
      ]),
      separador,
      DosColumnas(
        flexIzq: 1,
        flexDer: 1,
        izquierda: Tarjeta(
          titulo: 'Promedio por empleado',
          icono: Icons.leaderboard_outlined,
          child: empleados.isEmpty
              ? const Vacio('Sin datos.')
              : Column(children: [
                  for (final e in empleados)
                    ListTile(
                      dense: true,
                      leading: Foto(archivoId: e['fotoId'] as int?, nombre: e['empleado'] ?? '', tamano: 34),
                      title: Text(e['empleado'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                      subtitle: Text('${e['categoria']} · ${plural(aInt(e['cantidad']), 'evaluación', 'evaluaciones')}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        Estrellas(aDouble(e['promedio']), tamano: 14),
                        const SizedBox(width: 6),
                        Text(numero(aDouble(e['promedio']), decimales: 1), style: VG.cuerpo(peso: FontWeight.w800)),
                      ]),
                      onTap: () => context.push('/personal/${e['personalId']}'),
                    ),
                ]),
        ),
        derecha: Tarjeta(
          titulo: 'Promedio por aspecto',
          icono: Icons.tune,
          relleno: const EdgeInsets.all(16),
          child: aspectos.isEmpty
              ? const Vacio('Sin datos.')
              : Column(children: [
                  for (final a in aspectos)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(children: [
                        Expanded(child: Text('${a['aspecto']} (${a['cantidad']})', style: VG.cuerpo(peso: FontWeight.w600))),
                        Estrellas(aDouble(a['promedio']), tamano: 14),
                        const SizedBox(width: 6),
                        Text(numero(aDouble(a['promedio']), decimales: 1), style: VG.cuerpo(peso: FontWeight.w800)),
                      ]),
                    ),
                ]),
        ),
      ),
    ]);
  }
}

/// Nueva evaluación: puntuación con estrellas, comentario obligatorio, aspecto y fecha.
class PantallaFormEvaluacion extends ConsumerStatefulWidget {
  const PantallaFormEvaluacion({super.key, this.personalId});

  final int? personalId;

  @override
  ConsumerState<PantallaFormEvaluacion> createState() => _PantallaFormEvaluacionState();
}

class _PantallaFormEvaluacionState extends ConsumerState<PantallaFormEvaluacion> {
  final _form = GlobalKey<FormState>();
  late int? _personal = widget.personalId;
  int? _aspecto;
  int _puntuacion = 0;
  final _comentario = TextEditingController();
  DateTime _fecha = DateTime.now();
  bool _guardando = false;

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    if (_puntuacion == 0) {
      avisar('Elige la puntuación (1 a 5 estrellas).', error: true);
      return;
    }
    setState(() => _guardando = true);
    final r = await intentar(() => api.post('/api/evaluaciones', {
          'personalId': _personal,
          'aspectoId': _aspecto,
          'puntuacion': _puntuacion,
          'comentario': _comentario.text.trim(),
          'fecha': isoFecha(_fecha),
        }));
    if (!mounted) return;
    if (r != null) {
      avisar(mensajeDe(r, 'Evaluación registrada.'));
      context.canPop() ? context.pop(true) : context.go('/evaluaciones');
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = ref.watch(catalogosProvider).value;
    final personal = _lista(cat?['personalActivo']);
    final aspectos = _lista(cat?['aspectos']);
    const textos = ['', 'Muy malo', 'Malo', 'Regular', 'Bueno', 'Excelente'];
    return Contenido(maxAncho: 760, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => context.canPop() ? context.pop() : context.go('/evaluaciones'), icon: const Icon(Icons.arrow_back), label: const Text('Volver')),
      ),
      const Cabecera('Nueva evaluación'),
      Form(
        key: _form,
        child: Tarjeta(
          relleno: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DropdownButtonFormField<int>(
              initialValue: personal.any((p) => p['id'] == _personal) ? _personal : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Empleado *'),
              items: [for (final p in personal) DropdownMenuItem(value: p['id'] as int, child: Text('${p['nombre']} (${p['categoria']})', overflow: TextOverflow.ellipsis))],
              onChanged: (v) => setState(() => _personal = v),
              validator: (v) => v == null ? 'Elige el empleado.' : null,
            ),
            const SizedBox(height: 14),
            FilaCampos([
              DropdownButtonFormField<int>(
                initialValue: _aspecto,
                decoration: const InputDecoration(labelText: 'Aspecto *'),
                items: [for (final a in aspectos) DropdownMenuItem(value: a['id'] as int, child: Text(a['nombre'] ?? ''))],
                onChanged: (v) => setState(() => _aspecto = v),
                validator: (v) => v == null ? 'Elige el aspecto.' : null,
              ),
              CampoFecha(etiqueta: 'Fecha *', valor: _fecha, hasta: DateTime.now(), alCambiar: (d) => setState(() => _fecha = d ?? _fecha)),
            ]),
            const SizedBox(height: 10),
            Text('Puntuación *', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
            Row(children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  tooltip: '$i ${i == 1 ? 'estrella' : 'estrellas'}: ${textos[i]}',
                  iconSize: 38,
                  onPressed: () => setState(() => _puntuacion = i),
                  icon: Icon(i <= _puntuacion ? Icons.star_rounded : Icons.star_outline_rounded, color: VG.amarilloTexto),
                ),
              const SizedBox(width: 8),
              Text(_puntuacion == 0 ? 'Elige de 1 a 5' : textos[_puntuacion], style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
            ]),
            const SizedBox(height: 10),
            TextFormField(
              controller: _comentario,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(labelText: 'Comentario *', alignLabelWithHint: true),
              validator: (v) => (v ?? '').trim().isEmpty ? 'El comentario es obligatorio.' : null,
            ),
          ]),
        ),
      ),
      separador,
      Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
        OutlinedButton(onPressed: () => context.canPop() ? context.pop() : context.go('/evaluaciones'), child: const Text('Cancelar')),
        FilledButton.icon(onPressed: _guardando ? null : _guardar, icon: const Icon(Icons.save_outlined), label: const Text('Guardar evaluación')),
      ]),
    ]);
  }
}
