import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/seguimiento.dart';
import 'estado_socio.dart';
import 'marco_socio.dart';

/// Rutina asignada por el instructor, día por día. Se guarda una copia para verla
/// sin conexión; si la app queda restringida la copia se borra y se muestra el bloqueo.
class PantallaRutinaSocio extends ConsumerStatefulWidget {
  const PantallaRutinaSocio({super.key});

  @override
  ConsumerState<PantallaRutinaSocio> createState() => _PantallaRutinaSocioState();
}

class _PantallaRutinaSocioState extends ConsumerState<PantallaRutinaSocio> {
  Map<String, dynamic>? _rutina;
  bool _cargado = false, _bloqueada = false, _copia = false;
  Object? _error;
  int? _dia;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await api.getMapa('/api/socio/rutina');
      final rutina = r['rutina'] == null ? null : Map<String, dynamic>.from(r['rutina'] as Map);
      await CacheRutina.guardar(rutina);
      if (!mounted) return;
      setState(() {
        _rutina = rutina;
        _cargado = true;
        _bloqueada = false;
        _copia = false;
        _error = null;
        _dia ??= rutina == null ? null : aInt(rutina['diaSugerido']);
      });
    } catch (e) {
      if (esRestringido(e)) {
        await CacheRutina.borrar();
        ref.read(inicioSocioProvider.notifier).refrescar();
        if (mounted) {
          setState(() {
            _bloqueada = true;
            _cargado = true;
            _rutina = null;
          });
        }
        return;
      }
      // Sin conexión: se muestra la copia guardada (si hay)
      final copia = e is ApiError && e.sinConexion ? await CacheRutina.leer() : null;
      if (!mounted) return;
      setState(() {
        if (copia != null) {
          _rutina = copia;
          _copia = true;
          _cargado = true;
          _dia ??= aInt(copia['diaSugerido']);
        } else {
          _error = e;
        }
      });
    }
  }

  Future<void> _completar(int dia) async {
    final sensacion = await pedirSensacion(context, dia);
    if (sensacion == null) return;
    final r = await intentar(() => api.post('/api/socio/rutina/completar', {'dia': dia, 'sensacion': sensacion == 0 ? null : sensacion}));
    if (r != null) {
      avisar(mensajeDe(r));
      await _cargar();
      ref.read(inicioSocioProvider.notifier).refrescar();
    }
  }

  Future<void> _deshacer(int dia) async {
    if (await intentar(() => api.delete('/api/socio/rutina/completar/$dia')) != null) {
      await _cargar();
      ref.read(inicioSocioProvider.notifier).refrescar();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Si el estado de acceso cambia (p. ej. renovó), se vuelve a pedir la rutina
    ref.listen(inicioSocioProvider, (antes, ahora) {
      final a = antes?.value?['acceso'], b = ahora.value?['acceso'];
      if (a is Map && b is Map && a['completo'] != b['completo']) _cargar();
    });

    if (_bloqueada) return const VistaBloqueo();
    if (!_cargado) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final r = _rutina;
    if (r == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Vacio('Tu instructor todavía no te asignó una rutina. Pídesela en la sala: la verás aquí al instante.'),
        ),
      );
    }

    final dias = (r['diasRutina'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final dia = (_dia ?? 1).clamp(1, dias.length);
    final actual = dias[dia - 1];
    final ejercicios = (actual['ejercicios'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final hecho = actual['completadoHoy'] == true;
    final historial = (r['historial'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    return Contenido(
      maxAncho: 680,
      alRefrescar: _cargar,
      children: [
        if (_copia)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Etiqueta('Sin conexión: mostrando la copia guardada', color: VG.amarilloTexto, icono: Icons.cloud_off),
          ),
        Card(
          color: VG.indigo,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['nombre']?.toString() ?? '', style: VG.titulo(size: 24, color: Colors.white)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                Etiqueta(r['objetivo']?.toString() ?? '', color: VG.amarillo, icono: Icons.flag_outlined),
                Etiqueta(plural(aInt(r['dias']), 'día', 'días'), color: VG.aqua, icono: Icons.calendar_view_week),
                Etiqueta('${r['estaSemana']} esta semana', color: VG.fucsia, icono: Icons.local_fire_department_outlined),
              ]),
              const SizedBox(height: 10),
              Text('Asignada por ${r['instructor'] ?? 'tu instructor'} el ${fecha(r['fechaCreacion'])}', style: VG.cuerpo(color: Colors.white70, size: 13)),
              if ((r['indicaciones'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(r['indicaciones'].toString(), style: VG.cuerpo(color: Colors.white, size: 14)),
              ],
            ]),
          ),
        ),
        separador,
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final d in dias)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  avatar: d['completadoHoy'] == true ? const Icon(Icons.check_circle, color: VG.verde, size: 18) : null,
                  label: Text('Día ${d['dia']}${aInt(d['dia']) == aInt(r['diaSugerido']) ? ' · hoy' : ''}'),
                  selected: aInt(d['dia']) == dia,
                  onSelected: (_) => setState(() => _dia = aInt(d['dia'])),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Text(
          actual['ultimaVez'] == null ? 'Todavía no hiciste este día.' : 'Última vez: ${fecha(actual['ultimaVez'])}',
          style: VG.cuerpo(size: 12.5, color: VG.gris),
        ),
        separador,
        for (var i = 0; i < ejercicios.length; i++) ...[
          TarjetaEjercicio(e: ejercicios[i], numeroOrden: i + 1),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        if (!_copia)
          hecho
              ? OutlinedButton.icon(
                  onPressed: () => _deshacer(dia),
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), foregroundColor: VG.verde),
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Completado hoy · deshacer'),
                )
              : FilledButton.icon(
                  onPressed: () => _completar(dia),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  icon: const Icon(Icons.done_all),
                  label: Text('Terminé el día $dia'),
                ),
        separador,
        if (historial.isNotEmpty)
          Tarjeta(
            titulo: 'Entrenamientos recientes',
            icono: Icons.history,
            child: Column(children: [
              for (final h in historial.take(10))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.check_circle_outline, color: VG.verde),
                  title: Text('Día ${h['dia']} · ${mayuscula(fechaLarga(h['fecha']))}', style: VG.cuerpo(peso: FontWeight.w600)),
                  subtitle: h['sensacion'] == null ? null : Text(textoSensacion(h['sensacion'])),
                ),
            ]),
          ),
      ],
    );
  }
}
