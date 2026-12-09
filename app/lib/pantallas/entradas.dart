import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/entrada_rapida.dart';
import '../widgets/paginacion.dart';

/// Entradas de socios de cualquier día, con registro rápido.
class PantallaEntradas extends ConsumerStatefulWidget {
  const PantallaEntradas({super.key});

  @override
  ConsumerState<PantallaEntradas> createState() => _PantallaEntradasState();
}

class _PantallaEntradasState extends ConsumerState<PantallaEntradas> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  DateTime _dia = DateTime.now();

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/asistencias', {
        'fecha': isoFecha(_dia),
        'buscar': _buscar.text,
        'pagina': pagina,
        'tamano': tamano,
      }));

  bool get _esHoy {
    final h = DateTime.now();
    return _dia.year == h.year && _dia.month == h.month && _dia.day == h.day;
  }

  @override
  void initState() {
    super.initState();
    _p.reiniciar();
  }

  @override
  void dispose() {
    _p.dispose();
    _demora.cancelar();
    super.dispose();
  }

  void _cambiarDia(DateTime d) {
    setState(() => _dia = d);
    _p.reiniciar();
  }

  @override
  Widget build(BuildContext context) {
    return ListaPaginada(
      paginador: _p,
      titulo: _esHoy ? 'Entradas de hoy' : 'Entradas del ${fecha(_dia)}',
      vacio: _buscar.text.isEmpty ? 'No hubo entradas este día.' : 'Ningún socio coincide con la búsqueda.',
      encabezado: [
        Cabecera('Entradas', subtitulo: 'Hasta 3 entradas por día con la misma mensualidad'),
        EntradaRapida(alRegistrar: (_) {
          if (!_esHoy) setState(() => _dia = DateTime.now());
          _p.reiniciar();
          ref.read(avisosProvider.notifier).actualizar();
        }),
        separador,
        ListenableBuilder(
          listenable: _p,
          builder: (context, _) {
            final r = _p.resumen ?? const {};
            return RejillaKpis(maxColumnas: 3, hijos: [
              Kpi(titulo: 'Entradas', valor: numero(r['entradas'] ?? 0), icono: Icons.login, color: VG.fucsia),
              Kpi(titulo: 'Socios distintos', valor: numero(r['socios'] ?? 0), icono: Icons.groups, color: VG.violeta),
              Kpi(titulo: 'Llegaron al límite', valor: numero(r['enLimite'] ?? 0), icono: Icons.block, color: VG.amarilloTexto, sub: const Text('3 de 3')),
            ]);
          },
        ),
        separador,
        Wrap(spacing: 8, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          IconButton.outlined(tooltip: 'Día anterior', onPressed: () => _cambiarDia(_dia.subtract(const Duration(days: 1))), icon: const Icon(Icons.chevron_left)),
          SizedBox(
            width: 190,
            child: CampoFecha(etiqueta: 'Día', valor: _dia, hasta: DateTime.now(), alCambiar: (d) => d == null ? null : _cambiarDia(d)),
          ),
          IconButton.outlined(
            tooltip: 'Día siguiente',
            onPressed: _esHoy ? null : () => _cambiarDia(_dia.add(const Duration(days: 1))),
            icon: const Icon(Icons.chevron_right),
          ),
          if (!_esHoy) TextButton(onPressed: () => _cambiarDia(DateTime.now()), child: const Text('Hoy')),
          const SizedBox(width: 8),
          CampoBuscar(controller: _buscar, pista: 'Buscar socio', alCambiar: (_) => _demora(_p.reiniciar)),
        ]),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 40, principal: 'Socio', columnas: [(1, 'Hora'), (1, 'Entrada'), (2, 'Registró')]),
      fila: (context, e) {
        final n = aInt(e['numeroEntrada']);
        return FilaLista(
          alTocar: () async {
            await context.push('/usuarios/${e['usuarioId']}');
            _p.recargar();
          },
          inicio: Foto(archivoId: e['fotoId'] as int?, nombre: e['nombre'] ?? '', tamano: 40),
          titulo: Text(e['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
          columnas: [
            (1, Text(hora(e['hora']), style: VG.cifra(size: 18))),
            (1, Align(alignment: Alignment.centerLeft, child: Etiqueta('$n de 3', color: n >= 3 ? VG.fucsia : VG.violeta))),
            (2, Text('Registró ${e['registradoPor'] ?? '—'}', style: VG.cuerpo(size: 13, color: VG.gris))),
          ],
        );
      },
    );
  }
}
