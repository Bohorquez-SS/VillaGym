import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/sesion.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/marco.dart';
import '../../widgets/paginacion.dart';

/// Barra superior de la app del instructor (marca, nombre y menú de cuenta).
PreferredSizeWidget barraCoach(BuildContext context, WidgetRef ref, {String? titulo}) {
  final perfil = ref.watch(sesionProvider).perfil;
  return AppBar(
    backgroundColor: VG.indigo,
    foregroundColor: Colors.white,
    titleSpacing: titulo == null ? 16 : 0,
    title: titulo == null ? const Marca(tamano: 22) : Text(titulo, style: VG.titulo(size: 20, color: Colors.white)),
    actions: [
      PopupMenuButton<String>(
        tooltip: 'Mi cuenta',
        offset: const Offset(0, 48),
        onSelected: (v) async {
          if (v == 'clave') context.push('/coach/contrasena');
          if (v == 'salir' && await confirmar(context, 'Cerrar sesión', '¿Quieres salir de la app?', si: 'Salir')) {
            await ref.read(sesionProvider.notifier).salir();
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(enabled: false, child: Text('${perfil?.nombre ?? ''}\nInstructor · ${perfil?.usuario ?? ''}', style: VG.cuerpo(color: VG.gris, size: 13))),
          const PopupMenuItem(value: 'clave', child: ListTile(leading: Icon(Icons.key), title: Text('Cambiar contraseña'))),
          const PopupMenuItem(value: 'salir', child: ListTile(leading: Icon(Icons.logout), title: Text('Cerrar sesión'))),
        ],
        child: Padding(
          padding: const EdgeInsets.only(right: 14),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: VG.amarillo,
            child: Text(iniciales(perfil?.nombre), style: VG.cuerpo(size: 13, color: VG.indigo, peso: FontWeight.w800)),
          ),
        ),
      ),
    ],
  );
}

/// Inicio del instructor: resumen y buscador de socios.
class PantallaSociosCoach extends ConsumerStatefulWidget {
  const PantallaSociosCoach({super.key});

  @override
  ConsumerState<PantallaSociosCoach> createState() => _PantallaSociosCoachState();
}

class _PantallaSociosCoachState extends ConsumerState<PantallaSociosCoach> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  bool _mios = false;
  Map<String, dynamic>? _resumen;
  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/instructor/socios', {
        'buscar': _buscar.text,
        'misSocios': _mios,
        'pagina': pagina,
        'tamano': tamano,
      }));

  @override
  void initState() {
    super.initState();
    _p.reiniciar();
    _cargarResumen();
  }

  @override
  void dispose() {
    _p.dispose();
    _demora.cancelar();
    _buscar.dispose();
    super.dispose();
  }

  Future<void> _cargarResumen() async {
    try {
      final r = await api.getMapa('/api/instructor/inicio');
      if (mounted) setState(() => _resumen = r);
    } catch (_) {}
  }

  Future<void> _abrir(int id) async {
    await context.push('/coach/socio/$id');
    _p.recargar();
    _cargarResumen();
  }

  /// Calificación de los socios: anónima (sin nombres ni días).
  Widget _kpiCalificacion(Map<String, dynamic>? c) {
    final cantidad = aInt(c?['cantidad']);
    return Kpi(
      titulo: 'Te califican',
      valor: cantidad == 0 ? '—' : numero(aDouble(c!['promedio']), decimales: 1),
      icono: Icons.star_outline,
      color: VG.amarilloTexto,
      sub: cantidad == 0 ? const Text('Aún sin calificaciones') : Estrellas(aDouble(c!['promedio']), tamano: 14),
      alTocar: c == null ? null : () => _verCalificacion(c),
    );
  }

  Future<void> _verCalificacion(Map<String, dynamic> c) {
    final comentarios = [for (final x in (c['comentarios'] as List? ?? [])) Map<String, dynamic>.from(x as Map)];
    return showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Lo que dicen tus socios'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                aInt(c['cantidad']) == 0
                    ? 'Todavía nadie te calificó.'
                    : 'Promedio ${numero(aDouble(c['promedio']), decimales: 1)} con ${plural(aInt(c['cantidad']), 'calificación', 'calificaciones')}.'
                        '${c['promedioMesAnterior'] == null ? '' : ' El mes pasado: ${numero(aDouble(c['promedioMesAnterior']), decimales: 1)} (${aInt(c['cantidadMesAnterior'])}).'}',
                style: VG.cuerpo(peso: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text('Las calificaciones son anónimas. Los comentarios aparecen cuando termina el mes.', style: VG.cuerpo(size: 12.5, color: VG.gris)),
              const Divider(height: 22),
              if (comentarios.isEmpty)
                Text('Sin comentarios todavía.', style: VG.cuerpo(color: VG.gris))
              else
                for (final x in comentarios)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Estrellas(aDouble(x['puntuacion']), tamano: 14),
                        const SizedBox(width: 6),
                        Text(mayuscula(nombreMes(x['periodo'])), style: VG.cuerpo(size: 12.5, color: VG.gris)),
                      ]),
                      Text('«${x['comentario']}»', style: VG.cuerpo(size: 13.5)),
                    ]),
                  ),
            ]),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cerrar'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _resumen;
    return Scaffold(
      backgroundColor: VG.fondo,
      appBar: barraCoach(context, ref),
      body: ListaPaginada(
        paginador: _p,
        maxAncho: 900,
        titulo: 'Socios',
        vacio: _mios ? 'Todavía no asignaste rutinas.' : 'Ningún socio coincide con la búsqueda.',
        encabezado: [
          Text('Hola, ${(ref.watch(sesionProvider).perfil?.nombre ?? '').split(' ').first}', style: VG.titulo(size: 28)),
          const SizedBox(height: 4),
          Text('Busca al socio para medirlo o asignarle una rutina.', style: VG.cuerpo(color: VG.gris)),
          separador,
          RejillaKpis(maxColumnas: 4, hijos: [
            Kpi(titulo: 'Rutinas activas', valor: numero(r?['rutinasActivas'] ?? 0), icono: Icons.fitness_center, color: VG.fucsia),
            Kpi(titulo: 'Mediciones (semana)', valor: numero(r?['medicionesSemana'] ?? 0), icono: Icons.monitor_weight_outlined, color: VG.violeta),
            Kpi(titulo: 'Entrenaron hoy', valor: numero(r?['entrenaronHoy'] ?? 0), icono: Icons.local_fire_department_outlined, color: VG.aquaOscuro),
            _kpiCalificacion(r?['calificacion'] == null ? null : Map<String, dynamic>.from(r!['calificacion'] as Map)),
          ]),
          separador,
          Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            CampoBuscar(controller: _buscar, pista: 'Código o nombre del socio', alCambiar: (_) => _demora(_p.reiniciar)),
            FilterChip(
              label: const Text('Solo mis socios'),
              selected: _mios,
              onSelected: (v) {
                setState(() => _mios = v);
                _p.reiniciar();
              },
            ),
          ]),
          separador,
        ],
        fila: (context, u) {
          final rutina = u['rutina'] == null ? null : Map<String, dynamic>.from(u['rutina'] as Map);
          final vence = leerFecha(u['vence']);
          final vencido = vence == null || vence.isBefore(DateTime.now().subtract(const Duration(days: 1)));
          return FilaLista(
            alTocar: () => _abrir(u['id'] as int),
            inicio: Foto(ruta: u['fotoId'] == null ? null : '/api/instructor/socios/${u['id']}/foto', nombre: u['nombre'] ?? '', tamano: 42),
            titulo: Text(u['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
            subtitulo: Text([
              u['codigo'] ?? '',
              rutina == null ? 'Sin rutina' : '${rutina['nombre']}${rutina['mia'] == true ? '' : ' (${rutina['instructor']})'}',
              if (u['ultimaMedicion'] != null) 'medido ${fecha(u['ultimaMedicion'])}',
            ].join(' · ')),
            fin: Row(mainAxisSize: MainAxisSize.min, children: [
              if (vencido) const Tooltip(message: 'Mensualidad vencida', child: Icon(Icons.event_busy, color: VG.rojo, size: 20)),
              if (u['tieneApp'] == true) const Tooltip(message: 'Usa la app', child: Icon(Icons.phone_iphone, color: VG.aquaOscuro, size: 20)),
              const Icon(Icons.chevron_right),
            ]),
          );
        },
      ),
    );
  }
}
