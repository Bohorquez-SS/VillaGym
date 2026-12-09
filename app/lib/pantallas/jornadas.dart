import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';

/// Jornadas del personal: botones Entrada/Salida y quién trabaja ahora.
class PantallaJornadas extends StatefulWidget {
  const PantallaJornadas({super.key});

  @override
  State<PantallaJornadas> createState() => _PantallaJornadasState();
}

class _PantallaJornadasState extends State<PantallaJornadas> {
  List<Map<String, dynamic>>? _estado;
  Object? _error;
  DateTime _dia = DateTime.now();
  final _ocupados = <int>{};
  String _filtro = '';

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/jornadas', {
        'fecha': isoFecha(_dia),
        'pagina': pagina,
        'tamano': tamano,
      }));

  @override
  void initState() {
    super.initState();
    _cargarEstado();
    _p.reiniciar();
  }

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  Future<void> _cargarEstado() async {
    try {
      final r = await api.getLista('/api/jornadas/estado');
      if (mounted) {
        setState(() {
          _estado = r;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _marcar(Map<String, dynamic> p, bool entrada) async {
    final id = p['id'] as int;
    setState(() => _ocupados.add(id));
    final r = await intentar(() => api.post('/api/jornadas/${entrada ? 'entrada' : 'salida'}', {'personalId': id}));
    if (r != null) avisar(mensajeDe(r));
    if (!mounted) return;
    setState(() => _ocupados.remove(id));
    _cargarEstado();
    _p.recargar();
  }

  @override
  Widget build(BuildContext context) {
    final estado = _estado;
    final trabajando = estado?.where((p) => p['desde'] != null).toList() ?? const [];
    final f = _filtro.toLowerCase();
    final visibles = estado?.where((p) => f.isEmpty || '${p['nombre']} ${p['codigo']} ${p['categoria']}'.toLowerCase().contains(f)).toList();

    return ListaPaginada(
      paginador: _p,
      titulo: 'Jornadas del ${fecha(_dia)}',
      vacio: 'No hay jornadas registradas este día.',
      encabezado: [
        const Cabecera('Jornadas', subtitulo: 'Marca la entrada y la salida del personal'),
        RejillaKpis(maxColumnas: 3, hijos: [
          Kpi(titulo: 'Trabajando ahora', valor: numero(trabajando.length), icono: Icons.work_history_outlined, color: VG.aquaOscuro),
          Kpi(titulo: 'Personal activo', valor: numero(estado?.length ?? 0), icono: Icons.badge_outlined, color: VG.violeta),
          ListenableBuilder(
            listenable: _p,
            builder: (_, _) => Kpi(titulo: 'Jornadas del día', valor: numero(_p.resumen?['jornadas'] ?? 0), icono: Icons.schedule, color: VG.fucsia),
          ),
        ]),
        separador,
        Tarjeta(
          titulo: 'Marcar entrada / salida',
          icono: Icons.touch_app_outlined,
          accion: SizedBox(
            width: esAngosto(context) ? 150 : 260,
            child: TextField(
              onChanged: (v) => setState(() => _filtro = v),
              decoration: const InputDecoration(hintText: 'Filtrar', prefixIcon: Icon(Icons.search), contentPadding: EdgeInsets.symmetric(vertical: 8)),
            ),
          ),
          child: visibles == null
              ? (_error != null ? VistaError(_error!, reintentar: _cargarEstado) : const Cargando())
              : visibles.isEmpty
                  ? const Vacio('No hay personal activo.')
                  : Column(children: [
                      for (final p in visibles) ...[_filaPersona(p), const Divider()],
                    ]),
        ),
        separador,
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          IconButton.outlined(
            tooltip: 'Día anterior',
            onPressed: () {
              setState(() => _dia = _dia.subtract(const Duration(days: 1)));
              _p.reiniciar();
            },
            icon: const Icon(Icons.chevron_left),
          ),
          SizedBox(
            width: 190,
            child: CampoFecha(
              etiqueta: 'Día',
              valor: _dia,
              hasta: DateTime.now(),
              alCambiar: (d) {
                if (d == null) return;
                setState(() => _dia = d);
                _p.reiniciar();
              },
            ),
          ),
          IconButton.outlined(
            tooltip: 'Día siguiente',
            onPressed: isoFecha(_dia) == isoFecha(DateTime.now())
                ? null
                : () {
                    setState(() => _dia = _dia.add(const Duration(days: 1)));
                    _p.reiniciar();
                  },
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        separador,
      ],
      cabeceraTabla: const CabeceraColumnas(inicio: 40, principal: 'Persona', columnas: [(1, 'Entrada'), (1, 'Salida'), (1, 'Trabajó'), (2, 'Registró')]),
      fila: (context, j) {
        final min = j['minutos'] as int?;
        return FilaLista(
          alTocar: () => context.push('/personal/${j['personalId']}'),
          inicio: Foto(archivoId: j['fotoId'] as int?, nombre: j['nombre'] ?? '', tamano: 40),
          titulo: Text(j['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
          subtitulo: Text(j['categoria'] ?? ''),
          columnas: [
            (1, Text('Entró ${hora(j['entrada'])}', style: VG.cuerpo(size: 13.5, peso: FontWeight.w600))),
            (1, j['salida'] == null ? const Etiqueta('En turno', color: VG.aquaOscuro) : Text('Salió ${hora(j['salida'])}', style: VG.cuerpo(size: 13.5))),
            (1, Text(min == null ? '—' : '${min ~/ 60} h ${min % 60} min', style: VG.cuerpo(size: 13.5, peso: FontWeight.w700))),
            (2, Text('${j['registroEntrada'] ?? ''}${j['registroSalida'] == null ? '' : ' / ${j['registroSalida']}'}', style: VG.cuerpo(size: 12.5, color: VG.gris))),
          ],
        );
      },
    );
  }

  Widget _filaPersona(Map<String, dynamic> p) {
    final trabajando = p['desde'] != null;
    final ocupado = _ocupados.contains(p['id']);
    return FilaLista(
      inicio: Foto(archivoId: p['fotoId'] as int?, nombre: p['nombre'] ?? '', tamano: 42),
      titulo: Text(p['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
      subtitulo: Text('${p['codigo']} · ${p['categoria'] ?? ''}'),
      columnas: [
        (
          2,
          trabajando
              ? Etiqueta('Trabajando desde ${hora(p['desde'])}', color: VG.aquaOscuro, icono: Icons.circle)
              : const Etiqueta('Fuera de turno', color: VG.gris),
        ),
      ],
      fin: Wrap(spacing: 8, children: [
        FilledButton.icon(
          onPressed: trabajando || ocupado ? null : () => _marcar(p, true),
          style: FilledButton.styleFrom(backgroundColor: VG.verde),
          icon: const Icon(Icons.login, size: 18),
          label: const Text('Entrada'),
        ),
        FilledButton.icon(
          onPressed: !trabajando || ocupado ? null : () => _marcar(p, false),
          style: FilledButton.styleFrom(backgroundColor: VG.indigo),
          icon: const Icon(Icons.logout, size: 18),
          label: const Text('Salida'),
        ),
      ]),
    );
  }
}
