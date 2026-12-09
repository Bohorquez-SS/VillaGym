import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/entrada_rapida.dart';
import '../widgets/graficos.dart';

/// Panel en vivo: se actualiza cada 15 segundos.
class PantallaPanel extends ConsumerStatefulWidget {
  const PantallaPanel({super.key});

  @override
  ConsumerState<PantallaPanel> createState() => _PantallaPanelState();
}

class _PantallaPanelState extends ConsumerState<PantallaPanel> {
  Map<String, dynamic>? _d;
  Object? _error;
  DateTime? _lectura;
  Timer? _t;
  bool _leyendo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
    _t = Timer.periodic(const Duration(seconds: 15), (_) => _cargar());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    if (_leyendo) return;
    _leyendo = true;
    try {
      final d = await api.getMapa('/api/panel');
      if (!mounted) return;
      setState(() {
        _d = d;
        _error = null;
        _lectura = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    _leyendo = false;
  }

  void _registrada(Map<String, dynamic> _) {
    _cargar();
    ref.read(avisosProvider.notifier).actualizar();
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) {
      return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    }
    final k = Map<String, dynamic>.from(d['indicadores'] as Map);
    final g = Map<String, dynamic>.from(d['graficos'] as Map);
    final admin = ref.watch(sesionProvider).esAdmin;

    return Contenido(
      alRefrescar: _cargar,
      children: [
        Cabecera(
          'Panel en vivo',
          subtitulo: mayuscula(fechaLarga(d['hora'])),
          acciones: [
            _EnVivo(lectura: _lectura, conError: _error != null),
            OutlinedButton.icon(onPressed: () => context.push('/mantenimiento/nuevo'), icon: const Icon(Icons.report_problem_outlined), label: const Text('Reportar falla')),
            FilledButton.icon(onPressed: () => context.push('/usuarios/nuevo'), icon: const Icon(Icons.person_add_alt_1), label: const Text('Nuevo socio')),
          ],
        ),
        EntradaRapida(alRegistrar: _registrada),
        separador,
        RejillaKpis(hijos: _kpis(k, admin)),
        separador,
        DosColumnas(
          izquierda: Tarjeta(
            titulo: 'Entradas de los últimos 14 días',
            icono: Icons.bar_chart,
            relleno: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: _porDia(g),
          ),
          derecha: Tarjeta(
            titulo: 'Entradas de hoy',
            icono: Icons.login,
            accion: TextButton(onPressed: () => context.go('/entradas'), child: const Text('Ver todas')),
            child: _feed(d),
          ),
        ),
        separador,
        DosColumnas(
          flexIzq: 1,
          izquierda: Tarjeta(
            titulo: 'Entradas por hora (hoy)',
            icono: Icons.schedule,
            relleno: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: _porHora(g),
          ),
          derecha: Tarjeta(
            titulo: 'Personal en turno',
            icono: Icons.badge_outlined,
            accion: TextButton(onPressed: () => context.go('/jornadas'), child: const Text('Jornadas')),
            child: _enTurno(d),
          ),
        ),
        separador,
        DosColumnas(
          flexIzq: 1,
          izquierda: Tarjeta(
            titulo: 'Fallas por estado',
            icono: Icons.build_outlined,
            accion: TextButton(onPressed: () => context.go('/mantenimiento'), child: const Text('Mantenimiento')),
            relleno: const EdgeInsets.all(16),
            child: Column(children: [_fallasEstado(g), const SizedBox(height: 12), _fallas(d)]),
          ),
          derecha: Tarjeta(
            titulo: 'Personal por categoría',
            icono: Icons.groups_2_outlined,
            relleno: const EdgeInsets.all(16),
            child: BarrasHorizontales(
              filas: [for (final x in (g['personalPorCategoria'] as List)) (x['categoria']?.toString() ?? '—', aInt(x['total']))],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _kpis(Map<String, dynamic> k, bool admin) {
    final hoy = aInt(k['entradasHoy']), ayer = aInt(k['entradasAyer']);
    final dif = hoy - ayer;
    final promedio = aDouble(k['promedioEquipo']);
    return [
      Kpi(
        titulo: 'Entradas hoy',
        valor: numero(hoy),
        icono: Icons.login,
        color: VG.fucsia,
        alTocar: () => context.go('/entradas'),
        sub: Text.rich(TextSpan(children: [
          TextSpan(
            text: dif == 0 ? '= ' : (dif > 0 ? '▲ $dif ' : '▼ ${-dif} '),
            style: TextStyle(color: dif > 0 ? VG.aquaOscuro : (dif < 0 ? VG.rojo : VG.gris), fontWeight: FontWeight.w700),
          ),
          TextSpan(text: 'vs ayer ($ayer)'),
        ])),
      ),
      Kpi(
        titulo: 'Socios activos',
        valor: numero(k['sociosActivos']),
        icono: Icons.groups,
        color: VG.violeta,
        alTocar: () => context.go('/mensualidades'),
        sub: Text('${aInt(k['vencidos'])} vencidos · ${aInt(k['porVencer'])} por vencer'),
      ),
      Kpi(
        titulo: 'Personal en turno',
        valor: '${aInt(k['enTurno'])}/${aInt(k['personalActivo'])}',
        icono: Icons.badge_outlined,
        color: VG.aquaOscuro,
        alTocar: () => context.go('/jornadas'),
        sub: const Text('trabajando ahora'),
      ),
      Kpi(
        titulo: 'Fallas pendientes',
        valor: numero(k['fallasPendientes']),
        icono: Icons.build_outlined,
        color: VG.rojo,
        alTocar: () => context.go('/mantenimiento'),
        sub: Text('${aInt(k['fallasAlta'])} de prioridad alta'),
      ),
      Kpi(
        titulo: 'Nota promedio del equipo',
        valor: promedio == null ? '—' : numero(promedio, decimales: 1),
        icono: Icons.star_outline,
        color: VG.amarilloTexto,
        alTocar: admin ? () => context.go('/evaluaciones') : null,
        sub: admin
            ? Row(children: [Estrellas(promedio, tamano: 13), const SizedBox(width: 4), Flexible(child: Text('${aInt(k['evaluaciones'])} evaluaciones'))])
            : const Text('solo para administración'),
      ),
      Kpi(
        titulo: 'Avisos sin leer',
        valor: numero(k['avisosSinLeer']),
        icono: Icons.notifications_none,
        color: VG.indigo3,
        alTocar: () => context.go('/avisos'),
        sub: Text('${plural(aInt(k['limiteHoy']), 'socio')} en el límite hoy'),
      ),
    ];
  }

  Widget _porDia(Map<String, dynamic> g) {
    final dias = (g['entradasPorDia'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return GraficoBarras(
      etiquetas: [for (final x in dias) '${leerFecha(x['fecha'])!.day}/${leerFecha(x['fecha'])!.month}'],
      valores: [for (final x in dias) aInt(x['total'])],
      resaltarUltima: true,
      alto: 250,
      cadaCuantasEtiquetas: esAngosto(context) ? 3 : 1,
    );
  }

  Widget _porHora(Map<String, dynamic> g) {
    final horas = (g['entradasPorHora'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return GraficoBarras(
      etiquetas: [for (final x in horas) '${x['hora']}h'],
      valores: [for (final x in horas) aInt(x['total'])],
      color: VG.violeta,
      alto: 220,
      cadaCuantasEtiquetas: esAngosto(context) ? 4 : 2,
    );
  }

  Widget _fallasEstado(Map<String, dynamic> g) {
    final e = (g['fallasPorEstado'] as List).map((x) => Map<String, dynamic>.from(x as Map)).toList();
    return GraficoDona(
      alto: 170,
      partes: [for (final x in e) (textoEstado(x['estado']?.toString()), aInt(x['total']), colorEstado(x['estado']?.toString()))],
    );
  }

  Widget _feed(Map<String, dynamic> d) {
    final lista = (d['entradasHoy'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (lista.isEmpty) return const Vacio('Todavía no entró nadie hoy.', icono: Icons.door_front_door_outlined);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 330),
      child: ListView.separated(
        shrinkWrap: true,
        itemCount: lista.length,
        separatorBuilder: (_, _) => const Divider(),
        itemBuilder: (c, i) {
          final e = lista[i];
          final n = aInt(e['numeroEntrada']);
          return ListTile(
            dense: true,
            leading: Foto(archivoId: e['fotoId'] as int?, nombre: e['nombre'] ?? '', tamano: 36),
            title: Text(e['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
            subtitle: Text(hora(e['hora'])),
            trailing: _ChipEntrada(n),
            onTap: () => context.push('/usuarios/${e['usuarioId']}'),
          );
        },
      ),
    );
  }

  Widget _enTurno(Map<String, dynamic> d) {
    final lista = (d['enTurno'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (lista.isEmpty) return const Vacio('Nadie del personal marcó entrada.', icono: Icons.no_accounts_outlined);
    return Column(children: [
      for (final p in lista)
        ListTile(
          dense: true,
          leading: Foto(archivoId: p['fotoId'] as int?, nombre: p['nombre'] ?? '', tamano: 36),
          title: Text(p['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
          subtitle: Text('${p['categoria'] ?? ''} · desde ${hora(p['desde'])}'),
          trailing: const Icon(Icons.circle, color: VG.aqua, size: 12, semanticLabel: 'En turno'),
          onTap: () => context.push('/personal/${p['personalId']}'),
        ),
    ]);
  }

  Widget _fallas(Map<String, dynamic> d) {
    final lista = (d['fallas'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (lista.isEmpty) return const Vacio('Sin fallas pendientes.', icono: Icons.check_circle_outline);
    return Column(children: [
      for (final f in lista.take(5))
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.warning_amber_rounded, color: colorPrioridad(f['prioridad']?.toString())),
          title: Text('${f['codigo']} · ${f['titulo']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: VG.cuerpo(peso: FontWeight.w600)),
          subtitle: Text('${f['area'] ?? ''} · ${haceCuanto(f['fechaReporte'])}'),
          trailing: Etiqueta(textoEstado(f['estado']?.toString()), color: colorEstado(f['estado']?.toString())),
          onTap: () => context.push('/mantenimiento/${f['id']}'),
        ),
    ]);
  }
}

class _ChipEntrada extends StatelessWidget {
  const _ChipEntrada(this.n);

  final int n;

  @override
  Widget build(BuildContext context) {
    final lleno = n >= 3;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: lleno ? VG.fucsia : const Color(0xFFEFEAFB), borderRadius: BorderRadius.circular(8)),
      child: Text('$n/3', semanticsLabel: 'Entrada $n de 3', style: VG.cuerpo(size: 12.5, peso: FontWeight.w800, color: lleno ? Colors.white : VG.indigo)),
    );
  }
}

/// «● En vivo · última lectura HH:mm:ss».
class _EnVivo extends StatefulWidget {
  const _EnVivo({required this.lectura, required this.conError});

  final DateTime? lectura;
  final bool conError;

  @override
  State<_EnVivo> createState() => _EnVivoState();
}

class _EnVivoState extends State<_EnVivo> with SingleTickerProviderStateMixin {
  late final _pulso = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);

  @override
  void dispose() {
    _pulso.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.conError ? VG.rojo : VG.aquaOscuro;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: VG.borde)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        FadeTransition(
          opacity: Tween(begin: .35, end: 1.0).animate(_pulso),
          child: Icon(Icons.circle, size: 10, color: widget.conError ? VG.rojo : VG.aqua),
        ),
        const SizedBox(width: 8),
        Text(widget.conError ? 'Sin conexión' : 'En vivo', style: VG.cuerpo(size: 13, color: color, peso: FontWeight.w800)),
        const SizedBox(width: 8),
        Text('última lectura ${hora(widget.lectura, segundos: true)}', style: VG.cuerpo(size: 13, color: VG.gris)),
      ]),
    );
  }
}
