import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../nucleo/api.dart';
import '../nucleo/config.dart';
import '../nucleo/formato.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/graficos.dart';
import 'finanzas.dart' show colorHex;

List<Map<String, dynamic>> _lista(Object? v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
Map<String, dynamic> _mapa(Object? v) => v == null ? {} : Map<String, dynamic>.from(v as Map);

String _diaSemana(Object? f) {
  final d = leerFecha(f);
  return d == null ? '' : diasSemana[d.weekday - 1];
}

/// Reporte mensual (solo administración), con impresión / PDF.
class PantallaReporte extends StatefulWidget {
  const PantallaReporte({super.key});

  @override
  State<PantallaReporte> createState() => _PantallaReporteState();
}

class _PantallaReporteState extends State<PantallaReporte> {
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _r;
  Object? _error;
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final r = await api.getMapa('/api/informes/mensual', {'mes': isoMes(_mes)});
      if (mounted) {
        setState(() {
          _r = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
    if (mounted) setState(() => _cargando = false);
  }

  void _mover(int n) {
    final nuevo = DateTime(_mes.year, _mes.month + n);
    if (nuevo.isAfter(DateTime.now())) return;
    _mes = nuevo;
    _cargar();
  }

  Future<void> _imprimir() async {
    try {
      final bytes = await generarReportePdf(_r!);
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'reporte-${isoMes(_mes)}.pdf');
    } catch (e) {
      avisar('No se pudo generar el PDF: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    final esActual = isoMes(_mes) == isoMes(DateTime.now());
    return Contenido(maxAncho: 1150, alRefrescar: _cargar, children: [
      Cabecera('Reporte mensual', subtitulo: mayuscula(nombreMes(isoMes(_mes))), acciones: [
        IconButton.outlined(tooltip: 'Mes anterior', onPressed: () => _mover(-1), icon: const Icon(Icons.chevron_left)),
        IconButton.outlined(tooltip: 'Mes siguiente', onPressed: esActual ? null : () => _mover(1), icon: const Icon(Icons.chevron_right)),
        FilledButton.icon(onPressed: r == null ? null : _imprimir, icon: const Icon(Icons.print_outlined), label: const Text('Imprimir / Guardar PDF')),
      ]),
      if (r == null)
        (_error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando())
      else ...[
        if (_cargando) const LinearProgressIndicator(),
        _encabezado(r),
        separador,
        _finanzas(_mapa(r['finanzas'])),
        separador,
        _socios(_mapa(r['socios'])),
        separador,
        _asistencia(_mapa(r['asistencia'])),
        separador,
        _personal(_mapa(r['personal'])),
        separador,
        _opinion(_mapa(r['personal']), _mapa(r['sugerencias'])),
        separador,
        _mantenimiento(_mapa(r['mantenimiento'])),
      ],
    ]);
  }

  Widget _encabezado(Map<String, dynamic> r) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: const Border(bottom: BorderSide(color: VG.fucsia, width: 3)),
        ),
        child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 16, runSpacing: 8, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Reporte de ${nombreMes(r['mes'])}', style: VG.titulo(size: 24)),
            Text('Del ${fecha(r['mes'])} al ${fecha(r['hasta'])}${r['enCurso'] == true ? ' (mes en curso)' : ''}', style: VG.cuerpo(color: VG.gris)),
          ]),
          Text('Generado el ${fechaHora(r['generado'])}${r['generadoPor'] == null ? '' : ' por ${r['generadoPor']}'}', style: VG.cuerpo(color: VG.gris, size: 13)),
        ]),
      );

  Widget _tabla(List<String> columnas, List<List<String>> filas, {List<bool>? numericas}) {
    if (filas.isEmpty) return const Vacio('Sin datos este mes.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 40,
        dataRowMinHeight: 38,
        dataRowMaxHeight: 52,
        headingTextStyle: VG.cuerpo(size: 12.5, color: VG.gris, peso: FontWeight.w700),
        columns: [
          for (var i = 0; i < columnas.length; i++) DataColumn(label: Text(columnas[i]), numeric: numericas != null && numericas[i]),
        ],
        rows: [for (final f in filas) DataRow(cells: [for (final c in f) DataCell(Text(c))])],
      ),
    );
  }

  Widget _finanzas(Map<String, dynamic> f) {
    final cats = _lista(f['porCategoria']);
    return Tarjeta(
      titulo: 'Finanzas',
      icono: Icons.account_balance_wallet_outlined,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RejillaKpis(maxColumnas: 4, hijos: [
          Kpi(titulo: 'Ingresos', valor: bs(f['ingresos']), color: VG.verde, sub: Text('mes anterior ${bs(f['ingresosAnterior'])}')),
          Kpi(titulo: 'Egresos', valor: bs(f['egresos']), color: VG.fucsia, sub: Text('mes anterior ${bs(f['egresosAnterior'])}')),
          Kpi(titulo: 'Balance', valor: bs(f['balance']), color: (aDouble(f['balance']) ?? 0) >= 0 ? VG.aquaOscuro : VG.rojo),
          Kpi(titulo: 'Anulados', valor: numero(f['anulados']), color: VG.gris, sub: const Text('movimientos')),
        ]),
        const SizedBox(height: 12),
        _tabla(
          ['Tipo', 'Categoría', 'Movimientos', 'Total'],
          [for (final c in cats) [c['tipo'] == 'ingreso' ? 'Ingreso' : 'Egreso', c['nombre'] ?? '', '${c['cantidad']}', bs(c['total'])]],
          numericas: [false, false, true, true],
        ),
        if (cats.any((c) => c['tipo'] == 'egreso')) ...[
          const SizedBox(height: 12),
          GraficoDona(
            alto: 160,
            formato: bs,
            partes: [
              for (final c in cats.where((c) => c['tipo'] == 'egreso')) (c['nombre']?.toString() ?? '', aDouble(c['total']) ?? 0, colorHex(_colorCategoria(c['categoria']))),
            ],
          ),
        ],
      ]),
    );
  }

  static String _colorCategoria(Object? c) => switch (c) {
        'sueldo' => '#160B33',
        'alquiler' => '#F43F5E',
        'servicios' => '#F5B700',
        'mantenimiento' => '#8B5CF6',
        'compras' => '#00C2A8',
        _ => '#6B6585',
      };

  Widget _socios(Map<String, dynamic> s) {
    final nuevos = _lista(s['nuevos']);
    final noRenovaron = _lista(s['noRenovaron']);
    final planes = _lista(s['porPlan']);
    return Tarjeta(
      titulo: 'Socios y mensualidades',
      icono: Icons.groups,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RejillaKpis(maxColumnas: 4, hijos: [
          Kpi(titulo: 'Socios nuevos', valor: numero(nuevos.length), color: VG.fucsia),
          Kpi(titulo: 'Pagos', valor: numero(s['pagos']), color: VG.violeta, sub: Text(bs(s['cobrado']))),
          Kpi(titulo: 'Al día al cierre', valor: numero(s['alDiaAlCierre']), color: VG.verde),
          Kpi(titulo: 'No renovaron', valor: numero(noRenovaron.length), color: VG.rojo),
        ]),
        const SizedBox(height: 12),
        Text('Pagos por plan', style: VG.titulo(size: 16, peso: FontWeight.w800)),
        _tabla(['Plan', 'Pagos', 'Total'], [for (final p in planes) [p['plan'] ?? '', '${p['cantidad']}', bs(p['total'])]], numericas: [false, true, true]),
        const SizedBox(height: 12),
        DosColumnas(
          flexIzq: 1,
          flexDer: 1,
          izquierda: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Socios nuevos', style: VG.titulo(size: 16, peso: FontWeight.w800)),
            _tabla(['Código', 'Nombre', 'Registro'], [for (final n in nuevos) [n['codigo'] ?? '', n['nombre'] ?? '', fecha(n['fechaRegistro'])]]),
          ]),
          derecha: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('No renovaron', style: VG.titulo(size: 16, peso: FontWeight.w800)),
            _tabla(['Código', 'Nombre', 'Venció', 'Teléfono'],
                [for (final n in noRenovaron) [n['codigo'] ?? '', n['nombre'] ?? '', fecha(n['vencio']), n['telefono'] ?? '—']]),
          ]),
        ),
      ]),
    );
  }

  Widget _asistencia(Map<String, dynamic> a) {
    final dias = _lista(a['porDia']);
    final horas = _lista(a['porHora']);
    final pico = _mapa(a['diaPico']);
    final horaPico = _mapa(a['horaPico']);
    final constantes = _lista(a['masConstantes']);
    return Tarjeta(
      titulo: 'Asistencia',
      icono: Icons.login,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RejillaKpis(maxColumnas: 4, hijos: [
          Kpi(titulo: 'Entradas', valor: numero(a['entradas']), color: VG.fucsia, sub: Text('${a['diasConEntradas']} días con entradas')),
          Kpi(titulo: 'Socios distintos', valor: numero(a['sociosDistintos']), color: VG.violeta),
          Kpi(
            titulo: 'Día pico',
            valor: pico.isEmpty ? '—' : fecha(pico['fecha']).substring(0, 5),
            color: VG.amarilloTexto,
            sub: Text(pico.isEmpty ? 'sin entradas' : '${_diaSemana(pico['fecha'])} · ${pico['total']} entradas'),
          ),
          Kpi(
            titulo: 'Hora pico',
            valor: horaPico.isEmpty ? '—' : '${horaPico['hora']}:00',
            color: VG.aquaOscuro,
            sub: Text(horaPico.isEmpty ? '' : '${horaPico['total']} entradas'),
          ),
        ]),
        const SizedBox(height: 14),
        Text('Entradas por día', style: VG.titulo(size: 16, peso: FontWeight.w800)),
        GraficoBarras(
          etiquetas: [for (final d in dias) '${leerFecha(d['fecha'])!.day}'],
          valores: [for (final d in dias) aInt(d['total'])],
          alto: 200,
          cadaCuantasEtiquetas: esAngosto(context) ? 5 : 2,
        ),
        if (horas.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Entradas por hora', style: VG.titulo(size: 16, peso: FontWeight.w800)),
          GraficoBarras(etiquetas: [for (final h in horas) '${h['hora']}h'], valores: [for (final h in horas) aInt(h['total'])], color: VG.violeta, alto: 180),
        ],
        const SizedBox(height: 12),
        Text('Socios más constantes', style: VG.titulo(size: 16, peso: FontWeight.w800)),
        _tabla(['Código', 'Nombre', 'Entradas'], [for (final c in constantes) [c['codigo'] ?? '', c['nombre'] ?? '', '${c['total']}']], numericas: [false, false, true]),
      ]),
    );
  }

  Widget _personal(Map<String, dynamic> p) {
    final empleados = _lista(p['empleados']);
    return Tarjeta(
      titulo: 'Horas y sueldos del personal',
      icono: Icons.badge_outlined,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RejillaKpis(maxColumnas: 3, hijos: [
          Kpi(titulo: 'Sueldos pagados', valor: bs(p['totalSueldos']), color: VG.indigo3),
          Kpi(titulo: 'Evaluaciones', valor: numero(p['evaluaciones']), color: VG.violeta),
          Kpi(
            titulo: 'Promedio',
            valor: p['promedioEvaluaciones'] == null ? '—' : numero(aDouble(p['promedioEvaluaciones']), decimales: 1),
            color: VG.amarilloTexto,
            sub: Estrellas(aDouble(p['promedioEvaluaciones']), tamano: 13),
          ),
        ]),
        const SizedBox(height: 12),
        _tabla(
          ['Empleado', 'Categoría', 'Jornadas', 'Horas', 'Sueldo', 'Pagado'],
          [
            for (final e in empleados)
              [e['nombre'] ?? '', e['categoria'] ?? '', '${e['jornadas']}', numero(e['horas'], decimales: 1), bs(e['sueldoMensual']), e['sueldoPagado'] == null ? 'Pendiente' : bs(e['sueldoPagado'])],
          ],
          numericas: [false, false, true, true, true, false],
        ),
      ]),
    );
  }

  /// Calificación de los socios a los coaches y buzón de sugerencias del mes.
  Widget _opinion(Map<String, dynamic> p, Map<String, dynamic> sg) {
    final porCoach = _lista(p['calificacionPorCoach']);
    final categorias = _lista(sg['porCategoria']);
    return Tarjeta(
      titulo: 'Opinión de los socios',
      icono: Icons.forum_outlined,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RejillaKpis(maxColumnas: 4, hijos: [
          Kpi(
            titulo: 'Calificación a coaches',
            valor: p['promedioSocios'] == null ? '—' : numero(aDouble(p['promedioSocios']), decimales: 1),
            color: VG.amarilloTexto,
            sub: Text(plural(aInt(p['calificacionesSocios']), 'calificación', 'calificaciones')),
          ),
          Kpi(titulo: 'Sugerencias recibidas', valor: numero(sg['recibidas'] ?? 0), color: VG.fucsia, sub: Text('${sg['anonimas'] ?? 0} anónimas')),
          Kpi(titulo: 'Respondidas', valor: numero(sg['respondidas'] ?? 0), color: VG.aquaOscuro),
          Kpi(titulo: 'Pasaron a mantenimiento', valor: numero(sg['aMantenimiento'] ?? 0), color: VG.violeta),
        ]),
        if (porCoach.isNotEmpty) ...[
          const SizedBox(height: 12),
          _tabla(['Coach', 'Calificaciones', 'Promedio'],
              [for (final c in porCoach) [c['coach'] ?? '', '${c['cantidad']}', numero(aDouble(c['promedio']), decimales: 1)]],
              numericas: [false, true, true]),
        ],
        if (categorias.isNotEmpty) ...[
          const SizedBox(height: 12),
          _tabla(['Categoría de la sugerencia', 'Cantidad'], [for (final c in categorias) [c['nombre'] ?? '', '${c['total']}']], numericas: [false, true]),
        ],
      ]),
    );
  }

  Widget _mantenimiento(Map<String, dynamic> m) {
    final reportes = _lista(m['reportes']);
    return Tarjeta(
      titulo: 'Mantenimiento',
      icono: Icons.build_outlined,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RejillaKpis(maxColumnas: 3, hijos: [
          Kpi(titulo: 'Reportes nuevos', valor: numero(m['creados']), color: VG.amarilloTexto),
          Kpi(titulo: 'Cerrados', valor: numero(m['cerrados']), color: VG.verde),
          Kpi(titulo: 'Abiertos al cierre', valor: numero(m['abiertosAlCierre']), color: VG.rojo),
        ]),
        const SizedBox(height: 12),
        _tabla(
          ['Código', 'Título', 'Prioridad', 'Estado', 'Reporte', 'Cierre'],
          [for (final x in reportes) [x['codigo'] ?? '', x['titulo'] ?? '', mayuscula(x['prioridad'] ?? ''), textoEstado(x['estado']), fecha(x['fechaReporte']), x['fechaCierre'] == null ? '—' : fecha(x['fechaCierre'])]],
        ),
      ]),
    );
  }
}

/// PDF A4 del reporte mensual.
Future<Uint8List> generarReportePdf(Map<String, dynamic> r) async {
  const indigo = PdfColor.fromInt(0xFF160B33);
  const fucsia = PdfColor.fromInt(0xFFFF2E88);
  const gris = PdfColor.fromInt(0xFF6B6585);
  final f = _mapa(r['finanzas']), s = _mapa(r['socios']), a = _mapa(r['asistencia']), p = _mapa(r['personal']), m = _mapa(r['mantenimiento']);
  final sg = _mapa(r['sugerencias']);
  final negrita = pw.Font.helveticaBold();
  final normal = pw.Font.helvetica();

  pw.Widget titulo(String t) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 14, bottom: 6),
        padding: const pw.EdgeInsets.only(bottom: 3),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300))),
        child: pw.Text(t, style: pw.TextStyle(font: negrita, fontSize: 13, color: indigo)),
      );

  pw.Widget kpis(List<(String, String)> datos) => pw.Row(children: [
        for (final d in datos)
          pw.Expanded(
            child: pw.Container(
              margin: const pw.EdgeInsets.only(right: 6),
              padding: const pw.EdgeInsets.all(6),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300), borderRadius: pw.BorderRadius.circular(4)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(d.$1, style: pw.TextStyle(font: normal, fontSize: 8, color: gris)),
                pw.Text(d.$2, style: pw.TextStyle(font: negrita, fontSize: 12, color: indigo)),
              ]),
            ),
          ),
      ]);

  pw.Widget tabla(List<String> cab, List<List<String>> filas) => filas.isEmpty
      ? pw.Text('Sin datos este mes.', style: pw.TextStyle(font: normal, fontSize: 9, color: gris))
      : pw.TableHelper.fromTextArray(
          headers: cab,
          data: filas,
          headerStyle: pw.TextStyle(font: negrita, fontSize: 8.5, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: indigo),
          cellStyle: pw.TextStyle(font: normal, fontSize: 8.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          border: pw.TableBorder.all(color: PdfColors.grey300, width: .5),
        );

  final dias = _lista(a['porDia']);
  final maxDia = dias.fold<int>(1, (x, d) => aInt(d['total']) > x ? aInt(d['total']) : x);
  final pico = _mapa(a['diaPico']);
  final horaPico = _mapa(a['horaPico']);

  final doc = pw.Document(title: 'Reporte ${nombreMes(r['mes'])}', author: Gimnasio.nombre);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    footer: (c) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('VillaGym · página ${c.pageNumber} de ${c.pagesCount}', style: pw.TextStyle(font: normal, fontSize: 8, color: gris)),
    ),
    build: (c) => [
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: fucsia, width: 2.5))),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.RichText(text: pw.TextSpan(children: [
                pw.TextSpan(text: 'Villa', style: pw.TextStyle(font: normal, fontSize: 14, color: indigo)),
                pw.TextSpan(text: 'Gym', style: pw.TextStyle(font: negrita, fontSize: 14, color: fucsia)),
              ])),
              pw.Text('Reporte de ${nombreMes(r['mes'])}', style: pw.TextStyle(font: negrita, fontSize: 18, color: indigo)),
              pw.Text('Del ${fecha(r['mes'])} al ${fecha(r['hasta'])}${r['enCurso'] == true ? ' (mes en curso)' : ''} · ${Gimnasio.direccion}',
                  style: pw.TextStyle(font: normal, fontSize: 9, color: gris)),
            ]),
          ),
          pw.Text('Generado el ${fechaHora(r['generado'])}\n${r['generadoPor'] ?? ''}',
              textAlign: pw.TextAlign.right, style: pw.TextStyle(font: normal, fontSize: 8, color: gris)),
        ]),
      ),
      titulo('Finanzas'),
      kpis([('Ingresos', bs(f['ingresos'])), ('Egresos', bs(f['egresos'])), ('Balance', bs(f['balance'])), ('Mes anterior', '${bs(f['ingresosAnterior'])} / ${bs(f['egresosAnterior'])}'), ('Anulados', '${f['anulados']}')]),
      pw.SizedBox(height: 6),
      tabla(['Tipo', 'Categoría', 'Movimientos', 'Total'],
          [for (final x in _lista(f['porCategoria'])) [x['tipo'] == 'ingreso' ? 'Ingreso' : 'Egreso', '${x['nombre']}', '${x['cantidad']}', bs(x['total'])]]),
      titulo('Socios y mensualidades'),
      kpis([('Socios nuevos', '${_lista(s['nuevos']).length}'), ('Pagos', '${s['pagos']}'), ('Cobrado', bs(s['cobrado'])), ('Al día al cierre', '${s['alDiaAlCierre']}'), ('No renovaron', '${_lista(s['noRenovaron']).length}')]),
      pw.SizedBox(height: 6),
      tabla(['Plan', 'Pagos', 'Total'], [for (final x in _lista(s['porPlan'])) ['${x['plan']}', '${x['cantidad']}', bs(x['total'])]]),
      pw.SizedBox(height: 6),
      pw.Text('Socios nuevos', style: pw.TextStyle(font: negrita, fontSize: 10, color: indigo)),
      tabla(['Código', 'Nombre', 'Registro'], [for (final x in _lista(s['nuevos'])) ['${x['codigo']}', '${x['nombre']}', fecha(x['fechaRegistro'])]]),
      pw.SizedBox(height: 6),
      pw.Text('No renovaron', style: pw.TextStyle(font: negrita, fontSize: 10, color: indigo)),
      tabla(['Código', 'Nombre', 'Venció', 'Teléfono'], [for (final x in _lista(s['noRenovaron'])) ['${x['codigo']}', '${x['nombre']}', fecha(x['vencio']), '${x['telefono'] ?? '—'}']]),
      titulo('Asistencia'),
      kpis([
        ('Entradas', '${a['entradas']}'),
        ('Socios distintos', '${a['sociosDistintos']}'),
        ('Día pico', pico.isEmpty ? '—' : '${fecha(pico['fecha'])} (${pico['total']})'),
        ('Hora pico', horaPico.isEmpty ? '—' : '${horaPico['hora']}:00 (${horaPico['total']})'),
      ]),
      pw.SizedBox(height: 8),
      pw.SizedBox(
        height: 90,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          for (final d in dias)
            pw.Expanded(
              child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
                pw.Container(height: 70.0 * aInt(d['total']) / maxDia + .5, margin: const pw.EdgeInsets.symmetric(horizontal: .6), color: fucsia),
                pw.Text('${leerFecha(d['fecha'])!.day}', style: pw.TextStyle(font: normal, fontSize: 5.5, color: gris)),
              ]),
            ),
        ]),
      ),
      pw.SizedBox(height: 6),
      tabla(['Código', 'Socio más constante', 'Entradas'], [for (final x in _lista(a['masConstantes'])) ['${x['codigo']}', '${x['nombre']}', '${x['total']}']]),
      titulo('Horas y sueldos del personal'),
      kpis([
        ('Sueldos pagados', bs(p['totalSueldos'])),
        ('Evaluaciones', '${p['evaluaciones']}'),
        ('Promedio', p['promedioEvaluaciones'] == null ? '—' : numero(aDouble(p['promedioEvaluaciones']), decimales: 1)),
      ]),
      pw.SizedBox(height: 6),
      tabla(['Empleado', 'Categoría', 'Jornadas', 'Horas', 'Sueldo', 'Pagado'], [
        for (final x in _lista(p['empleados']))
          ['${x['nombre']}', '${x['categoria']}', '${x['jornadas']}', numero(x['horas'], decimales: 1), bs(x['sueldoMensual']), x['sueldoPagado'] == null ? 'Pendiente' : bs(x['sueldoPagado'])],
      ]),
      titulo('Opinión de los socios'),
      kpis([
        ('Calificación a coaches', p['promedioSocios'] == null ? '—' : '${numero(aDouble(p['promedioSocios']), decimales: 1)} (${p['calificacionesSocios']})'),
        ('Sugerencias', '${sg['recibidas'] ?? 0}'),
        ('Respondidas', '${sg['respondidas'] ?? 0}'),
        ('A mantenimiento', '${sg['aMantenimiento'] ?? 0}'),
      ]),
      if (_lista(p['calificacionPorCoach']).isNotEmpty) ...[
        pw.SizedBox(height: 6),
        tabla(['Coach', 'Calificaciones', 'Promedio'], [
          for (final x in _lista(p['calificacionPorCoach'])) ['${x['coach']}', '${x['cantidad']}', numero(aDouble(x['promedio']), decimales: 1)],
        ]),
      ],
      if (_lista(sg['porCategoria']).isNotEmpty) ...[
        pw.SizedBox(height: 6),
        tabla(['Categoría de la sugerencia', 'Cantidad'], [for (final x in _lista(sg['porCategoria'])) ['${x['nombre']}', '${x['total']}']]),
      ],
      titulo('Mantenimiento'),
      kpis([('Reportes nuevos', '${m['creados']}'), ('Cerrados', '${m['cerrados']}'), ('Abiertos al cierre', '${m['abiertosAlCierre']}')]),
      pw.SizedBox(height: 6),
      tabla(['Código', 'Título', 'Prioridad', 'Estado', 'Reporte', 'Cierre'], [
        for (final x in _lista(m['reportes']))
          ['${x['codigo']}', '${x['titulo']}', mayuscula('${x['prioridad']}'), textoEstado(x['estado']), fecha(x['fechaReporte']), x['fechaCierre'] == null ? '—' : fecha(x['fechaCierre'])],
      ]),
    ],
  ));
  return doc.save();
}
