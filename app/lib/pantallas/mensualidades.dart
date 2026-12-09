import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';
import '../widgets/planes.dart';

/// Mensualidades: vencidos para activar y los que vencen en 7 días.
class PantallaMensualidades extends ConsumerStatefulWidget {
  const PantallaMensualidades({super.key});

  @override
  ConsumerState<PantallaMensualidades> createState() => _PantallaMensualidadesState();
}

class _PantallaMensualidadesState extends ConsumerState<PantallaMensualidades> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  Map<String, dynamic>? _resumen;
  final _porVencer = <Map<String, dynamic>>[];
  int _pvPagina = 0, _pvTotal = 0, _pvPaginas = 1;
  bool _pvCargando = false;

  /// Plan elegido en cada fila de vencidos (por defecto, el último que pagó).
  final _planFila = <int, int>{};

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/mensualidades/vencidos', {
        'buscar': _buscar.text,
        'pagina': pagina,
        'tamano': tamano,
      }));

  @override
  void initState() {
    super.initState();
    _todo();
  }

  @override
  void dispose() {
    _p.dispose();
    _demora.cancelar();
    super.dispose();
  }

  Future<void> _todo({bool conservar = false}) async {
    conservar ? _p.recargar() : _p.reiniciar();
    _cargarResumen();
    _cargarPorVencer(reiniciar: true);
  }

  Future<void> _cargarResumen() async {
    try {
      final r = await api.getMapa('/api/mensualidades/resumen');
      if (mounted) setState(() => _resumen = r);
    } catch (_) {}
  }

  Future<void> _cargarPorVencer({bool reiniciar = false}) async {
    if (_pvCargando) return;
    setState(() => _pvCargando = true);
    try {
      final pag = reiniciar ? 1 : _pvPagina + 1;
      final r = await api.getPagina('/api/mensualidades/por-vencer', {'pagina': pag, 'tamano': 20});
      if (!mounted) return;
      setState(() {
        if (reiniciar) _porVencer.clear();
        _porVencer.addAll(r.items);
        _pvPagina = r.pagina;
        _pvTotal = r.total;
        _pvPaginas = r.paginas;
      });
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
    }
    if (mounted) setState(() => _pvCargando = false);
  }

  Future<void> _cobrar(Map<String, dynamic> s, int? plan, String detalle) async {
    if (await cobrarPlan(context, ref, usuarioId: s['id'] as int, nombre: s['nombre'] ?? '', planSugerido: plan, vence: detalle)) {
      _todo(conservar: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final planes = planesDe(ref.watch(catalogosProvider).value);
    return ListaPaginada(
      paginador: _p,
      titulo: 'Vencidos',
      vacio: 'No hay socios con la mensualidad vencida. ¡Todo al día!',
      encabezado: [
        Cabecera('Mensualidades', subtitulo: 'Cobros, vencimientos y recordatorios', acciones: [
          FilledButton.icon(
            onPressed: () async {
              await context.push('/usuarios/nuevo');
              _todo(conservar: true);
            },
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Inscribir socio nuevo'),
          ),
        ]),
        _kpis(),
        separador,
        _tarjetaPorVencer(planes),
        separador,
        CampoBuscar(controller: _buscar, pista: 'Buscar vencido por nombre o código', alCambiar: (_) => _demora(_p.reiniciar)),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(
        inicio: 40,
        principal: 'Socio',
        columnas: [(2, 'Venció'), (2, 'Último pago'), (3, 'Plan para activar')],
        fin: 230,
      ),
      fila: (context, s) => _filaVencido(s, planes),
    );
  }

  Widget _kpis() {
    final r = _resumen ?? const {};
    return RejillaKpis(maxColumnas: 4, hijos: [
      Kpi(titulo: 'Vencidos', valor: numero(r['vencidos'] ?? 0), icono: Icons.event_busy, color: VG.rojo),
      Kpi(titulo: 'Vencen esta semana', valor: numero(r['vencenSemana'] ?? 0), icono: Icons.hourglass_bottom, color: VG.amarilloTexto),
      Kpi(titulo: 'Al día', valor: numero(r['alDia'] ?? 0), icono: Icons.verified_outlined, color: VG.verde),
      Kpi(
        titulo: 'Cobrado este mes',
        valor: bs(r['cobradoMes'] ?? 0),
        icono: Icons.payments_outlined,
        color: VG.fucsia,
        sub: Text(plural(aInt(r['pagosMes']), 'pago')),
      ),
    ]);
  }

  Widget _tarjetaPorVencer(List<Map<String, dynamic>> planes) {
    final mensual = planes.where((p) => aInt(p['meses']) == 1).firstOrNull;
    return Tarjeta(
      titulo: 'Vencen en los próximos 7 días',
      icono: Icons.hourglass_bottom,
      accion: Text('$_pvTotal', style: VG.cifra(size: 20)),
      child: _porVencer.isEmpty
          ? (_pvCargando ? const Cargando() : const Vacio('Nadie vence esta semana.', icono: Icons.event_available))
          : Column(children: [
              for (final s in _porVencer) ...[
                FilaLista(
                  alTocar: () async {
                    await context.push('/usuarios/${s['id']}');
                    _todo(conservar: true);
                  },
                  inicio: Foto(archivoId: s['fotoId'] as int?, nombre: s['nombre'] ?? '', tamano: 38),
                  titulo: Text(s['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                  subtitulo: Text('${s['codigo']} · ${s['telefono'] ?? 'sin teléfono'}'),
                  columnas: [
                    (
                      3,
                      Text(
                        '${_cuando(aInt(s['dias']))} · ${fecha(s['vence'])}',
                        style: VG.cuerpo(size: 13.5, peso: FontWeight.w700, color: aInt(s['dias']) <= 1 ? VG.rojo : VG.amarilloTexto),
                      )
                    ),
                  ],
                  fin: Wrap(spacing: 6, runSpacing: 6, children: [
                    BotonWhatsApp(s['whatsApp'] as String?, compacto: true),
                    FilledButton.icon(
                      onPressed: () => _cobrar(s, mensual?['id'] as int? ?? s['ultimoPlanId'] as int?, '${_cuando(aInt(s['dias']))} (${fecha(s['vence'])})'),
                      style: FilledButton.styleFrom(backgroundColor: VG.indigo),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('+1 mes'),
                    ),
                  ]),
                ),
                const Divider(),
              ],
              if (_pvPagina < _pvPaginas)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextButton(
                    onPressed: _pvCargando ? null : () => _cargarPorVencer(),
                    child: Text('Mostrar más (${_porVencer.length} de $_pvTotal)'),
                  ),
                ),
            ]),
    );
  }

  static String _cuando(int dias) => dias <= 0 ? 'Vence hoy' : dias == 1 ? 'Vence mañana' : 'Vence en $dias días';

  Widget _filaVencido(Map<String, dynamic> s, List<Map<String, dynamic>> planes) {
    final id = s['id'] as int;
    final ultimo = s['ultimoPago'] == null ? null : Map<String, dynamic>.from(s['ultimoPago'] as Map);
    final dias = aInt(s['diasVencido']);
    var plan = _planFila[id] ?? ultimo?['planId'] as int?;
    if (!planes.any((p) => p['id'] == plan)) plan = planes.isEmpty ? null : planes.first['id'] as int;
    final textoVencio = s['vence'] == null ? 'Nunca pagó' : (dias == 0 ? 'Venció hoy' : 'Venció hace ${plural(dias, 'día')}');
    return FilaLista(
      alTocar: () async {
        await context.push('/usuarios/$id');
        _todo(conservar: true);
      },
      inicio: Foto(archivoId: s['fotoId'] as int?, nombre: s['nombre'] ?? '', tamano: 40),
      titulo: Text(s['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
      subtitulo: Text('${s['codigo']} · ${s['telefono'] ?? 'sin teléfono'}'),
      columnas: [
        (
          2,
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(textoVencio, style: VG.cuerpo(size: 13.5, peso: FontWeight.w700, color: VG.rojo)),
            if (s['vence'] != null) Text(fecha(s['vence']), style: VG.cuerpo(size: 12, color: VG.gris)),
          ])
        ),
        (
          2,
          Text(ultimo == null ? 'Sin pagos' : '${fecha(ultimo['fecha'])} · ${bs(ultimo['monto'])}${ultimo['plan'] == null ? '' : ' (${ultimo['plan']})'}',
              style: VG.cuerpo(size: 13))
        ),
        (
          3,
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: DropdownButtonFormField<int>(
              initialValue: plan,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Plan', contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
              items: [
                for (final p in planes)
                  DropdownMenuItem(value: p['id'] as int, child: Text('${p['nombre']} · ${bs(p['precio'])}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) => setState(() => _planFila[id] = v!),
            ),
          )
        ),
      ],
      fin: Wrap(spacing: 6, runSpacing: 6, children: [
        BotonWhatsApp(s['whatsApp'] as String?, compacto: true),
        FilledButton.icon(
          onPressed: plan == null ? null : () => _cobrar(s, plan, textoVencio),
          icon: const Icon(Icons.bolt, size: 18),
          label: const Text('Activar'),
        ),
      ]),
    );
  }
}
