import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import 'estado_socio.dart';

/// Nombre visible de cada categoría del buzón (igual que la API).
const categoriasSugerencia = {
  'instalaciones': ('Instalaciones', Icons.apartment_outlined),
  'maquinas': ('Máquinas', Icons.fitness_center),
  'limpieza': ('Limpieza', Icons.cleaning_services_outlined),
  'horarios': ('Horarios', Icons.schedule),
  'atencion': ('Atención', Icons.support_agent),
  'coaches': ('Coaches', Icons.sports),
  'otro': ('Otro', Icons.chat_bubble_outline),
};

String textoCategoria(Object? c) => categoriasSugerencia[c]?.$1 ?? '$c';
IconData iconoCategoria(Object? c) => categoriasSugerencia[c]?.$2 ?? Icons.chat_bubble_outline;

/// «Tu opinión»: calificar a los coaches (app completa) y el buzón de sugerencias (siempre).
class PantallaOpinionSocio extends ConsumerWidget {
  const PantallaOpinionSocio({super.key, this.pestana = 0});

  final int pestana;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      initialIndex: pestana.clamp(0, 1),
      child: Scaffold(
        backgroundColor: VG.fondo,
        appBar: AppBar(
          backgroundColor: VG.indigo,
          foregroundColor: Colors.white,
          leading: IconButton(
            tooltip: 'Volver',
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.canPop() ? context.pop() : context.go('/socio'),
          ),
          title: Text('Tu opinión', style: VG.titulo(size: 22, color: Colors.white)),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: VG.fucsia,
            tabs: [
              Tab(icon: Icon(Icons.star_outline), text: 'Mis coaches'),
              Tab(icon: Icon(Icons.mark_email_unread_outlined), text: 'Sugerencias'),
            ],
          ),
        ),
        body: const TabBarView(children: [_Coaches(), _Buzon()]),
      ),
    );
  }
}

// ======================================================================
//  Calificar a los coaches
// ======================================================================

class _Coaches extends ConsumerStatefulWidget {
  const _Coaches();

  @override
  ConsumerState<_Coaches> createState() => _CoachesState();
}

class _CoachesState extends ConsumerState<_Coaches> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final d = await api.getMapa('/api/socio/coaches');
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

  Future<void> _calificar(Map<String, dynamic> c) async {
    final actual = c['esteMes'] == null ? null : Map<String, dynamic>.from(c['esteMes'] as Map);
    final r = await showModalBottomSheet<(int, String)>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _HojaCalificar(
        coach: c['nombreCompleto']?.toString() ?? '',
        puntuacion: actual == null ? 0 : aInt(actual['puntuacion']),
        comentario: actual?['comentario']?.toString() ?? '',
      ),
    );
    if (r == null) return;
    final res = await intentar(() => api.put('/api/socio/coaches/${c['id']}/calificacion', {'puntuacion': r.$1, 'comentario': r.$2}));
    if (res != null) {
      avisar(mensajeDe(res));
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && esRestringido(_error!)) {
      return const Vacio('Calificar a tus coaches vuelve cuando renueves tu plan.\nEl buzón de sugerencias sigue abierto.', icono: Icons.lock_outline);
    }
    final d = _d;
    if (d == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final coaches = [for (final c in (d['coaches'] as List? ?? [])) Map<String, dynamic>.from(c as Map)];
    final mes = nombreMes(d['periodo']);

    return Contenido(maxAncho: 640, alRefrescar: _cargar, children: [
      Card(
        color: const Color(0xFFF1ECFF),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const Icon(Icons.visibility_off_outlined, color: VG.violeta),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Tu calificación es anónima para el coach: solo el administrador sabe quién la dio. '
                  'Puedes calificar a cada coach una vez por mes y corregirla durante $mes.',
                  style: VG.cuerpo(size: 13)),
            ),
          ]),
        ),
      ),
      separador,
      if (coaches.isEmpty)
        const Card(child: Vacio('Aquí aparecerán los coaches que te asignen una rutina o te midan.', icono: Icons.sports))
      else
        for (final c in coaches) ...[_TarjetaCoach(c: c, alCalificar: () => _calificar(c)), const SizedBox(height: 10)],
    ]);
  }
}

class _TarjetaCoach extends StatelessWidget {
  const _TarjetaCoach({required this.c, required this.alCalificar});

  final Map<String, dynamic> c;
  final VoidCallback alCalificar;

  @override
  Widget build(BuildContext context) {
    final mes = c['esteMes'] == null ? null : Map<String, dynamic>.from(c['esteMes'] as Map);
    final anterior = c['anterior'] == null ? null : Map<String, dynamic>.from(c['anterior'] as Map);
    final rutina = c['rutina'] == null ? null : Map<String, dynamic>.from(c['rutina'] as Map);
    final motivo = [
      if (rutina != null) '${rutina['activa'] == true ? 'Tu rutina' : 'Rutina'} «${rutina['nombre']}»',
      if (c['ultimaMedicion'] != null) 'te midió el ${fecha(c['ultimaMedicion'])}',
    ].join(' · ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Foto(nombre: c['nombreCompleto']?.toString() ?? '', tamano: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c['nombreCompleto']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo, size: 16)),
                Text(motivo.isEmpty ? (c['categoria']?.toString() ?? '') : mayuscula(motivo), style: VG.cuerpo(size: 12.5, color: VG.gris)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          if (mes != null) ...[
            Row(children: [
              Estrellas(aDouble(mes['puntuacion']), tamano: 22),
              const SizedBox(width: 8),
              Text('Este mes', style: VG.cuerpo(size: 12.5, color: VG.gris)),
            ]),
            if ((mes['comentario'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text('«${mes['comentario']}»', style: VG.cuerpo(size: 13.5)),
            ],
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: alCalificar, icon: const Icon(Icons.edit_outlined), label: const Text('Cambiar mi calificación')),
          ] else ...[
            if (anterior != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Estrellas(aDouble(anterior['puntuacion']), tamano: 15),
                  const SizedBox(width: 6),
                  Text('en ${nombreMes(anterior['periodo'])}', style: VG.cuerpo(size: 12.5, color: VG.gris)),
                ]),
              ),
            FilledButton.icon(onPressed: alCalificar, icon: const Icon(Icons.star), label: const Text('Calificar este mes')),
          ],
        ]),
      ),
    );
  }
}

/// Estrellas grandes y comentario opcional. Devuelve (puntuación, comentario).
class _HojaCalificar extends StatefulWidget {
  const _HojaCalificar({required this.coach, required this.puntuacion, required this.comentario});

  final String coach;
  final int puntuacion;
  final String comentario;

  @override
  State<_HojaCalificar> createState() => _HojaCalificarState();
}

class _HojaCalificarState extends State<_HojaCalificar> {
  late int _p = widget.puntuacion;
  late final _comentario = TextEditingController(text: widget.comentario);

  static const _textos = ['', 'Muy mala', 'Mala', 'Regular', 'Buena', '¡Excelente!'];

  @override
  void dispose() {
    _comentario.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('¿Cómo te fue con ${widget.coach.split(' ').first}?', style: VG.titulo(size: 22)),
        const SizedBox(height: 4),
        Text('Piensa en este mes: cómo te explicó, si te corrigió y si estuvo disponible.', style: VG.cuerpo(color: VG.gris, size: 13)),
        const SizedBox(height: 14),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              tooltip: '$i ${i == 1 ? 'estrella' : 'estrellas'}',
              iconSize: 42,
              onPressed: () => setState(() => _p = i),
              icon: Icon(i <= _p ? Icons.star_rounded : Icons.star_outline_rounded, color: VG.amarilloTexto),
            ),
        ]),
        Center(child: Text(_textos[_p], style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo))),
        const SizedBox(height: 12),
        TextField(
          controller: _comentario,
          maxLength: 500,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Comentario (opcional)', hintText: '¿Qué hace bien? ¿Qué podría mejorar?'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _p == 0 ? null : () => Navigator.pop(context, (_p, _comentario.text.trim())),
          child: const Text('Guardar calificación'),
        ),
      ]),
    );
  }
}

// ======================================================================
//  Buzón de sugerencias
// ======================================================================

class _Buzon extends ConsumerStatefulWidget {
  const _Buzon();

  @override
  ConsumerState<_Buzon> createState() => _BuzonState();
}

class _BuzonState extends ConsumerState<_Buzon> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final d = await api.getMapa('/api/socio/sugerencias');
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
      // Al verlas, las respuestas dejan de contar como nuevas en el inicio
      ref.read(inicioSocioProvider.notifier).refrescar();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _nueva() async {
    if (aInt(_d?['restantesHoy']) <= 0) {
      avisar('Ya enviaste las sugerencias de hoy. Puedes escribir otra mañana.', error: true);
      return;
    }
    final enviada = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _HojaSugerencia(),
    );
    if (enviada == true) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final lista = [for (final s in (d['sugerencias'] as List? ?? [])) Map<String, dynamic>.from(s as Map)];

    return Contenido(maxAncho: 640, alRefrescar: _cargar, children: [
      Card(
        color: VG.indigo,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Buzón de sugerencias', style: VG.titulo(size: 20, color: Colors.white)),
            const SizedBox(height: 4),
            Text('Cuéntale al administrador qué mejorar: máquinas, limpieza, horarios, atención… Puedes enviarla de forma anónima.',
                style: VG.cuerpo(color: Colors.white70, size: 13)),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: _nueva, icon: const Icon(Icons.edit_note), label: const Text('Escribir una sugerencia')),
          ]),
        ),
      ),
      separador,
      Text('Mis sugerencias', style: VG.titulo(size: 18)),
      const SizedBox(height: 8),
      if (lista.isEmpty)
        const Card(child: Vacio('Todavía no enviaste sugerencias.', icono: Icons.mark_email_read_outlined))
      else
        for (final s in lista) ...[_TarjetaSugerencia(s: s), const SizedBox(height: 10)],
    ]);
  }
}

class _TarjetaSugerencia extends StatelessWidget {
  const _TarjetaSugerencia({required this.s});

  final Map<String, dynamic> s;

  @override
  Widget build(BuildContext context) {
    final respondida = s['estado'] == 'respondida';
    final (texto, color) = switch (s['estado']) {
      'respondida' => ('Respondida', VG.aquaOscuro),
      'leida' => ('Leída', VG.violeta),
      _ => ('Enviada', VG.gris),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Etiqueta(textoCategoria(s['categoria']), color: VG.indigo3, icono: iconoCategoria(s['categoria'])),
            Etiqueta(texto, color: color),
            if (s['nueva'] == true) const Etiqueta('Respuesta nueva', color: VG.fucsia, icono: Icons.fiber_new),
            if (s['anonima'] == true) const Etiqueta('Anónima', color: VG.gris, icono: Icons.visibility_off_outlined),
            if (s['enMantenimiento'] == true) const Etiqueta('En mantenimiento', color: VG.amarilloTexto, icono: Icons.build_outlined),
          ]),
          const SizedBox(height: 8),
          Text(s['mensaje']?.toString() ?? '', style: VG.cuerpo(size: 14)),
          const SizedBox(height: 4),
          Text('Enviada el ${fechaHora(s['fecha'])}', style: VG.cuerpo(size: 12, color: VG.gris)),
          if (respondida) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFE6FAF6), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.reply, size: 18, color: VG.aquaOscuro),
                  const SizedBox(width: 6),
                  Text('Respuesta del gimnasio', style: VG.cuerpo(peso: FontWeight.w700, size: 13, color: VG.aquaOscuro)),
                ]),
                const SizedBox(height: 4),
                Text(s['respuesta']?.toString() ?? '', style: VG.cuerpo(size: 14)),
                Text(fechaHora(s['fechaRespuesta']), style: VG.cuerpo(size: 12, color: VG.gris)),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

class _HojaSugerencia extends StatefulWidget {
  const _HojaSugerencia();

  @override
  State<_HojaSugerencia> createState() => _HojaSugerenciaState();
}

class _HojaSugerenciaState extends State<_HojaSugerencia> {
  final _form = GlobalKey<FormState>();
  final _mensaje = TextEditingController();
  String? _categoria;
  bool _anonima = false;
  bool _enviando = false;

  @override
  void dispose() {
    _mensaje.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_categoria == null) {
      avisar('Elige de qué trata tu sugerencia.', error: true);
      return;
    }
    if (!_form.currentState!.validate()) return;
    setState(() => _enviando = true);
    final r = await intentar(() => api.post('/api/socio/sugerencias', {'categoria': _categoria, 'mensaje': _mensaje.text.trim(), 'anonima': _anonima}));
    if (!mounted) return;
    if (r == null) {
      setState(() => _enviando = false);
      return;
    }
    avisar(mensajeDe(r));
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Nueva sugerencia', style: VG.titulo(size: 22)),
            const SizedBox(height: 12),
            Text('¿De qué trata?', style: VG.cuerpo(peso: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final MapEntry(key: k, value: (nombre, icono)) in categoriasSugerencia.entries)
                ChoiceChip(
                  avatar: Icon(icono, size: 18),
                  label: Text(nombre),
                  selected: _categoria == k,
                  onSelected: (_) => setState(() => _categoria = k),
                ),
            ]),
            const SizedBox(height: 14),
            TextFormField(
              controller: _mensaje,
              maxLength: 1000,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Tu sugerencia', hintText: 'Cuenta qué pasa y, si puedes, cómo mejorarlo.'),
              validator: (v) => (v ?? '').trim().length < 10 ? 'Escribe al menos 10 letras.' : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _anonima,
              onChanged: (v) => setState(() => _anonima = v),
              title: const Text('Enviar de forma anónima'),
              subtitle: const Text('El administrador no verá tu nombre. Igual podrás ver su respuesta aquí.'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _enviando ? null : _enviar,
              icon: _enviando ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send),
              label: const Text('Enviar'),
            ),
          ]),
        ),
      ),
    );
  }
}
