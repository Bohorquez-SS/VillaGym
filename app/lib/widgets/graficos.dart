import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/formato.dart';
import '../nucleo/tema.dart';

/// Barras verticales simples (una serie).
class GraficoBarras extends StatelessWidget {
  const GraficoBarras({
    super.key,
    required this.etiquetas,
    required this.valores,
    this.color = VG.fucsia,
    this.alto = 240,
    this.resaltarUltima = false,
    this.formatoValor,
    this.cadaCuantasEtiquetas = 1,
    this.descripcion,
  });

  final List<String> etiquetas;
  final List<num> valores;
  final Color color;
  final double alto;
  final bool resaltarUltima;
  final String Function(num)? formatoValor;
  final int cadaCuantasEtiquetas;

  /// Texto para lectores de pantalla.
  final String? descripcion;

  @override
  Widget build(BuildContext context) {
    final maximo = valores.isEmpty ? 0 : valores.reduce((a, b) => a > b ? a : b);
    final techo = maximo <= 0 ? 4.0 : (maximo * 1.2).ceilToDouble();
    final fmt = formatoValor ?? (v) => numero(v);
    return Semantics(
      label: descripcion ?? [for (var i = 0; i < valores.length; i++) '${etiquetas[i]}: ${fmt(valores[i])}'].join(', '),
      child: SizedBox(
        height: alto,
        child: BarChart(
          BarChartData(
            maxY: techo,
            alignment: BarChartAlignment.spaceAround,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: _intervalo(techo),
              getDrawingHorizontalLine: (_) => const FlLine(color: VG.borde, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 40,
                  interval: _intervalo(techo),
                  getTitlesWidget: (v, meta) => v == meta.max
                      ? const SizedBox.shrink()
                      : SideTitleWidget(meta: meta, child: Text(_corto(v), style: VG.cuerpo(size: 11, color: VG.gris))),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  getTitlesWidget: (v, meta) {
                    final i = v.toInt();
                    if (i < 0 || i >= etiquetas.length || (i % cadaCuantasEtiquetas != 0 && i != etiquetas.length - 1)) {
                      return const SizedBox.shrink();
                    }
                    return SideTitleWidget(meta: meta, child: Text(etiquetas[i], style: VG.cuerpo(size: 11, color: VG.gris)));
                  },
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => VG.indigo,
                tooltipBorderRadius: BorderRadius.circular(8),
                getTooltipItem: (g, _, rod, _) => BarTooltipItem(
                  '${etiquetas[g.x]}\n${fmt(rod.toY)}',
                  VG.cuerpo(color: Colors.white, peso: FontWeight.w700, size: 12),
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < valores.length; i++)
                BarChartGroupData(x: i, barRods: [
                  BarChartRodData(
                    toY: valores[i].toDouble(),
                    width: math.max(6, math.min(26, 420 / math.max(1, valores.length))),
                    color: resaltarUltima && i == valores.length - 1 ? color : color.withValues(alpha: resaltarUltima ? .55 : 1),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                  ),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dos series (ingresos y egresos por mes).
class GraficoDobleBarra extends StatelessWidget {
  const GraficoDobleBarra({super.key, required this.etiquetas, required this.a, required this.b, this.colorA = VG.verde, this.colorB = VG.fucsia, this.nombreA = 'Ingresos', this.nombreB = 'Egresos', this.alto = 260});

  final List<String> etiquetas;
  final List<num> a, b;
  final Color colorA, colorB;
  final String nombreA, nombreB;
  final double alto;

  @override
  Widget build(BuildContext context) {
    final maximo = [...a, ...b, 0].reduce((x, y) => x > y ? x : y);
    final techo = maximo <= 0 ? 100.0 : (maximo * 1.15).ceilToDouble();
    return Column(children: [
      Semantics(
        label: [for (var i = 0; i < etiquetas.length; i++) '${etiquetas[i]}: $nombreA ${bs(a[i])}, $nombreB ${bs(b[i])}'].join('. '),
        child: SizedBox(
          height: alto,
          child: BarChart(BarChartData(
            maxY: techo,
            gridData: FlGridData(
              drawVerticalLine: false,
              horizontalInterval: _intervalo(techo),
              getDrawingHorizontalLine: (_) => const FlLine(color: VG.borde, strokeWidth: 1),
            ),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 48,
                  interval: _intervalo(techo),
                  getTitlesWidget: (v, meta) => v == meta.max
                      ? const SizedBox.shrink()
                      : SideTitleWidget(meta: meta, child: Text(_corto(v), style: VG.cuerpo(size: 11, color: VG.gris))),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  getTitlesWidget: (v, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(v.toInt() < etiquetas.length ? etiquetas[v.toInt()] : '', style: VG.cuerpo(size: 11.5, color: VG.gris)),
                  ),
                ),
              ),
            ),
            barTouchData: BarTouchData(
              touchTooltipData: BarTouchTooltipData(
                getTooltipColor: (_) => VG.indigo,
                getTooltipItem: (g, _, rod, i) => BarTooltipItem(
                  '${i == 0 ? nombreA : nombreB}: ${bs(rod.toY)}',
                  VG.cuerpo(color: Colors.white, peso: FontWeight.w700, size: 12),
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < etiquetas.length; i++)
                BarChartGroupData(x: i, barsSpace: 4, barRods: [
                  BarChartRodData(toY: a[i].toDouble(), width: 14, color: colorA, borderRadius: const BorderRadius.vertical(top: Radius.circular(5))),
                  BarChartRodData(toY: b[i].toDouble(), width: 14, color: colorB, borderRadius: const BorderRadius.vertical(top: Radius.circular(5))),
                ]),
            ],
          )),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 16, children: [Leyenda(colorA, nombreA), Leyenda(colorB, nombreB)]),
    ]);
  }
}

/// Dona con leyenda (fallas por estado, gastos por categoría).
class GraficoDona extends StatelessWidget {
  const GraficoDona({super.key, required this.partes, this.alto = 200, this.formato, this.centro});

  /// (nombre, valor, color)
  final List<(String, num, Color)> partes;
  final double alto;
  final String Function(num)? formato;
  final String? centro;

  @override
  Widget build(BuildContext context) {
    final fmt = formato ?? (v) => numero(v);
    final total = partes.fold<num>(0, (s, p) => s + p.$2);
    final leyenda = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in partes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 11, height: 11, decoration: BoxDecoration(color: p.$3, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 8),
              Flexible(child: Text(p.$1, style: VG.cuerpo(size: 13))),
              const SizedBox(width: 8),
              Text(fmt(p.$2), style: VG.cuerpo(size: 13, peso: FontWeight.w700)),
              if (total > 0) Text('  ${(p.$2 * 100 / total).round()}%', style: VG.cuerpo(size: 12, color: VG.gris)),
            ]),
          ),
      ],
    );
    final dona = SizedBox(
      width: alto,
      height: alto,
      child: Stack(alignment: Alignment.center, children: [
        PieChart(PieChartData(
          sectionsSpace: 2,
          centerSpaceRadius: alto * .3,
          sections: total <= 0
              ? [PieChartSectionData(value: 1, color: VG.borde, showTitle: false, radius: alto * .17)]
              : [
                  for (final p in partes)
                    if (p.$2 > 0) PieChartSectionData(value: p.$2.toDouble(), color: p.$3, showTitle: false, radius: alto * .17),
                ],
        )),
        if (centro != null)
          Text(centro!, textAlign: TextAlign.center, style: VG.cifra(size: alto * .11)),
      ]),
    );
    return Semantics(
      label: partes.map((p) => '${p.$1}: ${fmt(p.$2)}').join(', '),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 420) return Column(children: [dona, const SizedBox(height: 12), leyenda]);
        return Row(children: [dona, const SizedBox(width: 22), Flexible(child: leyenda)]);
      }),
    );
  }
}

/// Barras horizontales (personal por categoría, asistencia por día de la semana…).
class BarrasHorizontales extends StatelessWidget {
  const BarrasHorizontales({super.key, required this.filas, this.color = VG.aqua, this.formato});

  final List<(String, num)> filas;
  final Color color;
  final String Function(num)? formato;

  @override
  Widget build(BuildContext context) {
    final maximo = filas.isEmpty ? 1 : filas.map((f) => f.$2).reduce((a, b) => a > b ? a : b);
    final fmt = formato ?? (v) => numero(v);
    return Column(children: [
      for (final f in filas)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Semantics(
            label: '${f.$1}: ${fmt(f.$2)}',
            child: ExcludeSemantics(
              child: Row(children: [
                SizedBox(width: 130, child: Text(f.$1, style: VG.cuerpo(size: 13, peso: FontWeight.w600), overflow: TextOverflow.ellipsis)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: maximo <= 0 ? 0 : f.$2 / maximo,
                      minHeight: 12,
                      color: color,
                      backgroundColor: const Color(0xFFF1EEFA),
                    ),
                  ),
                ),
                SizedBox(width: 64, child: Text(fmt(f.$2), textAlign: TextAlign.right, style: VG.cuerpo(size: 13, peso: FontWeight.w700))),
              ]),
            ),
          ),
        ),
    ]);
  }
}

class Leyenda extends StatelessWidget {
  const Leyenda(this.color, this.texto, {super.key});

  final Color color;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 11, height: 11, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(texto, style: VG.cuerpo(size: 12.5, color: VG.gris, peso: FontWeight.w600)),
      ]);
}

double _intervalo(double techo) {
  if (techo <= 5) return 1;
  final bruto = techo / 4;
  final p = math.pow(10, (math.log(bruto) / math.ln10).floor()).toDouble();
  final n = bruto / p;
  return (n <= 1 ? 1 : n <= 2 ? 2 : n <= 5 ? 5 : 10) * p;
}

String _corto(double v) {
  if (v >= 1000000) return '${numero(v / 1000000, decimales: 1)} M';
  if (v >= 10000) return '${numero(v / 1000, decimales: 0)} mil';
  return numero(v, decimales: 0);
}
