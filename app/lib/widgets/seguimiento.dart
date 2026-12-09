import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/formato.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';

// Piezas del seguimiento físico y de las rutinas que comparten la app del socio
// y la del instructor (así ambos ven exactamente lo mismo).

/// Color de la categoría del IMC (OMS).
Color colorImc(String? categoria) => switch (categoria) {
      'Normal' => VG.verde,
      'Sobrepeso' => VG.amarilloTexto,
      'Obesidad' => VG.rojo,
      'Bajo peso' => VG.violeta,
      _ => VG.gris,
    };

/// Una métrica que se puede graficar a partir de las mediciones.
class Metrica {
  const Metrica(this.clave, this.nombre, this.unidad, {this.decimales = 1, this.bajarEsBueno = true});

  final String clave, nombre, unidad;
  final int decimales;

  /// Para colorear la diferencia: bajar de peso es bueno, subir el brazo también.
  final bool bajarEsBueno;

  static const peso = Metrica('pesoKg', 'Peso', 'kg');
  static const imc = Metrica('imc', 'IMC', '', decimales: 1);
  static const grasa = Metrica('grasaPct', '% grasa', '%');
  static const pecho = Metrica('pechoCm', 'Pecho', 'cm', bajarEsBueno: false);
  static const cintura = Metrica('cinturaCm', 'Cintura', 'cm');
  static const cadera = Metrica('caderaCm', 'Cadera', 'cm');
  static const brazo = Metrica('brazoCm', 'Brazo', 'cm', bajarEsBueno: false);
  static const pierna = Metrica('piernaCm', 'Pierna', 'cm', bajarEsBueno: false);

  static const todas = [peso, imc, grasa, cintura, cadera, pecho, brazo, pierna];

  String valor(Object? v) {
    final d = aDouble(v) ?? 0;
    return '${numero(double.parse(d.toStringAsFixed(decimales)))}${unidad.isEmpty ? '' : ' $unidad'}';
  }

  /// Puntos (fecha, valor) de las mediciones que tienen esta métrica.
  List<(DateTime, double)> puntos(List<Map<String, dynamic>> mediciones) => [
        for (final m in mediciones)
          if (aDouble(m[clave]) != null && leerFecha(m['fecha']) != null) (leerFecha(m['fecha'])!, aDouble(m[clave])!),
      ];
}

/// Gráfico de línea de una métrica en el tiempo.
class GraficoLinea extends StatelessWidget {
  const GraficoLinea({super.key, required this.puntos, required this.metrica, this.alto = 220, this.color = VG.fucsia, this.objetivo});

  final List<(DateTime, double)> puntos;
  final Metrica metrica;
  final double alto;
  final Color color;

  /// Línea punteada con la meta (si hay una).
  final double? objetivo;

  @override
  Widget build(BuildContext context) {
    if (puntos.length < 2) {
      return SizedBox(
        height: alto * .5,
        child: Center(
          child: Text(puntos.isEmpty ? 'Todavía no hay datos de ${metrica.nombre.toLowerCase()}.' : 'Con dos mediciones verás tu evolución aquí.',
              textAlign: TextAlign.center, style: VG.cuerpo(color: VG.gris)),
        ),
      );
    }
    final inicio = puntos.first.$1;
    double x(DateTime d) => d.difference(inicio).inDays.toDouble();
    final valores = [...puntos.map((p) => p.$2), ?objetivo];
    var minY = valores.reduce(math.min), maxY = valores.reduce(math.max);
    final margen = math.max((maxY - minY) * .25, 1.0);
    minY = (minY - margen).floorToDouble();
    maxY = (maxY + margen).ceilToDouble();
    final maxX = math.max(x(puntos.last.$1), 1.0);

    return Semantics(
      label: '${metrica.nombre}: ${puntos.map((p) => '${fecha(p.$1)} ${metrica.valor(p.$2)}').join(', ')}',
      child: SizedBox(
        height: alto,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: maxX,
            minY: minY,
            maxY: maxY,
            gridData: FlGridData(
              drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => const FlLine(color: VG.borde, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            extraLinesData: objetivo == null
                ? null
                : ExtraLinesData(horizontalLines: [
                    HorizontalLine(
                      y: objetivo!,
                      color: VG.aquaOscuro,
                      strokeWidth: 1.5,
                      dashArray: [6, 4],
                      label: HorizontalLineLabel(
                        show: true,
                        alignment: Alignment.topRight,
                        style: VG.cuerpo(size: 11, color: VG.aquaOscuro, peso: FontWeight.w700),
                        labelResolver: (_) => 'Meta ${metrica.valor(objetivo)}',
                      ),
                    ),
                  ]),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  getTitlesWidget: (v, meta) => v == meta.max || v == meta.min
                      ? const SizedBox.shrink()
                      : SideTitleWidget(meta: meta, child: Text(numero(v.round()), style: VG.cuerpo(size: 11, color: VG.gris))),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
                  interval: math.max(maxX / 3, 1),
                  getTitlesWidget: (v, meta) {
                    final d = inicio.add(Duration(days: v.round()));
                    return SideTitleWidget(meta: meta, child: Text('${d.day} ${mesesCortos[d.month - 1]}', style: VG.cuerpo(size: 11, color: VG.gris)));
                  },
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => VG.indigo,
                tooltipBorderRadius: BorderRadius.circular(8),
                getTooltipItems: (spots) => [
                  for (final s in spots)
                    LineTooltipItem(
                      '${metrica.valor(s.y)}\n',
                      VG.cuerpo(color: Colors.white, peso: FontWeight.w800),
                      children: [
                        TextSpan(text: fecha(inicio.add(Duration(days: s.x.round()))), style: VG.cuerpo(color: Colors.white70, size: 12)),
                      ],
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [for (final p in puntos) FlSpot(x(p.$1), p.$2)],
                isCurved: true,
                preventCurveOverShooting: true,
                color: color,
                barWidth: 3,
                dotData: FlDotData(
                  getDotPainter: (_, _, _, _) => FlDotCirclePainter(radius: 4, color: Colors.white, strokeWidth: 2.5, strokeColor: color),
                ),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [color.withValues(alpha: .22), color.withValues(alpha: 0)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Primera medición frente a la última: «68,4 kg → 64,3 kg (−4,1 kg)».
class Comparacion extends StatelessWidget {
  const Comparacion({super.key, required this.metrica, required this.puntos});

  final Metrica metrica;
  final List<(DateTime, double)> puntos;

  @override
  Widget build(BuildContext context) {
    if (puntos.length < 2) return const SizedBox.shrink();
    final dif = puntos.last.$2 - puntos.first.$2;
    final bueno = dif == 0 ? null : (dif < 0) == metrica.bajarEsBueno;
    final color = bueno == null ? VG.gris : (bueno ? VG.verde : VG.rojo);
    final signo = dif > 0 ? '+' : (dif < 0 ? '−' : '');
    return Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('${metrica.valor(puntos.first.$2)} → ${metrica.valor(puntos.last.$2)}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
      Etiqueta('$signo${metrica.valor(dif.abs())}', color: color, icono: dif < 0 ? Icons.trending_down : (dif > 0 ? Icons.trending_up : Icons.trending_flat)),
      Text('desde el ${fecha(puntos.first.$1)}', style: VG.cuerpo(size: 12.5, color: VG.gris)),
    ]);
  }
}

/// Formulario de una medición (lo usan el socio y el instructor). Devuelve el JSON o null.
Future<Map<String, dynamic>?> pedirMedicion(BuildContext context, {required bool oficial, Map<String, dynamic>? ultima}) {
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _FormMedicion(oficial: oficial, ultima: ultima),
  );
}

class _FormMedicion extends StatefulWidget {
  const _FormMedicion({required this.oficial, this.ultima});

  final bool oficial;
  final Map<String, dynamic>? ultima;

  @override
  State<_FormMedicion> createState() => _FormMedicionState();
}

class _FormMedicionState extends State<_FormMedicion> {
  final _form = GlobalKey<FormState>();
  final _c = <String, TextEditingController>{};
  final _nota = TextEditingController();
  DateTime _fecha = DateTime.now();
  bool _medidas = false;

  static const _rangos = {
    'pesoKg': (20.0, 350.0),
    'tallaCm': (100.0, 250.0),
    'grasaPct': (2.0, 70.0),
    'pechoCm': (40.0, 250.0),
    'cinturaCm': (40.0, 250.0),
    'caderaCm': (40.0, 250.0),
    'brazoCm': (10.0, 80.0),
    'piernaCm': (20.0, 120.0),
  };

  TextEditingController _ctrl(String k) => _c.putIfAbsent(k, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    _medidas = widget.oficial;
    // La talla casi no cambia: se propone la última conocida
    final t = widget.ultima?['tallaCm'];
    if (t != null) _ctrl('tallaCm').text = numero(aDouble(t));
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    _nota.dispose();
    super.dispose();
  }

  double? _leer(String k) {
    final t = _c[k]?.text.trim().replaceAll(',', '.') ?? '';
    return t.isEmpty ? null : double.tryParse(t);
  }

  String? _validar(String k, String? v, {bool requerido = false}) {
    final t = (v ?? '').trim().replaceAll(',', '.');
    if (t.isEmpty) return requerido ? 'Obligatorio.' : null;
    final n = double.tryParse(t);
    final (min, max) = _rangos[k]!;
    if (n == null) return 'Número no válido.';
    if (n < min || n > max) return 'Entre ${numero(min)} y ${numero(max)}.';
    return null;
  }

  Widget _campo(String k, String etiqueta, String unidad, {bool requerido = false}) => TextFormField(
        controller: _ctrl(k),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        decoration: InputDecoration(labelText: etiqueta, suffixText: unidad),
        validator: (v) => _validar(k, v, requerido: requerido),
      );

  void _guardar() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, {
      'fecha': isoFecha(_fecha),
      for (final k in _rangos.keys)
        if (_leer(k) != null) k: _leer(k),
      'nota': _nota.text.trim(),
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.oficial ? 'Medición oficial' : 'Registrar mi medición', style: VG.titulo(size: 22)),
            const SizedBox(height: 4),
            Text(
              widget.oficial ? 'Queda a tu nombre como instructor.' : 'Tu peso de hoy. Las medidas completas las toma tu instructor.',
              style: VG.cuerpo(color: VG.gris, size: 13),
            ),
            const SizedBox(height: 16),
            CampoFecha(
              etiqueta: 'Fecha',
              valor: _fecha,
              hasta: DateTime.now(),
              desde: DateTime.now().subtract(const Duration(days: 365)),
              alCambiar: (d) => setState(() => _fecha = d ?? DateTime.now()),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: _campo('pesoKg', 'Peso', 'kg', requerido: true)),
              const SizedBox(width: 12),
              Expanded(child: _campo('tallaCm', 'Talla', 'cm')),
            ]),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _medidas,
              onChanged: (v) => setState(() => _medidas = v),
              title: const Text('Agregar % de grasa y medidas'),
            ),
            if (_medidas) ...[
              Row(children: [
                Expanded(child: _campo('grasaPct', '% grasa', '%')),
                const SizedBox(width: 12),
                Expanded(child: _campo('cinturaCm', 'Cintura', 'cm')),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _campo('caderaCm', 'Cadera', 'cm')),
                const SizedBox(width: 12),
                Expanded(child: _campo('pechoCm', 'Pecho', 'cm')),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _campo('brazoCm', 'Brazo', 'cm')),
                const SizedBox(width: 12),
                Expanded(child: _campo('piernaCm', 'Pierna', 'cm')),
              ]),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _nota,
              maxLength: 300,
              decoration: const InputDecoration(labelText: 'Nota (opcional)'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(onPressed: _guardar, icon: const Icon(Icons.check), label: const Text('Guardar medición')),
          ]),
        ),
      ),
    );
  }
}

/// Fila del historial de mediciones.
class FilaMedicion extends StatelessWidget {
  const FilaMedicion({super.key, required this.m, this.alBorrar});

  final Map<String, dynamic> m;
  final VoidCallback? alBorrar;

  @override
  Widget build(BuildContext context) {
    final oficial = m['origen'] == 'instructor';
    final medidas = [
      for (final x in [Metrica.grasa, Metrica.cintura, Metrica.cadera, Metrica.pecho, Metrica.brazo, Metrica.pierna])
        if (m[x.clave] != null) '${x.nombre} ${x.valor(m[x.clave])}',
    ];
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: CircleAvatar(
        backgroundColor: oficial ? const Color(0xFFEFEAFB) : const Color(0xFFE6F7F4),
        child: Icon(oficial ? Icons.verified_outlined : Icons.person_outline, color: oficial ? VG.violeta : VG.aquaOscuro, size: 20),
      ),
      title: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(Metrica.peso.valor(m['pesoKg']), style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo)),
        if (m['imc'] != null) Etiqueta('IMC ${numero(aDouble(m['imc']))} · ${m['categoriaImc']}', color: colorImc(m['categoriaImc']?.toString())),
      ]),
      subtitle: Text(
        [
          '${fecha(m['fecha'])} · ${oficial ? 'Oficial (${m['instructor'] ?? 'instructor'})' : 'Registrada por ti'}',
          if (medidas.isNotEmpty) medidas.join(' · '),
          if ((m['nota'] ?? '').toString().isNotEmpty) '«${m['nota']}»',
        ].join('\n'),
        style: VG.cuerpo(size: 12.5, color: VG.gris),
      ),
      isThreeLine: medidas.isNotEmpty || (m['nota'] ?? '').toString().isNotEmpty,
      trailing: alBorrar == null ? null : IconButton(tooltip: 'Borrar', onPressed: alBorrar, icon: const Icon(Icons.delete_outline)),
    );
  }
}

/// Tarjeta de un ejercicio de la rutina, con temporizador de descanso.
class TarjetaEjercicio extends StatelessWidget {
  const TarjetaEjercicio({super.key, required this.e, this.numeroOrden});

  final Map<String, dynamic> e;
  final int? numeroOrden;

  @override
  Widget build(BuildContext context) {
    final descanso = e['descansoSeg'] == null ? null : aInt(e['descansoSeg']);
    final peso = e['pesoKg'] == null ? null : '${numero(aDouble(e['pesoKg']))} kg';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: VG.indigo, borderRadius: BorderRadius.circular(10)),
            child: Text('${numeroOrden ?? e['orden']}', style: VG.cifra(size: 16, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e['nombre']?.toString() ?? '', style: VG.cuerpo(size: 15.5, peso: FontWeight.w800, color: VG.indigo)),
              Text(e['grupo']?.toString() ?? '', style: VG.cuerpo(size: 12, color: VG.gris)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                Etiqueta('${e['series']} × ${e['repeticiones']}', color: VG.fucsia, icono: Icons.repeat),
                if (peso != null) Etiqueta(peso, color: VG.violeta, icono: Icons.fitness_center),
              ]),
              if ((e['nota'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(e['nota'].toString(), style: VG.cuerpo(size: 13, color: VG.texto)),
              ],
              if ((e['descripcion'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(e['descripcion'].toString(), style: VG.cuerpo(size: 12.5, color: VG.gris)),
              ],
            ]),
          ),
          if (descanso != null && descanso > 0)
            TextButton(
              onPressed: () => contarDescanso(context, descanso, e['nombre']?.toString() ?? ''),
              style: TextButton.styleFrom(foregroundColor: VG.aquaOscuro, padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.timer_outlined),
                Text(descanso >= 60 && descanso % 60 == 0 ? '${descanso ~/ 60} min' : '$descanso s', style: VG.cuerpo(size: 12, peso: FontWeight.w700, color: VG.aquaOscuro)),
              ]),
            ),
        ]),
      ),
    );
  }
}

/// Cuenta regresiva del descanso entre series.
Future<void> contarDescanso(BuildContext context, int segundos, String ejercicio) {
  return showDialog<void>(context: context, builder: (_) => _Descanso(segundos: segundos, ejercicio: ejercicio));
}

class _Descanso extends StatefulWidget {
  const _Descanso({required this.segundos, required this.ejercicio});

  final int segundos;
  final String ejercicio;

  @override
  State<_Descanso> createState() => _DescansoState();
}

class _DescansoState extends State<_Descanso> {
  late int _quedan = widget.segundos;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_quedan <= 1) {
        _t?.cancel();
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.alert);
        if (mounted) Navigator.pop(context);
        return;
      }
      setState(() => _quedan--);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _quedan ~/ 60, s = _quedan % 60;
    return AlertDialog(
      title: Text('Descanso', textAlign: TextAlign.center, style: VG.titulo(size: 22)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(widget.ejercicio, textAlign: TextAlign.center, style: VG.cuerpo(color: VG.gris)),
        const SizedBox(height: 18),
        SizedBox(
          width: 150,
          height: 150,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(value: _quedan / widget.segundos, strokeWidth: 10, color: VG.fucsia, backgroundColor: VG.borde),
            Center(
              child: Semantics(
                liveRegion: true,
                child: Text('$m:${s.toString().padLeft(2, '0')}', style: VG.cifra(size: 40)),
              ),
            ),
          ]),
        ),
      ]),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(onPressed: () => setState(() => _quedan += 15), child: const Text('+15 s')),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Seguir')),
      ],
    );
  }
}

/// Selector de la sensación al terminar un día (1 muy difícil … 5 muy fácil).
Future<int?> pedirSensacion(BuildContext context, int dia) {
  const caras = [
    (1, Icons.sentiment_very_dissatisfied, 'Muy duro'),
    (2, Icons.sentiment_dissatisfied, 'Duro'),
    (3, Icons.sentiment_neutral, 'Normal'),
    (4, Icons.sentiment_satisfied, 'Fácil'),
    (5, Icons.sentiment_very_satisfied, 'Muy fácil'),
  ];
  return showDialog<int>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('¡Día $dia terminado!'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('¿Cómo te sentiste? Ayuda a tu instructor a ajustar la rutina.', style: VG.cuerpo(color: VG.gris)),
        const SizedBox(height: 16),
        Wrap(alignment: WrapAlignment.center, spacing: 4, runSpacing: 8, children: [
          for (final (v, icono, texto) in caras)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.pop(c, v),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icono, size: 38, color: [VG.rojo, VG.fucsia, VG.amarilloTexto, VG.aquaOscuro, VG.verde][v - 1]),
                  const SizedBox(height: 4),
                  Text(texto, style: VG.cuerpo(size: 12)),
                ]),
              ),
            ),
        ]),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c, 0), child: const Text('Omitir'))],
    ),
  );
}

/// Texto de la sensación guardada.
String textoSensacion(Object? v) => switch (aInt(v)) {
      1 => 'Muy duro',
      2 => 'Duro',
      3 => 'Normal',
      4 => 'Fácil',
      5 => 'Muy fácil',
      _ => '',
    };

/// Barra de avance de una meta.
class TarjetaMeta extends StatelessWidget {
  const TarjetaMeta({super.key, required this.meta, this.alCancelar});

  final Map<String, dynamic> meta;
  final VoidCallback? alCancelar;

  @override
  Widget build(BuildContext context) {
    final avance = meta['avance'] == null ? 0.0 : aDouble(meta['avance']);
    final unidad = meta['unidad']?.toString() ?? '';
    String v(Object? x) => x == null ? '—' : '${numero(aDouble(x))} $unidad';
    final estado = meta['estado']?.toString();
    final color = estado == 'cumplida' ? VG.verde : (estado == 'cancelada' ? VG.gris : VG.fucsia);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(meta['nombre']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo))),
          if (estado != 'activa') Etiqueta(estado == 'cumplida' ? '¡Cumplida!' : 'Cancelada', color: color),
          if (estado == 'activa' && alCancelar != null) IconButton(tooltip: 'Cancelar meta', onPressed: alCancelar, icon: const Icon(Icons.close, size: 20)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: avance, minHeight: 10, color: color, backgroundColor: VG.borde),
        ),
        const SizedBox(height: 6),
        Text(
          'Inicio ${v(meta['valorInicial'])} · ahora ${v(meta['valorActual'])} · meta ${v(meta['valorObjetivo'])}'
          '${meta['fechaLimite'] == null ? '' : ' · hasta el ${fecha(meta['fechaLimite'])}'}',
          style: VG.cuerpo(size: 12.5, color: VG.gris),
        ),
      ]),
    );
  }
}
