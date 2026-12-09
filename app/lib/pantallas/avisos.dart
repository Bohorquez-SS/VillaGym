import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';

/// Avisos: llevan al registro que los originó.
class PantallaAvisos extends ConsumerStatefulWidget {
  const PantallaAvisos({super.key});

  @override
  ConsumerState<PantallaAvisos> createState() => _PantallaAvisosState();
}

class _PantallaAvisosState extends ConsumerState<PantallaAvisos> {
  bool _soloNoLeidas = false;

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/avisos', {
        'soloNoLeidas': _soloNoLeidas,
        'pagina': pagina,
        'tamano': tamano,
      }));

  @override
  void initState() {
    super.initState();
    _p.reiniciar();
  }

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  Future<void> _leida(Map<String, dynamic> a) async {
    if (a['leida'] == true) return;
    await intentar(() => api.post('/api/avisos/${a['id']}/leida'));
    ref.read(avisosProvider.notifier).actualizar();
  }

  Future<void> _abrir(Map<String, dynamic> a) async {
    await _leida(a);
    final id = a['destinoId'];
    final ruta = switch (a['destino']) {
      'socio' => '/usuarios/$id',
      'personal' => '/personal/$id',
      'reporte' => '/mantenimiento/$id',
      'sugerencia' => '/opinion/$id',
      _ => null,
    };
    if (ruta != null && id != null && mounted) await context.push(ruta);
    _p.recargar();
  }

  Future<void> _todas() async {
    final r = await intentar(() => api.post('/api/avisos/leer-todas'));
    if (r != null) avisar(mensajeDe(r));
    ref.read(avisosProvider.notifier).actualizar();
    _p.recargar();
  }

  IconData _icono(String? tipo) => switch (tipo) {
        final t? when t.contains('sugerencia') => Icons.mark_email_unread_outlined,
        final t? when t.contains('calificacion') => Icons.star_half,
        final t? when t.contains('reporte') => Icons.build_outlined,
        final t? when t.contains('limite') || t.contains('entrada') => Icons.block,
        final t? when t.contains('venc') || t.contains('mensual') => Icons.event_busy,
        final t? when t.contains('evaluac') => Icons.star_outline,
        final t? when t.contains('jornada') => Icons.schedule,
        _ => Icons.notifications_none,
      };

  @override
  Widget build(BuildContext context) {
    return ListaPaginada(
      paginador: _p,
      maxAncho: 1000,
      titulo: _soloNoLeidas ? 'Sin leer' : 'Todos los avisos',
      vacio: _soloNoLeidas ? 'No tienes avisos sin leer.' : 'No hay avisos.',
      encabezado: [
        Cabecera('Avisos', acciones: [
          OutlinedButton.icon(onPressed: _todas, icon: const Icon(Icons.done_all), label: const Text('Marcar todos como leídos')),
        ]),
        Wrap(spacing: 8, children: [
          ChoiceChip(label: const Text('Todos'), selected: !_soloNoLeidas, onSelected: (_) {
            setState(() => _soloNoLeidas = false);
            _p.reiniciar();
          }),
          ListenableBuilder(
            listenable: _p,
            builder: (_, _) => ChoiceChip(
              label: Text('Sin leer (${aInt(_p.resumen?['noLeidas'])})'),
              selected: _soloNoLeidas,
              onSelected: (_) {
                setState(() => _soloNoLeidas = true);
                _p.reiniciar();
              },
            ),
          ),
        ]),
        separador,
      ],
      fila: (context, a) {
        final leida = a['leida'] == true;
        return FilaLista(
          fondo: leida ? Colors.white : const Color(0xFFFFF6FA),
          alTocar: () => _abrir(a),
          inicio: CircleAvatar(
            backgroundColor: leida ? const Color(0xFFF1EEFA) : const Color(0xFFFFE0EE),
            child: Icon(_icono(a['tipoEvento']), color: leida ? VG.gris : VG.fucsia, size: 20),
          ),
          titulo: Text(a['mensaje'] ?? '', style: VG.cuerpo(peso: leida ? FontWeight.w500 : FontWeight.w700, color: VG.texto)),
          subtitulo: Text('${fechaHora(a['fechaHora'])} · ${haceCuanto(a['fechaHora'])}'),
          fin: leida
              ? null
              : IconButton(
                  tooltip: 'Marcar como leído',
                  onPressed: () async {
                    await _leida(a);
                    _p.recargar();
                  },
                  icon: const Icon(Icons.mark_email_read_outlined),
                ),
        );
      },
    );
  }
}
