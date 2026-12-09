import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';
import 'socio/opinion_socio.dart' show iconoCategoria, textoCategoria, categoriasSugerencia;

// Opinión de los socios (solo administrador): buzón de sugerencias y calificaciones
// de los coaches. Es aparte de «Evaluaciones», que es la evaluación interna.

Color colorSugerencia(Object? estado) => switch (estado) {
      'nueva' => VG.fucsia,
      'leida' => VG.violeta,
      _ => VG.aquaOscuro,
    };

String textoSugerencia(Object? estado) => switch (estado) {
      'nueva' => 'Nueva',
      'leida' => 'Leída',
      'respondida' => 'Respondida',
      _ => '$estado',
    };

/// Botones para pasar del buzón a las calificaciones de los coaches.
class _Secciones extends StatelessWidget {
  const _Secciones(this.actual);

  final String actual;

  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: '/opinion', icon: Icon(Icons.mark_email_unread_outlined), label: Text('Buzón')),
          ButtonSegment(value: '/opinion/coaches', icon: Icon(Icons.star_outline), label: Text('Coaches')),
        ],
        selected: {actual},
        onSelectionChanged: (v) => context.go(v.first),
      );
}

// ===================================================================== Buzón

class PantallaBuzon extends StatefulWidget {
  const PantallaBuzon({super.key});

  @override
  State<PantallaBuzon> createState() => _PantallaBuzonState();
}

class _PantallaBuzonState extends State<PantallaBuzon> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  String? _estado = 'pendientes';
  String? _categoria;

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/sugerencias', {
        'estado': _estado,
        'categoria': _categoria,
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
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _abrir(int id) async {
    await context.push('/opinion/$id');
    _p.recargar();
  }

  void _filtrar(String? e) {
    setState(() => _estado = e);
    _p.reiniciar();
  }

  @override
  Widget build(BuildContext context) {
    return ListaPaginada(
      paginador: _p,
      titulo: 'Sugerencias',
      vacio: 'No hay sugerencias con estos filtros.',
      encabezado: [
        const Cabecera('Opinión de socios',
            subtitulo: 'Lo que los socios envían desde la app. Las anónimas no muestran quién las escribió.',
            acciones: [_Secciones('/opinion')]),
        ListenableBuilder(
          listenable: _p,
          builder: (_, _) {
            final r = _p.resumen ?? const {};
            return RejillaKpis(maxColumnas: 4, hijos: [
              Kpi(titulo: 'Nuevas', valor: numero(r['nuevas'] ?? 0), icono: Icons.fiber_new_outlined, color: VG.fucsia, alTocar: () => _filtrar('nueva')),
              Kpi(titulo: 'Leídas sin responder', valor: numero(r['leidas'] ?? 0), icono: Icons.drafts_outlined, color: VG.violeta, alTocar: () => _filtrar('leida')),
              Kpi(titulo: 'Respondidas', valor: numero(r['respondidas'] ?? 0), icono: Icons.reply, color: VG.aquaOscuro, alTocar: () => _filtrar('respondida')),
              Kpi(titulo: 'Este mes', valor: numero(r['esteMes'] ?? 0), icono: Icons.calendar_month_outlined, color: VG.amarilloTexto, alTocar: () => _filtrar(null)),
            ]);
          },
        ),
        separador,
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          CampoBuscar(controller: _buscar, pista: 'Texto o socio', alCambiar: (_) => _demora(_p.reiniciar)),
          for (final (v, t) in const [('pendientes', 'Sin responder'), ('nueva', 'Nuevas'), ('respondida', 'Respondidas'), (null, 'Todas')])
            ChoiceChip(label: Text(t), selected: _estado == v, onSelected: (_) => _filtrar(v)),
          SizedBox(
            width: 190,
            child: DropdownButtonFormField<String?>(
              initialValue: _categoria,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas')),
                for (final MapEntry(key: k, value: (nombre, _)) in categoriasSugerencia.entries) DropdownMenuItem(value: k, child: Text(nombre)),
              ],
              onChanged: (v) {
                setState(() => _categoria = v);
                _p.reiniciar();
              },
            ),
          ),
        ]),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 24, principal: 'Sugerencia', columnas: [(2, 'Socio'), (1, 'Estado'), (2, 'Fecha')]),
      fila: (context, s) => FilaLista(
        alTocar: () => _abrir(s['id'] as int),
        inicio: Icon(iconoCategoria(s['categoria']), color: colorSugerencia(s['estado']), semanticLabel: textoCategoria(s['categoria'])),
        titulo: Text(s['mensaje'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
            style: VG.cuerpo(peso: s['estado'] == 'nueva' ? FontWeight.w800 : FontWeight.w600, color: VG.indigo, size: 14.5)),
        subtitulo: Text([textoCategoria(s['categoria']), if (s['reporteCodigo'] != null) 'Reporte ${s['reporteCodigo']}'].join(' · ')),
        columnas: [
          (2, s['anonima'] == true
              ? Row(children: [
                  const Icon(Icons.visibility_off_outlined, size: 16, color: VG.gris),
                  const SizedBox(width: 4),
                  Text('Anónima', style: VG.cuerpo(size: 13.5, color: VG.gris)),
                ])
              : Text('${s['socio']} (${s['codigo']})', style: VG.cuerpo(size: 13.5))),
          (1, Align(alignment: Alignment.centerLeft, child: Etiqueta(textoSugerencia(s['estado']), color: colorSugerencia(s['estado'])))),
          (2, Text(haceCuanto(s['fecha']), style: VG.cuerpo(size: 13, color: VG.gris))),
        ],
      ),
    );
  }
}

// ===================================================================== Detalle

class PantallaSugerencia extends ConsumerStatefulWidget {
  const PantallaSugerencia({super.key, required this.id});

  final int id;

  @override
  ConsumerState<PantallaSugerencia> createState() => _PantallaSugerenciaState();
}

class _PantallaSugerenciaState extends ConsumerState<PantallaSugerencia> {
  Map<String, dynamic>? _s;
  Object? _error;
  final _respuesta = TextEditingController();
  bool _enviando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _respuesta.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final s = await api.getMapa('/api/sugerencias/${widget.id}');
      if (!mounted) return;
      setState(() {
        _s = s;
        _error = null;
        _respuesta.text = s['respuesta']?.toString() ?? '';
      });
      ref.read(avisosProvider.notifier).actualizar();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _responder() async {
    final texto = _respuesta.text.trim();
    if (texto.length < 2) {
      avisar('Escribe la respuesta.', error: true);
      return;
    }
    setState(() => _enviando = true);
    final r = await intentar(() => api.post('/api/sugerencias/${widget.id}/responder', {'respuesta': texto}));
    if (!mounted) return;
    setState(() => _enviando = false);
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _aMantenimiento() async {
    await context.push('/mantenimiento/nuevo?sugerencia=${widget.id}');
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final respondida = s['estado'] == 'respondida';

    return Contenido(maxAncho: 860, alRefrescar: _cargar, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => context.canPop() ? context.pop() : context.go('/opinion'),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Buzón'),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 6, children: [
              Etiqueta(textoCategoria(s['categoria']), color: VG.indigo3, icono: iconoCategoria(s['categoria'])),
              Etiqueta(textoSugerencia(s['estado']), color: colorSugerencia(s['estado'])),
              if (s['anonima'] == true) const Etiqueta('Anónima', color: VG.gris, icono: Icons.visibility_off_outlined),
            ]),
            const SizedBox(height: 14),
            Text(s['mensaje']?.toString() ?? '', style: VG.cuerpo(size: 17, color: VG.indigo, peso: FontWeight.w600)),
            const SizedBox(height: 14),
            if (s['anonima'] == true)
              Text('Enviada de forma anónima el ${fechaHora(s['fecha'])}. La respuesta le llega igual a su app.',
                  style: VG.cuerpo(size: 13, color: VG.gris))
            else
              InkWell(
                onTap: () => context.push('/usuarios/${s['usuarioId']}'),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Foto(archivoId: s['fotoId'] as int?, nombre: s['socio']?.toString() ?? '', tamano: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text('${s['socio']} (${s['codigo']}) · ${fechaHora(s['fecha'])}',
                          style: VG.cuerpo(size: 13.5, peso: FontWeight.w600)),
                    ),
                    const Icon(Icons.chevron_right, color: VG.gris),
                  ]),
                ),
              ),
          ]),
        ),
      ),
      separador,
      DosColumnas(
        flexIzq: 3,
        flexDer: 2,
        izquierda: Tarjeta(
          titulo: respondida ? 'Respuesta enviada' : 'Responder',
          icono: Icons.reply,
          relleno: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (respondida)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text('Respondió ${s['respondidaPor'] ?? '—'} el ${fechaHora(s['fechaRespuesta'])}. Puedes corregirla.',
                    style: VG.cuerpo(size: 13, color: VG.gris)),
              ),
            TextField(
              controller: _respuesta,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Respuesta para el socio', hintText: 'Agradece y cuenta qué se hará.'),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _enviando ? null : _responder,
                icon: const Icon(Icons.send),
                label: Text(respondida ? 'Actualizar respuesta' : 'Enviar respuesta'),
              ),
            ),
          ]),
        ),
        derecha: Tarjeta(
          titulo: 'Mantenimiento',
          icono: Icons.build_outlined,
          relleno: const EdgeInsets.all(16),
          child: s['reporteId'] == null
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Si la sugerencia es una falla de equipo o instalación, conviértela en un reporte de mantenimiento.',
                      style: VG.cuerpo(size: 13.5, color: VG.gris)),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(onPressed: _aMantenimiento, icon: const Icon(Icons.report_problem_outlined), label: const Text('Crear reporte')),
                ])
              : ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.build_circle_outlined, color: VG.amarilloTexto),
                  title: Text('Reporte ${s['reporteCodigo']}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                  subtitle: Text(textoEstado(s['reporteEstado'])),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/mantenimiento/${s['reporteId']}'),
                ),
        ),
      ),
    ]);
  }
}

// ===================================================================== Coaches

class PantallaCalificacionesCoach extends StatefulWidget {
  const PantallaCalificacionesCoach({super.key});

  @override
  State<PantallaCalificacionesCoach> createState() => _PantallaCalificacionesCoachState();
}

class _PantallaCalificacionesCoachState extends State<PantallaCalificacionesCoach> {
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final d = await api.getMapa('/api/calificaciones-coach', {'mes': isoMes(_mes)});
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _mover(int meses) {
    setState(() {
      _mes = DateTime(_mes.year, _mes.month + meses);
      _d = null;
    });
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final hoy = DateTime.now();
    final esActual = _mes.year == hoy.year && _mes.month == hoy.month;
    final coaches = [for (final c in (d?['coaches'] as List? ?? [])) Map<String, dynamic>.from(c as Map)];
    final califs = [for (final c in (d?['calificaciones'] as List? ?? [])) Map<String, dynamic>.from(c as Map)];

    return Contenido(alRefrescar: _cargar, children: [
      const Cabecera('Opinión de socios',
          subtitulo: 'Calificación que dan los socios a sus coaches (1 a 5). El coach la ve sin nombres; aquí se ve quién calificó.',
          acciones: [_Secciones('/opinion/coaches')]),
      Row(children: [
        IconButton(tooltip: 'Mes anterior', onPressed: () => _mover(-1), icon: const Icon(Icons.chevron_left)),
        Text(mayuscula(nombreMes(isoMes(_mes))), style: VG.titulo(size: 20)),
        IconButton(tooltip: 'Mes siguiente', onPressed: esActual ? null : () => _mover(1), icon: const Icon(Icons.chevron_right)),
        const Spacer(),
        if (d != null && d['promedio'] != null) ...[
          Estrellas(aDouble(d['promedio']), tamano: 18),
          const SizedBox(width: 6),
          Text('${numero(aDouble(d['promedio']), decimales: 1)} · ${plural(aInt(d['cantidad']), 'calificación', 'calificaciones')}',
              style: VG.cuerpo(peso: FontWeight.w700)),
        ],
      ]),
      separador,
      if (d == null)
        _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando()
      else ...[
        Tarjeta(
          titulo: 'Coaches',
          icono: Icons.leaderboard_outlined,
          child: coaches.isEmpty
              ? const Vacio('Nadie calificó a los coaches este mes ni el anterior.', icono: Icons.star_border)
              : Column(children: [for (final c in coaches) _FilaCoach(c: c)]),
        ),
        separador,
        Tarjeta(
          titulo: 'Calificaciones del mes',
          icono: Icons.reviews_outlined,
          child: califs.isEmpty
              ? const Vacio('Sin calificaciones en este mes.')
              : Column(children: [
                  for (final c in califs)
                    ListTile(
                      leading: CircleAvatar(
                        backgroundColor: aInt(c['puntuacion']) <= 2 ? const Color(0xFFFDE2E2) : const Color(0xFFFFF4D6),
                        child: Text('${c['puntuacion']}', style: VG.cuerpo(peso: FontWeight.w800, color: aInt(c['puntuacion']) <= 2 ? VG.rojo : VG.amarilloTexto)),
                      ),
                      title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text('${c['coach']}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                        Estrellas(aDouble(c['puntuacion']), tamano: 14),
                      ]),
                      subtitle: Text([
                        if ((c['comentario'] ?? '').toString().isNotEmpty) '«${c['comentario']}»',
                        '${c['socio']} (${c['codigo']}) · ${fechaHora(c['fecha'])}',
                      ].join('\n')),
                      isThreeLine: (c['comentario'] ?? '').toString().isNotEmpty,
                      onTap: () => context.push('/personal/${c['personalId']}'),
                    ),
                ]),
        ),
      ],
    ]);
  }
}

class _FilaCoach extends StatelessWidget {
  const _FilaCoach({required this.c});

  final Map<String, dynamic> c;

  @override
  Widget build(BuildContext context) {
    Widget dato(String titulo, Object? promedio, [int? cantidad]) => SizedBox(
          width: 118,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: VG.cuerpo(size: 12, color: VG.gris)),
            Row(children: [
              Text(promedio == null ? '—' : numero(aDouble(promedio), decimales: 1), style: VG.cifra(size: 20)),
              if (cantidad != null && cantidad > 0) Text('  ($cantidad)', style: VG.cuerpo(size: 12, color: VG.gris)),
            ]),
          ]),
        );

    final actual = c['promedio'] == null ? null : aDouble(c['promedio']);
    final previo = c['promedioAnterior'] == null ? null : aDouble(c['promedioAnterior']);
    final diferencia = actual != null && previo != null ? actual - previo : null;

    return InkWell(
      onTap: () => context.push('/personal/${c['id']}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(spacing: 16, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 250,
            child: Row(children: [
              Foto(archivoId: c['fotoId'] as int?, nombre: c['nombre']?.toString() ?? '', tamano: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c['nombre']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo)),
                  Row(children: [
                    Estrellas(actual ?? previo, tamano: 14),
                    if (diferencia != null && diferencia.abs() >= 0.05) ...[
                      const SizedBox(width: 6),
                      Icon(diferencia > 0 ? Icons.trending_up : Icons.trending_down, size: 16, color: diferencia > 0 ? VG.verde : VG.rojo),
                    ],
                  ]),
                ]),
              ),
            ]),
          ),
          dato('Socios este mes', c['promedio'], aInt(c['cantidad'])),
          dato('Mes anterior', c['promedioAnterior'], aInt(c['cantidadAnterior'])),
          dato('Histórico socios', c['promedioTotal'], aInt(c['total'])),
          dato('Evaluación interna', c['promedioInterno']),
        ]),
      ),
    );
  }
}
