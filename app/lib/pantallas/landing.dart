import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../nucleo/api.dart';
import '../nucleo/config.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/marco.dart';

/// Página pública del gimnasio (solo web).
class PantallaLanding extends ConsumerStatefulWidget {
  const PantallaLanding({super.key});

  @override
  ConsumerState<PantallaLanding> createState() => _PantallaLandingState();
}

class _PantallaLandingState extends ConsumerState<PantallaLanding> {
  final _secciones = {for (final s in ['espacios', 'horarios', 'coaches', 'preguntas', 'visitanos']) s: GlobalKey()};
  Map<String, dynamic>? _estado;
  List<Map<String, dynamic>>? _coaches;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _cargarEstado();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _cargarEstado());
    api.getLista('/api/publico/coaches').then((c) {
      if (mounted) setState(() => _coaches = c);
    }).catchError((_) {
      if (mounted) setState(() => _coaches = []);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _cargarEstado() async {
    try {
      final e = await api.getMapa('/api/publico/estado');
      if (mounted) setState(() => _estado = e);
    } catch (_) {}
  }

  void _ir(String s) {
    final c = _secciones[s]?.currentContext;
    if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final activa = ref.watch(sesionProvider).activa;
    final ancho = MediaQuery.sizeOf(context).width;
    final angosto = ancho < 820;
    final boton = FilledButton(
      onPressed: () => context.go(activa ? '/panel' : '/login'),
      style: FilledButton.styleFrom(backgroundColor: Colors.transparent, side: const BorderSide(color: Colors.white54), foregroundColor: Colors.white),
      child: Text(activa ? 'Ir al panel' : 'Ingresar · personal'),
    );
    return Scaffold(
      backgroundColor: VG.indigo,
      endDrawer: angosto
          ? Drawer(
              backgroundColor: VG.indigo,
              child: SafeArea(
                child: ListView(padding: const EdgeInsets.all(16), children: [
                  for (final (s, t) in _enlaces)
                    ListTile(
                      title: Text(t, style: VG.cuerpo(color: Colors.white, peso: FontWeight.w700, size: 16)),
                      onTap: () {
                        Navigator.pop(context);
                        _ir(s);
                      },
                    ),
                  const SizedBox(height: 12),
                  boton,
                ]),
              ),
            )
          : null,
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          backgroundColor: VG.indigo,
          foregroundColor: Colors.white,
          toolbarHeight: 68,
          titleSpacing: 20,
          title: InkWell(onTap: () => context.go('/'), child: const Marca(tamano: 24)),
          actions: angosto
              ? [Builder(builder: (c) => IconButton(tooltip: 'Abrir menú', onPressed: () => Scaffold.of(c).openEndDrawer(), icon: const Icon(Icons.menu))), const SizedBox(width: 8)]
              : [
                  for (final (s, t) in _enlaces)
                    TextButton(onPressed: () => _ir(s), style: TextButton.styleFrom(foregroundColor: Colors.white70), child: Text(t)),
                  const SizedBox(width: 10),
                  Padding(padding: const EdgeInsets.only(right: 20), child: boton),
                ],
        ),
        SliverList.list(children: [
          _hero(angosto),
          _cinta(),
          _seccionClara(
            clave: 'espacios',
            titulo: 'Cuatro zonas, un solo pase',
            texto: 'Entras con tu código en recepción y usas todas las zonas. Sin cargos extra por clase.',
            hijo: _zonas(ancho),
          ),
          _seccionClara(titulo: 'Cómo empezar', texto: 'Te toma diez minutos en recepción.', hijo: _pasos(angosto), fondo: Colors.white),
          _seccionClara(clave: 'horarios', titulo: 'Horarios', texto: 'Las clases grupales están incluidas. Llega cinco minutos antes.', hijo: _horarios(angosto)),
          _seccionClara(
            clave: 'coaches',
            titulo: 'Tus coaches',
            texto: 'Calificados por la administración en puntualidad, atención y calidad del trabajo.',
            hijo: _listaCoaches(ancho),
            fondo: Colors.white,
          ),
          _banda(angosto),
          _seccionClara(clave: 'preguntas', titulo: 'Preguntas frecuentes', hijo: _faq()),
          _visitanos(angosto),
          _pie(),
        ]),
      ]),
    );
  }

  static const _enlaces = [('espacios', 'Espacios'), ('horarios', 'Horarios'), ('coaches', 'Coaches'), ('preguntas', 'Preguntas'), ('visitanos', 'Visítanos')];

  Widget _limite(Widget hijo, {double max = 1180}) => Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: max), child: hijo));

  Widget _hero(bool angosto) {
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.location_on, color: VG.amarillo, size: 18),
        const SizedBox(width: 6),
        Text(Gimnasio.direccion, style: VG.cuerpo(color: Colors.white, peso: FontWeight.w700)),
      ]),
      const SizedBox(height: 14),
      Semantics(
        header: true,
        child: Text('ENTRENA\nCON TODO\nEL BARRIO.', style: VG.titulo(size: angosto ? 54 : 92, color: Colors.white).copyWith(height: .9, letterSpacing: -2.5)),
      ),
      const SizedBox(height: 18),
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Text(
          'Pesas libres, funcional, spinning y yoga en un solo lugar. Coaches que corrigen tu técnica y hasta tres ingresos al día con la misma membresía.',
          style: VG.cuerpo(color: Colors.white.withValues(alpha: .85), size: 17),
        ),
      ),
      const SizedBox(height: 22),
      Wrap(spacing: 12, runSpacing: 12, children: [
        FilledButton(onPressed: () => _ir('visitanos'), style: FilledButton.styleFrom(minimumSize: const Size(0, 54)), child: const Text('Reserva tu clase de prueba')),
        OutlinedButton(
          onPressed: () => _ir('horarios'),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white70), minimumSize: const Size(0, 54)),
          child: const Text('Ver horarios'),
        ),
      ]),
    ]);
    return Stack(children: [
      Positioned.fill(child: Image.asset('assets/media/hero.jpg', fit: BoxFit.cover, semanticLabel: 'Personas entrenando en el gimnasio')),
      const Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xF2160B33), Color(0x99160B33), Color(0x33160B33)]),
          ),
        ),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: angosto ? 20 : 40, vertical: angosto ? 40 : 90),
        child: _limite(
          angosto
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [textos, const SizedBox(height: 30), _pulso()])
              : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: textos), const SizedBox(width: 30), SizedBox(width: 340, child: _pulso())]),
        ),
      ),
    ]);
  }

  /// «El gimnasio ahora»: datos reales de la base, se actualizan cada 30 s.
  Widget _pulso() {
    final e = _estado;
    Widget dato(String n, String t, Color c) => Expanded(
          child: Column(children: [
            Text(n, style: VG.cifra(size: 36, color: c)),
            Text(t, textAlign: TextAlign.center, style: VG.cuerpo(color: Colors.white70, size: 12)),
          ]),
        );
    return Semantics(
      liveRegion: true,
      label: e == null
          ? 'Cargando actividad del gimnasio'
          : 'El gimnasio ahora: ${e['ingresosHoy']} ingresos hoy, ${e['ultimaHora']} en la última hora, ${e['personalEnTurno']} personas del personal en turno',
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: VG.indigo.withValues(alpha: .78),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Icon(Icons.circle, size: 10, color: VG.aqua),
            const SizedBox(width: 8),
            Text('El gimnasio ahora', style: VG.cuerpo(color: Colors.white, peso: FontWeight.w800)),
            const Spacer(),
            Text(e == null ? '' : hora(e['hora']), style: VG.cuerpo(color: Colors.white60, size: 13)),
          ]),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: Row(children: [
              dato('${e?['ingresosHoy'] ?? '–'}', 'ingresos hoy', VG.fucsia),
              dato('${e?['ultimaHora'] ?? '–'}', 'en la última hora', VG.amarillo),
              dato('${e?['personalEnTurno'] ?? '–'}', 'personal en turno', VG.aqua),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _cinta() {
    const palabras = ['Pesas libres', 'Funcional', 'Spinning', 'Yoga', 'Box', 'Movilidad'];
    return ExcludeSemantics(
      child: Container(
        color: VG.fucsia,
        height: 54,
        alignment: Alignment.center,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          child: Row(children: [
            for (var i = 0; i < 3; i++)
              for (final p in palabras) ...[
                const SizedBox(width: 22),
                Text(p.toUpperCase(), style: VG.titulo(size: 22, color: Colors.white)),
                const SizedBox(width: 22),
                const Icon(Icons.flare, color: VG.amarillo, size: 18),
              ],
          ]),
        ),
      ),
    );
  }

  Widget _seccionClara({String? clave, required String titulo, String? texto, required Widget hijo, Color fondo = VG.fondo}) {
    return Container(
      key: clave == null ? null : _secciones[clave],
      color: fondo,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 64),
      child: _limite(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(titulo, style: VG.titulo(size: 40))),
        if (texto != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(texto, style: VG.cuerpo(color: VG.gris, size: 16))),
        const SizedBox(height: 28),
        hijo,
      ])),
    );
  }

  Widget _zonas(double ancho) {
    const zonas = [
      ('funcional', 'Funcional', 'Cuerdas, kettlebells, cajones y trineo. Circuitos guiados a las 7:00 y a las 19:00.', VG.fucsia, 'Personas entrenando funcional'),
      ('pesas', 'Pesas libres', 'Seis racks, barras olímpicas y mancuernas de 2 a 50 kg.', VG.amarillo, 'Zona de pesas libres'),
      ('grupal', 'Spinning y cardio', 'Bicis, cintas y remos con vista a la calle.', VG.aqua, 'Clase grupal de spinning'),
      ('yoga', 'Yoga y movilidad', 'Sala aparte, con colchonetas y bloques. Martes y jueves a las 8:00.', VG.violeta, 'Grupo haciendo yoga'),
    ];
    final cols = ancho >= 1000 ? 4 : ancho >= 620 ? 2 : 1;
    return LayoutBuilder(builder: (context, c) {
      final w = (c.maxWidth - 16 * (cols - 1)) / cols;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        for (final z in zonas)
          SizedBox(
            width: w,
            height: 340,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Stack(fit: StackFit.expand, children: [
                Image.asset('assets/media/${z.$1}.jpg', fit: BoxFit.cover, semanticLabel: z.$5),
                const DecoratedBox(
                  decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.center, colors: [Color(0xEE160B33), Colors.transparent])),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 18,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 36, height: 5, decoration: BoxDecoration(color: z.$4, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(height: 8),
                    Text(z.$2, style: VG.titulo(size: 26, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(z.$3, style: VG.cuerpo(color: Colors.white.withValues(alpha: .85))),
                  ]),
                ),
              ]),
            ),
          ),
      ]);
    });
  }

  Widget _pasos(bool angosto) {
    const pasos = [
      ('Pasa por recepción', 'Trae tu carnet. Te mostramos las zonas y resolvemos tus dudas.'),
      ('Te registramos', 'Te damos tu código de socio y sacamos tu foto para identificarte rápido.'),
      ('Entrena cuando quieras', 'Mañana, tarde y noche: hasta tres ingresos por día.'),
    ];
    final items = [
      for (var i = 0; i < pasos.length; i++)
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${i + 1}', style: VG.cifra(size: 64, color: VG.fucsia)),
          Text(pasos[i].$1, style: VG.titulo(size: 22)),
          const SizedBox(height: 6),
          Text(pasos[i].$2, style: VG.cuerpo(color: VG.gris, size: 15)),
        ]),
    ];
    if (angosto) return Column(children: [for (final x in items) Padding(padding: const EdgeInsets.only(bottom: 20), child: x)]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(width: 28), Expanded(child: items[i])],
    ]);
  }

  Widget _horarios(bool angosto) {
    final apertura = Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(color: VG.indigo, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Abrimos', style: VG.titulo(size: 26, color: Colors.white)),
        const SizedBox(height: 12),
        for (final (d, h) in const [('Lunes a viernes', '06:00 – 22:00'), ('Sábado', '07:00 – 18:00'), ('Domingo', '08:00 – 13:00')])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Text(d, style: VG.cuerpo(color: Colors.white70))),
              Text(h, style: VG.cifra(size: 20, color: VG.amarillo)),
            ]),
          ),
        const SizedBox(height: 8),
        Text('Feriados: de 08:00 a 13:00.', style: VG.cuerpo(color: Colors.white60, size: 13)),
      ]),
    );
    const clases = {
      '07:00': ['Funcional', '', 'Funcional', '', 'Funcional', 'Spinning'],
      '08:00': ['', 'Yoga', '', 'Yoga', '', 'Movilidad'],
      '12:30': ['Spinning', '', 'Spinning', '', 'Spinning', ''],
      '18:00': ['', 'Técnica de pesas', '', 'Técnica de pesas', '', ''],
      '19:00': ['Funcional', 'Box', 'Funcional', 'Box', 'Funcional', ''],
    };
    Color color(String c) => switch (c) {
          'Funcional' => VG.fucsia,
          'Spinning' || 'Box' => VG.aquaOscuro,
          'Yoga' || 'Movilidad' => VG.violeta,
          _ => VG.amarilloTexto,
        };
    final tabla = Card(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingTextStyle: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo),
          columns: [for (final d in const ['Hora', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb']) DataColumn(label: Text(d))],
          rows: [
            for (final e in clases.entries)
              DataRow(cells: [
                DataCell(Text(e.key, style: VG.cuerpo(peso: FontWeight.w800))),
                for (final c in e.value) DataCell(c.isEmpty ? const SizedBox.shrink() : Etiqueta(c, color: color(c))),
              ]),
          ],
        ),
      ),
    );
    if (angosto) return Column(children: [apertura, const SizedBox(height: 16), tabla]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 320, child: apertura), const SizedBox(width: 20), Expanded(child: tabla)]);
  }

  Widget _listaCoaches(double ancho) {
    final c = _coaches;
    if (c == null) return const Cargando();
    if (c.isEmpty) return Text('Pronto presentaremos a nuestro equipo.', style: VG.cuerpo(color: VG.gris));
    final cols = ancho >= 1100 ? 4 : ancho >= 760 ? 3 : ancho >= 480 ? 2 : 1;
    return LayoutBuilder(builder: (context, k) {
      final w = (k.maxWidth - 16 * (cols - 1)) / cols;
      return Wrap(spacing: 16, runSpacing: 16, children: [
        for (final x in c)
          SizedBox(
            width: w,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Stack(children: [
                    Foto(
                      nombre: x['nombre'] ?? '',
                      tamano: 88,
                      url: x['tieneFoto'] == true ? '$apiBase/api/publico/coaches/${x['id']}/foto' : null,
                    ),
                    if (x['enTurno'] == true)
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: VG.indigo, borderRadius: BorderRadius.circular(999)),
                          child: Text('En sala ahora', style: VG.cuerpo(size: 11, color: VG.aqua, peso: FontWeight.w800)),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  Text(x['nombre'] ?? '', style: VG.titulo(size: 20)),
                  Text('En VillaGym desde ${leerFecha(x['desde'])?.year ?? ''}', style: VG.cuerpo(color: VG.gris, size: 13)),
                  if (x['promedio'] != null) ...[
                    const SizedBox(height: 6),
                    Row(children: [Estrellas(aDouble(x['promedio'])), const SizedBox(width: 6), Text(numero(aDouble(x['promedio']), decimales: 1), style: VG.cuerpo(peso: FontWeight.w700))]),
                  ],
                  for (final t in ((x['certificados'] as List?) ?? const []))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Icon(Icons.verified, size: 16, color: VG.fucsia),
                        const SizedBox(width: 6),
                        Expanded(child: Text('$t', style: VG.cuerpo(size: 13))),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
      ]);
    });
  }

  Widget _banda(bool angosto) {
    const incluye = [
      (Icons.lock, 'Casilleros con candado'),
      (Icons.shower, 'Duchas con agua caliente'),
      (Icons.wifi, 'Wifi en todo el local'),
      (Icons.pedal_bike, 'Parqueo para bicis'),
      (Icons.monitor_heart_outlined, 'Evaluación inicial con un coach'),
      (Icons.build, 'Máquinas revisadas cada semana'),
    ];
    final e = _estado;
    final texto = Padding(
      padding: const EdgeInsets.all(40),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Todo incluido en tu pase', style: VG.titulo(size: 36, color: Colors.white)),
        const SizedBox(height: 18),
        for (final (i, t) in incluye)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(children: [Icon(i, color: VG.amarillo, size: 20), const SizedBox(width: 10), Text(t, style: VG.cuerpo(color: Colors.white, size: 15))]),
          ),
        const SizedBox(height: 22),
        Wrap(spacing: 30, runSpacing: 12, children: [
          for (final (n, t) in [('${e?['sociosActivos'] ?? '–'}', 'socios activos'), ('${e?['coachesEnTurno'] ?? '–'}', 'coaches en sala'), ('3', 'ingresos por día')])
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n, style: VG.cifra(size: 40, color: VG.aqua)), Text(t, style: VG.cuerpo(color: Colors.white70))]),
        ]),
      ]),
    );
    final foto = Image.asset('assets/media/fuerza.jpg', fit: BoxFit.cover, semanticLabel: 'Mujer levantando una barra');
    return Container(
      color: VG.indigo2,
      child: angosto
          ? Column(children: [SizedBox(height: 260, width: double.infinity, child: foto), texto])
          : IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: foto), Expanded(child: texto)])),
    );
  }

  Widget _faq() {
    const preguntas = [
      ('¿Cuántas veces puedo entrar por día?', 'Hasta tres ingresos por día. Puedes venir en la mañana, volver al mediodía y cerrar en la noche.'),
      ('¿Necesito experiencia para empezar?', 'No. En tu primera semana un coach te enseña la técnica de los ejercicios básicos y arma tu rutina.'),
      ('¿Las clases grupales tienen costo extra?', 'No. Funcional, spinning, box y yoga están incluidos. Solo llega a la hora de la clase.'),
      ('¿Qué pasa si una máquina está dañada?', 'Avísale al personal. Cada falla se registra con fotos, prioridad y un responsable hasta que queda reparada.'),
      ('¿Qué necesito para inscribirme?', 'Tu carnet de identidad y un número de teléfono. La foto te la sacamos en recepción.'),
    ];
    return Card(
      child: Column(children: [
        for (var i = 0; i < preguntas.length; i++) ...[
          if (i > 0) const Divider(),
          ExpansionTile(
            initiallyExpanded: i == 0,
            shape: const Border(),
            title: Text(preguntas[i].$1, style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 16)),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedAlignment: Alignment.centerLeft,
            children: [Text(preguntas[i].$2, style: VG.cuerpo(size: 15))],
          ),
        ],
      ]),
    );
  }

  Widget _visitanos(bool angosto) {
    final datos = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Reserva tu clase de prueba', style: VG.titulo(size: 40, color: Colors.white)),
      const SizedBox(height: 10),
      Text('Ven a entrenar una clase gratis: pasa por recepción en cualquier horario y pídela.', style: VG.cuerpo(color: Colors.white70, size: 16)),
      const SizedBox(height: 20),
      for (final (i, t) in const [
        (Icons.location_on, Gimnasio.direccion),
        (Icons.chat, Gimnasio.telefono),
        (Icons.mail, Gimnasio.email),
        (Icons.schedule, 'Lun a vie de 06:00 a 22:00'),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [Icon(i, color: VG.amarillo, size: 20), const SizedBox(width: 10), Flexible(child: Text(t, style: VG.cuerpo(color: Colors.white, size: 15)))]),
        ),
      const SizedBox(height: 18),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(
          onPressed: () => launchUrl(Uri.parse('https://wa.me/59170000000?text=${Uri.encodeComponent('Hola, quiero reservar mi clase de prueba en VillaGym.')}')),
          style: FilledButton.styleFrom(backgroundColor: VG.whatsapp),
          icon: const Icon(Icons.chat),
          label: const Text('Reservar por WhatsApp'),
        ),
        OutlinedButton.icon(
          onPressed: () => launchUrl(Uri.parse('https://www.openstreetmap.org/?mlat=-17.3750&mlon=-66.1620#map=16/-17.3750/-66.1620')),
          style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
          icon: const Icon(Icons.map_outlined),
          label: const Text('Ver en el mapa'),
        ),
      ]),
    ]);
    final foto = ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Image.asset('assets/media/grupal.jpg', fit: BoxFit.cover, height: 340, width: double.infinity, semanticLabel: 'Clase grupal en VillaGym'),
    );
    return Container(
      key: _secciones['visitanos'],
      color: VG.indigo,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 64),
      child: _limite(angosto
          ? Column(children: [datos, const SizedBox(height: 24), foto])
          : Row(children: [Expanded(child: datos), const SizedBox(width: 40), Expanded(child: foto)])),
    );
  }

  Widget _pie() => Container(
        color: const Color(0xFF0E0722),
        padding: const EdgeInsets.all(28),
        child: _limite(Column(children: [
          const Marca(tamano: 22),
          const SizedBox(height: 10),
          Text('Proyecto académico de Programación Móvil III · Univalle. Gimnasio y datos ficticios.',
              textAlign: TextAlign.center, style: VG.cuerpo(color: Colors.white60, size: 13)),
          const SizedBox(height: 4),
          Text('Fotos: Victor Freitas, Sven Mieke, Vitaly Gariev, Geert Pieters, bruce mars y Tyler Raye en Unsplash.',
              textAlign: TextAlign.center, style: VG.cuerpo(color: Colors.white38, size: 12)),
        ])),
      );
}
