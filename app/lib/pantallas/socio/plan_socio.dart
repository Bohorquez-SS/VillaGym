import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/config.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/app_socio.dart';
import '../../widgets/comunes.dart';
import '../../widgets/planes.dart' show nombreMetodo;

/// Mi plan: estado de la mensualidad, cómo renovar, planes y precios, pagos y entradas.
/// Siempre visible, también con la app restringida.
class PantallaPlanSocio extends StatefulWidget {
  const PantallaPlanSocio({super.key});

  @override
  State<PantallaPlanSocio> createState() => _PantallaPlanSocioState();
}

class _PantallaPlanSocioState extends State<PantallaPlanSocio> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final d = await api.getMapa('/api/socio/mensualidad');
      if (mounted) {
        setState(() {
          _d = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final acceso = Map<String, dynamic>.from(d['acceso'] as Map);
    final estado = acceso['estado']?.toString();
    final pagos = (d['pagos'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final entradas = (d['entradas'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final planes = (d['planes'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    return Contenido(
      maxAncho: 680,
      alRefrescar: _cargar,
      children: [
        Tarjeta(
          relleno: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, runSpacing: 6, children: [
              Etiqueta(textoAcceso(estado), color: colorAcceso(estado)),
              if (d['planActual'] != null) Etiqueta('Plan ${d['planActual']}', color: VG.indigo3, icono: Icons.sell_outlined),
            ]),
            const SizedBox(height: 12),
            Text(acceso['vence'] == null ? 'Sin plan activo' : 'Vence el ${fecha(acceso['vence'])}', style: VG.titulo(size: 24)),
            const SizedBox(height: 6),
            Text(acceso['mensaje']?.toString() ?? '', style: VG.cuerpo(color: VG.gris)),
            if (estado == 'gracia' || estado == 'restringido') ...[
              const SizedBox(height: 8),
              Text(
                'Después de vencer tienes ${plural(aInt(acceso['diasGracia']), 'día', 'días')} de gracia con la app completa. '
                'Luego tus rutinas y metas se ocultan hasta que renueves (tu historial de medidas sigue visible).',
                style: VG.cuerpo(size: 13, color: VG.gris),
              ),
            ],
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              BotonWhatsApp(d['whatsAppRenovar'] as String?, texto: acceso['vence'] == null ? 'Inscribirme por WhatsApp' : 'Renovar por WhatsApp'),
            ]),
            const SizedBox(height: 10),
            Text('También puedes renovar en recepción: ${Gimnasio.direccion}. Si renuevas antes de que venza, los meses nuevos empiezan cuando termine el actual.',
                style: VG.cuerpo(size: 12.5, color: VG.gris)),
          ]),
        ),
        separador,
        Row(children: [
          Expanded(child: Kpi(titulo: 'Entradas hoy', valor: '${d['entradasHoy']}/${d['maxEntradas']}', color: VG.violeta, icono: Icons.login)),
          const SizedBox(width: 12),
          Expanded(child: Kpi(titulo: 'Entradas totales', valor: numero(d['totalEntradas']), color: VG.aquaOscuro, icono: Icons.emoji_events_outlined)),
        ]),
        separador,
        Tarjeta(
          titulo: 'Planes y precios',
          icono: Icons.sell_outlined,
          child: Column(children: [
            for (final p in planes) ...[
              ListTile(
                title: Text(p['nombre']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                subtitle: Text([plural(aInt(p['meses']), 'mes', 'meses'), if ((p['descripcion'] ?? '').toString().isNotEmpty) p['descripcion']].join(' · ')),
                trailing: Text(bs(p['precio']), style: VG.cifra(size: 20, color: VG.fucsia)),
              ),
              const Divider(),
            ],
          ]),
        ),
        separador,
        Tarjeta(
          titulo: 'Mis pagos',
          icono: Icons.receipt_long_outlined,
          accion: Text('Total ${bs(d['totalPagado'])}', style: VG.cuerpo(size: 13, color: VG.gris, peso: FontWeight.w600)),
          child: pagos.isEmpty
              ? const Vacio('Sin pagos registrados.')
              : Column(children: [
                  for (final p in pagos) ...[
                    ListTile(
                      leading: Icon(p['vigente'] == true ? Icons.verified : Icons.receipt_outlined, color: p['vigente'] == true ? VG.verde : VG.gris),
                      title: Text('${p['plan'] ?? plural(aInt(p['meses']), 'mes', 'meses')} · ${bs(p['monto'])}', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                      subtitle: Text('${fecha(p['fechaInicio'])} – ${fecha(p['fechaFin'])} · ${nombreMetodo(p['metodoPago']?.toString())}'),
                      trailing: p['vigente'] == true ? const Etiqueta('Vigente', color: VG.verde) : null,
                    ),
                    const Divider(),
                  ],
                ]),
        ),
        separador,
        Tarjeta(
          titulo: 'Mis entradas',
          icono: Icons.login,
          child: entradas.isEmpty
              ? const Vacio('Todavía no registras entradas.')
              : Column(children: [
                  for (final e in entradas)
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: const Color(0xFFEFEAFB),
                        child: Text('${e['numeroEntrada']}', style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo, size: 12)),
                      ),
                      title: Text('${mayuscula(fechaLarga(e['hora']))} · ${hora(e['hora'])}', style: VG.cuerpo(peso: FontWeight.w600)),
                    ),
                ]),
        ),
      ],
    );
  }
}
