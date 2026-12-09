import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/app_socio.dart';
import '../../widgets/comunes.dart';
import '../../widgets/seguimiento.dart';
import 'socios_coach.dart';

/// Ficha de seguimiento de un socio para el instructor: progreso, rutina y metas.
class PantallaSocioCoach extends ConsumerStatefulWidget {
  const PantallaSocioCoach({super.key, required this.id});

  final int id;

  @override
  ConsumerState<PantallaSocioCoach> createState() => _PantallaSocioCoachState();
}

class _PantallaSocioCoachState extends ConsumerState<PantallaSocioCoach> {
  Map<String, dynamic>? _s;
  Object? _error;
  Metrica _metrica = Metrica.peso;
  int _dia = 1;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final s = await api.getMapa('/api/instructor/socios/${widget.id}');
      if (mounted) {
        setState(() {
          _s = s;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<Map<String, dynamic>> _lista(String k) => ((_s?[k] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _medir() async {
    final m = _lista('mediciones');
    final datos = await pedirMedicion(context, oficial: true, ultima: m.isEmpty ? null : m.last);
    if (datos == null) return;
    final r = await intentar(() => api.post('/api/instructor/socios/${widget.id}/mediciones', datos));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _borrarMedicion(Map<String, dynamic> m) async {
    if (!await confirmar(context, 'Borrar medición', '¿Borrar la medición del ${fecha(m['fecha'])}? Solo puedes borrar las que registraste hoy.',
        si: 'Borrar', peligro: true)) {
      return;
    }
    if (await intentar(() => api.delete('/api/instructor/mediciones/${m['id']}')) != null) _cargar();
  }

  Future<void> _nuevaRutina({int? base}) async {
    final ok = await context.push<bool>('/coach/socio/${widget.id}/rutina${base == null ? '' : '?base=$base'}');
    if (ok == true) _cargar();
  }

  Future<void> _archivar(Map<String, dynamic> r) async {
    if (!await confirmar(context, 'Archivar rutina', '${_s!['nombreCompleto']} se quedará sin rutina hasta que le asignes otra.',
        si: 'Archivar', peligro: true)) {
      return;
    }
    if (await intentar(() => api.post('/api/instructor/rutinas/${r['id']}/archivar')) != null) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: VG.fondo,
        appBar: AppBar(
          backgroundColor: VG.indigo,
          foregroundColor: Colors.white,
          title: Text(s?['nombreCompleto']?.toString() ?? 'Socio', style: VG.titulo(size: 20, color: Colors.white)),
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white60,
            indicatorColor: VG.fucsia,
            tabs: [Tab(text: 'Progreso'), Tab(text: 'Rutina'), Tab(text: 'Metas')],
          ),
        ),
        body: s == null
            ? (_error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando())
            : TabBarView(children: [_progreso(s), _rutina(s), _metas()]),
      ),
    );
  }

  Widget _cabecera(Map<String, dynamic> s) {
    final acceso = Map<String, dynamic>.from(s['acceso'] as Map);
    return Row(children: [
      Foto(ruta: s['fotoId'] == null ? null : '/api/instructor/socios/${widget.id}/foto', nombre: s['nombreCompleto'] ?? '', tamano: 56),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${s['codigo']}${s['edad'] == null ? '' : ' · ${s['edad']} años'}', style: VG.cuerpo(color: VG.gris)),
          const SizedBox(height: 4),
          Etiqueta(
            acceso['vence'] == null ? 'Sin plan' : '${textoAcceso(acceso['estado']?.toString())} · vence ${fecha(acceso['vence'])}',
            color: colorAcceso(acceso['estado']?.toString()),
          ),
        ]),
      ),
    ]);
  }

  Widget _progreso(Map<String, dynamic> s) {
    final mediciones = _lista('mediciones');
    final disponibles = Metrica.todas.where((m) => m.puntos(mediciones).isNotEmpty).toList();
    if (!disponibles.contains(_metrica) && disponibles.isNotEmpty) _metrica = disponibles.first;
    final puntos = _metrica.puntos(mediciones);
    final hoy = isoFecha(DateTime.now());
    return Contenido(
      maxAncho: 760,
      alRefrescar: _cargar,
      children: [
        _cabecera(s),
        separador,
        FilledButton.icon(
          onPressed: _medir,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.straighten),
          label: const Text('Nueva medición oficial'),
        ),
        separador,
        Tarjeta(
          titulo: 'Evolución',
          icono: Icons.show_chart,
          relleno: const EdgeInsets.fromLTRB(12, 12, 16, 16),
          child: disponibles.isEmpty
              ? const Vacio('Sin mediciones todavía. Haz su evaluación inicial.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final m in disponibles)
                      ChoiceChip(label: Text(m.nombre), selected: m == _metrica, onSelected: (_) => setState(() => _metrica = m)),
                  ]),
                  const SizedBox(height: 14),
                  GraficoLinea(puntos: puntos, metrica: _metrica),
                  const SizedBox(height: 10),
                  Comparacion(metrica: _metrica, puntos: puntos),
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
                    FilaMedicion(
                      m: m,
                      alBorrar: m['origen'] == 'instructor' && (m['fechaRegistro']?.toString() ?? '').startsWith(hoy) ? () => _borrarMedicion(m) : null,
                    ),
                    const Divider(),
                  ],
                ]),
        ),
      ],
    );
  }

  Widget _rutina(Map<String, dynamic> s) {
    final r = s['rutina'] == null ? null : Map<String, dynamic>.from(s['rutina'] as Map);
    final anteriores = _lista('anteriores');
    final children = <Widget>[_cabecera(s), separador];
    if (r == null) {
      children.addAll([
        const Tarjeta(relleno: EdgeInsets.all(18), child: Vacio('No tiene una rutina activa.')),
        separador,
        FilledButton.icon(
          onPressed: () => _nuevaRutina(),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          icon: const Icon(Icons.add),
          label: const Text('Asignar rutina'),
        ),
      ]);
    } else {
      final dias = (r['diasRutina'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final dia = _dia.clamp(1, dias.length);
      final ejercicios = (dias[dia - 1]['ejercicios'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final historial = (r['historial'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      children.addAll([
        Tarjeta(
          relleno: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r['nombre']?.toString() ?? '', style: VG.titulo(size: 22)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 6, children: [
              Etiqueta(r['objetivo']?.toString() ?? '', color: VG.violeta, icono: Icons.flag_outlined),
              Etiqueta(plural(aInt(r['dias']), 'día', 'días'), color: VG.aquaOscuro),
              Etiqueta('${r['estaSemana']} esta semana · ${r['totalCompletadas']} en total', color: VG.fucsia, icono: Icons.local_fire_department_outlined),
            ]),
            const SizedBox(height: 8),
            Text('Asignada por ${r['instructor']} el ${fecha(r['fechaCreacion'])}', style: VG.cuerpo(size: 13, color: VG.gris)),
            if ((r['indicaciones'] ?? '').toString().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(r['indicaciones'].toString(), style: VG.cuerpo()),
            ],
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(onPressed: () => _nuevaRutina(base: r['id'] as int), icon: const Icon(Icons.edit_outlined), label: const Text('Ajustar (nueva versión)')),
              OutlinedButton.icon(onPressed: () => _nuevaRutina(), icon: const Icon(Icons.add), label: const Text('Rutina nueva')),
              TextButton.icon(
                onPressed: () => _archivar(r),
                style: TextButton.styleFrom(foregroundColor: VG.rojo),
                icon: const Icon(Icons.archive_outlined),
                label: const Text('Archivar'),
              ),
            ]),
          ]),
        ),
        separador,
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final d in dias) ChoiceChip(label: Text('Día ${d['dia']}'), selected: aInt(d['dia']) == dia, onSelected: (_) => setState(() => _dia = aInt(d['dia']))),
        ]),
        separador,
        for (var i = 0; i < ejercicios.length; i++) ...[
          TarjetaEjercicio(e: ejercicios[i], numeroOrden: i + 1),
          const SizedBox(height: 10),
        ],
        if (historial.isNotEmpty)
          Tarjeta(
            titulo: 'Lo que entrenó',
            icono: Icons.history,
            child: Column(children: [
              for (final h in historial.take(12))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.check_circle_outline, color: VG.verde),
                  title: Text('Día ${h['dia']} · ${fecha(h['fecha'])}'),
                  trailing: h['sensacion'] == null ? null : Text(textoSensacion(h['sensacion']), style: VG.cuerpo(size: 12.5, color: VG.gris)),
                ),
            ]),
          ),
      ]);
    }
    if (anteriores.isNotEmpty) {
      children.addAll([
        separador,
        Tarjeta(
          titulo: 'Rutinas anteriores',
          icono: Icons.inventory_2_outlined,
          child: Column(children: [
            for (final a in anteriores)
              ListTile(
                title: Text(a['nombre']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                subtitle: Text('${a['objetivo']} · ${fecha(a['fechaCreacion'])} · ${a['instructor']} · ${plural(aInt(a['completadas']), 'entrenamiento', 'entrenamientos')}'),
                trailing: TextButton(onPressed: () => _nuevaRutina(base: a['id'] as int), child: const Text('Usar de base')),
              ),
          ]),
        ),
      ]);
    }
    return Contenido(maxAncho: 760, alRefrescar: _cargar, children: children);
  }

  Widget _metas() {
    final metas = _lista('metas');
    return Contenido(maxAncho: 760, alRefrescar: _cargar, children: [
      Text('Las metas las crea el socio desde su app. Aquí ves cómo va.', style: VG.cuerpo(color: VG.gris)),
      separador,
      Tarjeta(
        child: metas.isEmpty
            ? const Vacio('No tiene metas.')
            : Column(children: [
                for (final m in metas) ...[TarjetaMeta(meta: m), const Divider()],
              ]),
      ),
    ]);
  }
}

/// Envoltura para usar la barra del instructor en pantallas sueltas.
class EnvolturaCoach extends ConsumerWidget {
  const EnvolturaCoach({super.key, required this.titulo, required this.child});

  final String titulo;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      Scaffold(backgroundColor: VG.fondo, appBar: barraCoach(context, ref, titulo: titulo), body: child);
}
