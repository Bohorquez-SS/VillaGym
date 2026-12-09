import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/plataforma/descarga.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/graficos.dart';
import '../widgets/paginacion.dart';
import '../widgets/planes.dart';

Color colorHex(String? hex) {
  final h = (hex ?? '#6B6585').replaceFirst('#', '');
  return Color(int.parse('FF$h', radix: 16));
}

enum Periodo { hoy, mes, mesPasado, seisMeses, personalizado }

/// Finanzas (solo administración): caja, ingresos y gastos, libro de caja y sueldos.
class PantallaFinanzas extends ConsumerStatefulWidget {
  const PantallaFinanzas({super.key});

  @override
  ConsumerState<PantallaFinanzas> createState() => _PantallaFinanzasState();
}

class _PantallaFinanzasState extends ConsumerState<PantallaFinanzas> {
  Periodo _periodo = Periodo.mes;
  late DateTime _desde, _hasta;
  String? _tipo, _categoria;
  final _concepto = TextEditingController();
  final _demora = Demora();
  bool _anulados = false;
  Map<String, dynamic>? _resumen;
  Object? _errorResumen;
  DateTime _mesSueldos = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _sueldos;

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/finanzas/movimientos', {
        ..._filtros,
        'mostrarAnulados': _anulados,
        'pagina': pagina,
        'tamano': tamano,
      }));

  Map<String, dynamic> get _filtros => {
        'desde': isoFecha(_desde),
        'hasta': isoFecha(_hasta),
        'tipo': _tipo,
        'categoria': _categoria,
        'concepto': _concepto.text,
      };

  @override
  void initState() {
    super.initState();
    _aplicarPeriodo(Periodo.mes, recargar: false);
    _todo();
    _cargarSueldos();
  }

  @override
  void dispose() {
    _p.dispose();
    _demora.cancelar();
    super.dispose();
  }

  void _aplicarPeriodo(Periodo p, {bool recargar = true}) {
    final h = DateTime.now();
    final hoy = DateTime(h.year, h.month, h.day);
    _periodo = p;
    switch (p) {
      case Periodo.hoy:
        _desde = hoy;
        _hasta = hoy;
      case Periodo.mes:
        _desde = DateTime(hoy.year, hoy.month);
        _hasta = hoy;
      case Periodo.mesPasado:
        _desde = DateTime(hoy.year, hoy.month - 1);
        _hasta = DateTime(hoy.year, hoy.month, 0);
      case Periodo.seisMeses:
        _desde = DateTime(hoy.year, hoy.month - 5);
        _hasta = hoy;
      case Periodo.personalizado:
        break;
    }
    if (recargar) {
      setState(() {});
      _todo();
    }
  }

  void _todo({bool conservar = false}) {
    conservar ? _p.recargar() : _p.reiniciar();
    _cargarResumen();
  }

  Future<void> _cargarResumen() async {
    try {
      final r = await api.getMapa('/api/finanzas/resumen', _filtros);
      if (mounted) {
        setState(() {
          _resumen = r;
          _errorResumen = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _errorResumen = e);
    }
  }

  Future<void> _cargarSueldos() async {
    try {
      final r = await api.getMapa('/api/finanzas/sueldos', {'mes': isoMes(_mesSueldos)});
      if (mounted) setState(() => _sueldos = r);
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
    }
  }

  Future<void> _nuevo(String tipo) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogoMovimiento(tipo: tipo));
    if (ok == true) _todo(conservar: true);
  }

  Future<void> _anular(Map<String, dynamic> m) async {
    final motivo = await pedirTexto(context, 'Anular movimiento',
        etiqueta: 'Motivo (mínimo 5 letras)',
        ayuda: '«${m['concepto']}» por ${bs(m['monto'])}. El movimiento no se borra: queda tachado con tu nombre y la fecha.',
        si: 'Anular',
        lineas: 2,
        validar: (v) => v.trim().length < 5 ? 'El motivo debe tener al menos 5 letras.' : null);
    if (motivo == null) return;
    final r = await intentar(() => api.post('/api/finanzas/movimientos/${m['id']}/anular', {'motivo': motivo}));
    if (r != null) {
      avisar(mensajeDe(r, 'Movimiento anulado.'));
      _todo(conservar: true);
      _cargarSueldos();
    }
  }

  Future<void> _exportar() async {
    try {
      final r = await api.bytes('/api/finanzas/exportar', {..._filtros, 'mostrarAnulados': _anulados});
      await guardarArchivo(r.bytes, r.nombre ?? 'caja-${isoFecha(_desde)}-${isoFecha(_hasta)}.csv', 'text/csv');
      avisar('Archivo CSV generado (se abre en Excel).');
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
    }
  }

  Future<void> _pagarSueldo(Map<String, dynamic> e) async {
    final metodos = metodosDe(ref.read(catalogosProvider).value);
    var metodo = metodos.first;
    final monto = TextEditingController(text: e['sueldo'] == null ? '' : numero(e['sueldo']).replaceAll('.', ''));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Pagar sueldo'),
          content: SizedBox(
            width: 420,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${e['nombre']} · ${nombreMes(isoMes(_mesSueldos))}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
              const SizedBox(height: 14),
              TextField(
                controller: monto,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Monto (Bs)', prefixText: 'Bs ', helperText: 'Si lo dejas vacío se usa el sueldo registrado.'),
              ),
              const SizedBox(height: 14),
              SelectorMetodo(metodos: metodos, valor: metodo, alCambiar: (v) => set(() => metodo = v)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Registrar pago')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final valor = double.tryParse(monto.text.trim().replaceAll('.', '').replaceAll(',', '.'));
    final r = await intentar(() => api.post('/api/finanzas/sueldos', {
          'personalId': e['personalId'],
          'mes': isoMes(_mesSueldos),
          'monto': valor,
          'metodoPago': metodo,
        }));
    if (r != null) {
      avisar(mensajeDe(r, 'Sueldo pagado.'));
      _cargarSueldos();
      _todo(conservar: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = ((ref.watch(catalogosProvider).value?['categoriasCaja'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final catsFiltradas = cats.where((c) => _tipo == null || c['tipo'] == _tipo).toList();
    final nombresCat = {for (final c in cats) c['clave']: c};

    return ListaPaginada(
      paginador: _p,
      titulo: 'Libro de caja',
      vacio: 'No hay movimientos en este periodo.',
      accionTitulo: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('Mostrar anulados', style: VG.cuerpo(size: 13, color: VG.gris)),
        Switch(
          value: _anulados,
          onChanged: (v) {
            setState(() => _anulados = v);
            _p.reiniciar();
          },
        ),
      ]),
      encabezado: [
        Cabecera('Finanzas', subtitulo: 'Del ${fecha(_desde)} al ${fecha(_hasta)}', acciones: [
          FilledButton.icon(onPressed: () => _nuevo('ingreso'), style: FilledButton.styleFrom(backgroundColor: VG.verde), icon: const Icon(Icons.add), label: const Text('Ingreso')),
          FilledButton.icon(onPressed: () => _nuevo('egreso'), icon: const Icon(Icons.remove), label: const Text('Gasto')),
          OutlinedButton.icon(onPressed: _exportar, icon: const Icon(Icons.table_view_outlined), label: const Text('Exportar a Excel')),
        ]),
        _caja(),
        separador,
        _filtrosWidget(catsFiltradas),
        separador,
        if (_errorResumen != null) VistaError(_errorResumen!, reintentar: _cargarResumen) else if (_resumen != null) ...[
          _kpis(),
          separador,
          DosColumnas(
            flexIzq: 3,
            flexDer: 2,
            izquierda: Tarjeta(titulo: 'Ingresos y egresos (6 meses)', icono: Icons.bar_chart, relleno: const EdgeInsets.fromLTRB(8, 16, 16, 12), child: _meses()),
            derecha: Tarjeta(titulo: '¿En qué se gasta?', icono: Icons.donut_large, relleno: const EdgeInsets.all(16), child: _gastos()),
          ),
        ] else
          const Cargando(),
        separador,
        _tarjetaSueldos(),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 36, principal: 'Concepto', columnas: [(2, 'Categoría'), (1, 'Fecha'), (1, 'Método'), (2, 'Monto')], fin: 48),
      fila: (context, m) {
        final ingreso = m['tipo'] == 'ingreso';
        final anulado = m['anulado'] == true;
        final cat = nombresCat[m['categoria']];
        final tachado = anulado ? const TextStyle(decoration: TextDecoration.lineThrough) : const TextStyle();
        return FilaLista(
          tachada: anulado,
          alTocar: m['usuarioId'] != null ? () => context.push('/usuarios/${m['usuarioId']}') : (m['personalId'] != null ? () => context.push('/personal/${m['personalId']}') : null),
          inicio: Icon(ingreso ? Icons.south_west : Icons.north_east, color: anulado ? VG.gris : (ingreso ? VG.aquaOscuro : const Color(0xFFD61F69)), size: 24),
          titulo: Text(m['concepto'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: anulado ? const Color(0xFF9A93B3) : VG.indigo).merge(tachado)),
          subtitulo: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Registró ${m['registradoPor'] ?? '—'} · ${fechaHora(m['fechaRegistro'])}'),
            if (anulado)
              Text('Anulado por ${m['anuladoPor'] ?? '—'} el ${fechaHora(m['fechaAnulacion'])}: ${m['motivoAnulacion'] ?? ''}',
                  style: VG.cuerpo(size: 12, color: const Color(0xFFC0264F), peso: FontWeight.w600)),
          ]),
          columnas: [
            (2, Align(alignment: Alignment.centerLeft, child: Etiqueta(cat?['nombre'] ?? m['categoria'] ?? '', color: anulado ? VG.gris : colorHex(cat?['color'])))),
            (1, Text(fecha(m['fecha']), style: VG.cuerpo(size: 13.5))),
            (1, Text(nombreMetodo(m['metodoPago']), style: VG.cuerpo(size: 13.5))),
            (
              2,
              Text('${ingreso ? '+' : '−'} ${bs(m['monto'])}',
                  style: VG.cuerpo(size: 15, peso: FontWeight.w800, color: anulado ? VG.gris : (ingreso ? VG.aquaOscuro : const Color(0xFFD61F69))).merge(tachado))
            ),
          ],
          fin: SizedBox(
            width: 48,
            child: anulado
                ? null
                : IconButton(tooltip: 'Anular movimiento', onPressed: () => _anular(m), icon: const Icon(Icons.block, color: VG.rojo, size: 20)),
          ),
        );
      },
    );
  }

  Widget _caja() {
    final r = _resumen;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(gradient: const LinearGradient(colors: [VG.indigo, VG.indigo3]), borderRadius: BorderRadius.circular(18)),
      child: Wrap(spacing: 24, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Caja acumulada', style: VG.cuerpo(color: Colors.white70, peso: FontWeight.w600)),
          Text(r == null ? '…' : bs(r['cajaAcumulada']), style: VG.cifra(size: 40, color: Colors.white)),
        ]),
        Text('Todo lo cobrado menos todo lo gastado, sin contar anulados.', style: VG.cuerpo(color: Colors.white60, size: 13)),
      ]),
    );
  }

  Widget _filtrosWidget(List<Map<String, dynamic>> cats) {
    return Tarjeta(
      relleno: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (p, t) in const [
            (Periodo.hoy, 'Hoy'),
            (Periodo.mes, 'Este mes'),
            (Periodo.mesPasado, 'Mes pasado'),
            (Periodo.seisMeses, 'Últimos 6 meses'),
          ])
            ChoiceChip(label: Text(t), selected: _periodo == p, onSelected: (_) => _aplicarPeriodo(p)),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 170,
            child: CampoFecha(
              etiqueta: 'Desde',
              valor: _desde,
              hasta: _hasta,
              alCambiar: (d) {
                if (d == null) return;
                _desde = d;
                _aplicarPeriodo(Periodo.personalizado);
              },
            ),
          ),
          SizedBox(
            width: 170,
            child: CampoFecha(
              etiqueta: 'Hasta',
              valor: _hasta,
              desde: _desde,
              alCambiar: (d) {
                if (d == null) return;
                _hasta = d;
                _aplicarPeriodo(Periodo.personalizado);
              },
            ),
          ),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String?>(
              initialValue: _tipo,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: const [
                DropdownMenuItem(value: null, child: Text('Todos')),
                DropdownMenuItem(value: 'ingreso', child: Text('Ingresos')),
                DropdownMenuItem(value: 'egreso', child: Text('Gastos')),
              ],
              onChanged: (v) {
                setState(() {
                  _tipo = v;
                  _categoria = null;
                });
                _todo();
              },
            ),
          ),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String?>(
              key: ValueKey('cat-$_tipo'),
              initialValue: _categoria,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas')),
                for (final c in cats) DropdownMenuItem(value: c['clave'] as String, child: Text(c['nombre'] ?? '')),
              ],
              onChanged: (v) {
                setState(() => _categoria = v);
                _todo();
              },
            ),
          ),
          CampoBuscar(controller: _concepto, pista: 'Concepto', ancho: 240, alCambiar: (_) => _demora(_todo)),
        ]),
      ]),
    );
  }

  Widget _kpis() {
    final r = _resumen!;
    Widget variacion(Object? v, {bool alReves = false}) {
      final n = aDouble(v);
      if (n == null) return const Text('sin datos del periodo anterior');
      final sube = n > 0;
      final bueno = alReves ? !sube : sube;
      return Text.rich(TextSpan(children: [
        TextSpan(
          text: '${sube ? '▲' : (n < 0 ? '▼' : '=')} ${numero(n.abs(), decimales: 1)}% ',
          style: TextStyle(color: n == 0 ? VG.gris : (bueno ? VG.aquaOscuro : VG.rojo), fontWeight: FontWeight.w700),
        ),
        const TextSpan(text: 'vs periodo anterior'),
      ]));
    }

    final sueldos = Map<String, dynamic>.from((r['sueldosPorPagar'] as Map?) ?? const {});
    final balance = aDouble(r['balance']) ?? 0;
    return RejillaKpis(maxColumnas: 4, hijos: [
      Kpi(titulo: 'Ingresos', valor: bs(r['ingresos']), icono: Icons.south_west, color: VG.verde, sub: variacion(r['variacionIngresos'])),
      Kpi(titulo: 'Egresos', valor: bs(r['egresos']), icono: Icons.north_east, color: VG.fucsia, sub: variacion(r['variacionEgresos'], alReves: true)),
      Kpi(
        titulo: 'Balance',
        valor: bs(balance),
        icono: Icons.balance,
        color: balance >= 0 ? VG.aquaOscuro : VG.rojo,
        sub: Text(balance >= 0 ? 'ganancia del periodo' : 'pérdida del periodo'),
      ),
      Kpi(
        titulo: 'Sueldos por pagar',
        valor: bs(sueldos['monto'] ?? 0),
        icono: Icons.badge_outlined,
        color: VG.amarilloTexto,
        sub: Text('${plural(aInt(sueldos['empleados']), 'empleado')} · ${nombreMes(sueldos['mes'])}'),
      ),
    ]);
  }

  Widget _meses() {
    final meses = ((_resumen!['meses'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return GraficoDobleBarra(
      etiquetas: [for (final m in meses) mayuscula(mesesCortos[(leerFecha(m['mes'])?.month ?? 1) - 1])],
      a: [for (final m in meses) aDouble(m['ingresos']) ?? 0],
      b: [for (final m in meses) aDouble(m['egresos']) ?? 0],
    );
  }

  Widget _gastos() {
    final g = ((_resumen!['gastos'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (g.isEmpty) return const Vacio('Sin gastos en este periodo.', icono: Icons.savings_outlined);
    return GraficoDona(
      formato: bs,
      partes: [for (final x in g) (x['nombre']?.toString() ?? '', aDouble(x['total']) ?? 0, colorHex(x['color']))],
    );
  }

  Widget _tarjetaSueldos() {
    final s = _sueldos;
    final empleados = ((s?['empleados'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return Tarjeta(
      titulo: 'Sueldos de ${nombreMes(isoMes(_mesSueldos))}',
      icono: Icons.badge_outlined,
      accion: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Mes anterior',
          onPressed: () {
            setState(() => _mesSueldos = DateTime(_mesSueldos.year, _mesSueldos.month - 1));
            _cargarSueldos();
          },
          icon: const Icon(Icons.chevron_left),
        ),
        IconButton(
          tooltip: 'Mes siguiente',
          onPressed: _mesSueldos.isBefore(DateTime(DateTime.now().year, DateTime.now().month))
              ? () {
                  setState(() => _mesSueldos = DateTime(_mesSueldos.year, _mesSueldos.month + 1));
                  _cargarSueldos();
                }
              : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
      child: s == null
          ? const Cargando()
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Wrap(spacing: 18, runSpacing: 6, children: [
                  Text('Pagados: ${s['pagados']} (${bs(s['totalPagado'])})', style: VG.cuerpo(peso: FontWeight.w700, color: VG.aquaOscuro)),
                  Text('Pendientes: ${s['pendientes']} (${bs(s['totalPendiente'])})', style: VG.cuerpo(peso: FontWeight.w700, color: VG.amarilloTexto)),
                ]),
              ),
              if (empleados.isEmpty) const Vacio('No hay personal activo.'),
              for (final e in empleados) ...[
                const Divider(),
                FilaLista(
                  inicio: Foto(archivoId: e['fotoId'] as int?, nombre: e['nombre'] ?? '', tamano: 36),
                  titulo: Text(e['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                  subtitulo: Text('${e['categoria']} · sueldo ${bs(e['sueldo'])}'),
                  columnas: [
                    (
                      2,
                      e['pago'] == null
                          ? const Etiqueta('Pendiente', color: VG.amarilloTexto)
                          : Etiqueta('Pagado ${fecha(e['pago']['fecha'])} · ${bs(e['pago']['monto'])}', color: VG.verde, icono: Icons.check),
                    ),
                  ],
                  fin: e['pago'] == null
                      ? FilledButton(onPressed: () => _pagarSueldo(e), style: FilledButton.styleFrom(backgroundColor: VG.indigo), child: const Text('Pagar'))
                      : null,
                ),
              ],
            ]),
    );
  }
}

class _DialogoMovimiento extends ConsumerStatefulWidget {
  const _DialogoMovimiento({required this.tipo});

  final String tipo;

  @override
  ConsumerState<_DialogoMovimiento> createState() => _DialogoMovimientoState();
}

class _DialogoMovimientoState extends ConsumerState<_DialogoMovimiento> {
  final _form = GlobalKey<FormState>();
  final _concepto = TextEditingController();
  final _monto = TextEditingController();
  String? _categoria;
  String _metodo = 'efectivo';
  DateTime _fecha = DateTime.now();
  bool _guardando = false;

  double? get _valor => double.tryParse(_monto.text.trim().replaceAll('.', '').replaceAll(',', '.'));

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    final r = await intentar(() => api.post('/api/finanzas/movimientos', {
          'tipo': widget.tipo,
          'categoria': _categoria,
          'concepto': _concepto.text.trim(),
          'monto': _valor,
          'fecha': isoFecha(_fecha),
          'metodoPago': _metodo,
        }));
    if (!mounted) return;
    if (r != null) {
      avisar(mensajeDe(r, 'Movimiento registrado.'));
      Navigator.pop(context, true);
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cat = ref.watch(catalogosProvider).value;
    final cats = ((cat?['categoriasCaja'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .where((c) => c['tipo'] == widget.tipo && c['manual'] == true)
        .toList();
    final ingreso = widget.tipo == 'ingreso';
    return AlertDialog(
      title: Text(ingreso ? 'Nuevo ingreso' : 'Nuevo gasto'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              DropdownButtonFormField<String>(
                initialValue: _categoria,
                decoration: const InputDecoration(labelText: 'Categoría *'),
                items: [for (final c in cats) DropdownMenuItem(value: c['clave'] as String, child: Text(c['nombre'] ?? ''))],
                onChanged: (v) => setState(() => _categoria = v),
                validator: (v) => v == null ? 'Elige la categoría.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _concepto,
                decoration: const InputDecoration(labelText: 'Concepto *'),
                maxLength: 200,
                validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el concepto.' : null,
              ),
              FilaCampos([
                TextFormField(
                  controller: _monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Monto *', prefixText: 'Bs '),
                  validator: (_) => (_valor ?? 0) <= 0 ? 'El monto debe ser mayor a 0.' : null,
                ),
                CampoFecha(etiqueta: 'Fecha', valor: _fecha, hasta: DateTime.now(), alCambiar: (d) => setState(() => _fecha = d ?? _fecha)),
              ]),
              const SizedBox(height: 6),
              Text('Método de pago', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
              const SizedBox(height: 8),
              SelectorMetodo(metodos: metodosDe(cat), valor: _metodo, alCambiar: (v) => setState(() => _metodo = v)),
              const SizedBox(height: 10),
              Text('Las mensualidades se cobran desde Socios y los sueldos desde «Sueldos».', style: VG.cuerpo(size: 12, color: VG.gris)),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          style: FilledButton.styleFrom(backgroundColor: ingreso ? VG.verde : VG.fucsia),
          child: const Text('Registrar'),
        ),
      ],
    );
  }
}
