import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/sesion.dart';
import '../../nucleo/tema.dart';
import '../../widgets/app_socio.dart';
import '../../widgets/archivos.dart';
import '../../widgets/comunes.dart';
import '../../widgets/entrada_rapida.dart';
import '../../widgets/planes.dart';

/// Ficha del socio: datos, mensualidad, pagos, entradas, WhatsApp y carnet.
class PantallaFichaUsuario extends ConsumerStatefulWidget {
  const PantallaFichaUsuario({super.key, required this.id});

  final int id;

  @override
  ConsumerState<PantallaFichaUsuario> createState() => _PantallaFichaUsuarioState();
}

class _PantallaFichaUsuarioState extends ConsumerState<PantallaFichaUsuario> {
  Map<String, dynamic>? _u;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final u = await api.getMapa('/api/usuarios/${widget.id}');
      if (mounted) {
        setState(() {
          _u = u;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _foto() async {
    final a = await elegirFoto(context);
    if (a == null) return;
    final r = await intentar(() => api.put('/api/usuarios/${widget.id}/foto', FormData.fromMap({'foto': a.parte()})));
    if (r != null) {
      avisar(mensajeDe(r, 'Foto actualizada.'));
      _cargar();
    }
  }

  Future<void> _estado() async {
    final u = _u!;
    final activo = u['estado'] == 'activo';
    if (activo && !await confirmar(context, 'Desactivar socio', '${u['nombreCompleto']} no podrá registrar entradas mientras esté inactivo.', si: 'Desactivar', peligro: true)) {
      return;
    }
    final r = await intentar(() => api.post('/api/usuarios/${widget.id}/estado'));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _entrada() async {
    if (await registrarEntrada(widget.id) != null) {
      _cargar();
      ref.read(avisosProvider.notifier).actualizar();
    }
  }

  Future<void> _anular(Map<String, dynamic> pago) async {
    final mov = pago['movimiento'] as Map?;
    if (mov == null) return;
    final motivo = await pedirTexto(context, 'Anular pago',
        etiqueta: 'Motivo de la anulación',
        ayuda: 'El pago de ${bs(pago['monto'])} (${fecha(pago['fechaInicio'])} – ${fecha(pago['fechaFin'])}) quedará anulado en la caja con tu nombre. '
            'Si era el único pago vigente, el socio queda inactivo.',
        si: 'Anular pago',
        lineas: 2);
    if (motivo == null) return;
    final r = await intentar(() => api.post('/api/finanzas/movimientos/${mov['id']}/anular', {'motivo': motivo}));
    if (r != null) {
      avisar(mensajeDe(r, 'Pago anulado.'));
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    if (u == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final admin = ref.watch(sesionProvider).esAdmin;
    final m = Map<String, dynamic>.from(u['mensualidad'] as Map);
    final alDia = m['alDia'] == true;
    final activo = u['estado'] == 'activo';
    final pagos = (u['pagos'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final entradas = (u['entradas'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final hoy = aInt(u['entradasHoy']);

    final cabecera = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Wrap(spacing: 20, runSpacing: 16, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Stack(children: [
            Foto(archivoId: u['fotoId'] as int?, nombre: u['nombreCompleto'] ?? '', tamano: 96),
            Positioned(
              right: -4,
              bottom: -4,
              child: IconButton.filled(
                tooltip: 'Cambiar foto',
                style: IconButton.styleFrom(backgroundColor: VG.fucsia, minimumSize: const Size(40, 40)),
                onPressed: _foto,
                icon: const Icon(Icons.photo_camera, size: 18),
              ),
            ),
          ]),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u['nombreCompleto'] ?? '', style: VG.titulo(size: 28)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                Etiqueta(u['codigo'] ?? '', color: VG.indigo3, icono: Icons.qr_code),
                Etiqueta(textoEstado(u['estado']), color: colorEstado(u['estado'])),
                Etiqueta(m['texto']?.toString() ?? '', color: alDia ? VG.verde : VG.rojo, icono: Icons.event),
                Etiqueta('$hoy/3 entradas hoy', color: hoy >= 3 ? VG.fucsia : VG.violeta, icono: Icons.login),
              ]),
            ]),
          ),
        ]),
      ),
    );

    final acciones = Wrap(spacing: 8, runSpacing: 8, children: [
      FilledButton.icon(
        onPressed: activo && alDia && hoy < 3 ? _entrada : null,
        icon: const Icon(Icons.login),
        label: const Text('Registrar entrada'),
      ),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: VG.indigo),
        onPressed: () async {
          if (await cobrarPlan(context, ref, usuarioId: widget.id, nombre: u['nombreCompleto'] ?? '', vence: m['texto']?.toString())) {
            _cargar();
          }
        },
        icon: const Icon(Icons.payments_outlined),
        label: Text(alDia ? 'Renovar mensualidad' : 'Cobrar y activar'),
      ),
      BotonWhatsApp(u['whatsApp'] as String?),
      OutlinedButton.icon(onPressed: () => context.push('/usuarios/${widget.id}/carnet'), icon: const Icon(Icons.badge_outlined), label: const Text('Carnet')),
      OutlinedButton.icon(
        onPressed: () async {
          await context.push('/usuarios/${widget.id}/editar');
          _cargar();
        },
        icon: const Icon(Icons.edit_outlined),
        label: const Text('Editar'),
      ),
      OutlinedButton.icon(
        onPressed: _estado,
        style: OutlinedButton.styleFrom(foregroundColor: activo ? VG.rojo : VG.aquaOscuro),
        icon: Icon(activo ? Icons.person_off_outlined : Icons.person_outline),
        label: Text(activo ? 'Desactivar' : 'Activar'),
      ),
    ]);

    final datos = Tarjeta(
      titulo: 'Datos',
      icono: Icons.person_outline,
      relleno: const EdgeInsets.all(16),
      child: Column(children: [
        Dato('Código', u['codigo']),
        Dato('Teléfono', u['telefono']),
        Dato('Correo', u['email']),
        Dato('Nacimiento', u['fechaNacimiento'] == null ? null : fecha(u['fechaNacimiento'])),
        Dato('Registrado', '${fecha(u['fechaRegistro'])}${u['registradoPor'] == null ? '' : ' por ${u['registradoPor']}'}'),
        Dato('Mensualidad', m['vence'] == null ? m['texto'] : '${m['texto']} (${fecha(m['vence'])})'),
        Dato('Entradas totales', numero(u['totalEntradas'])),
      ]),
    );

    final listaPagos = Tarjeta(
      titulo: 'Pagos',
      icono: Icons.receipt_long_outlined,
      child: pagos.isEmpty
          ? const Vacio('Sin pagos registrados.')
          : Column(children: [
              for (final p in pagos) ...[
                _FilaPago(pago: p, admin: admin, alAnular: () => _anular(p)),
                const Divider(),
              ],
            ]),
    );

    final listaEntradas = Tarjeta(
      titulo: 'Últimas entradas',
      icono: Icons.login,
      child: entradas.isEmpty
          ? const Vacio('Todavía no registra entradas.')
          : Column(children: [
              for (final e in entradas)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 16,
                    backgroundColor: const Color(0xFFEFEAFB),
                    child: Text('${e['numeroEntrada']}', style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo, size: 13)),
                  ),
                  title: Text('${mayuscula(fechaLarga(e['hora']))} · ${hora(e['hora'])}', style: VG.cuerpo(peso: FontWeight.w600)),
                  subtitle: Text('Registró ${e['registradoPor'] ?? '—'}'),
                ),
            ]),
    );

    return Contenido(
      alRefrescar: _cargar,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.canPop() ? context.pop() : context.go('/usuarios'),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Socios'),
          ),
        ),
        cabecera,
        separador,
        acciones,
        separador,
        DosColumnas(flexIzq: 1, flexDer: 1, izquierda: datos, derecha: listaPagos),
        separador,
        DosColumnas(
          flexIzq: 1,
          flexDer: 1,
          izquierda: TarjetaAppSocio(usuarioId: widget.id, nombre: u['nombreCompleto'] ?? ''),
          derecha: listaEntradas,
        ),
      ],
    );
  }
}

class _FilaPago extends StatelessWidget {
  const _FilaPago({required this.pago, required this.admin, required this.alAnular});

  final Map<String, dynamic> pago;
  final bool admin;
  final VoidCallback alAnular;

  @override
  Widget build(BuildContext context) {
    final mov = pago['movimiento'] == null ? null : Map<String, dynamic>.from(pago['movimiento'] as Map);
    final anulado = pago['anulada'] == true || mov?['anulado'] == true;
    final tachado = anulado ? const TextStyle(decoration: TextDecoration.lineThrough, color: Color(0xFF9A93B3)) : const TextStyle();
    return Container(
      color: anulado ? const Color(0xFFFBF9FD) : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${pago['plan'] ?? '${pago['meses']} mes(es)'} · ${bs(pago['monto'])}',
                style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo).merge(tachado)),
            Text('${fecha(pago['fechaInicio'])} – ${fecha(pago['fechaFin'])} · ${nombreMetodo(mov?['metodoPago'])}',
                style: VG.cuerpo(size: 13, color: VG.gris).merge(tachado)),
            Text('Registró ${pago['registradoPor'] ?? '—'} el ${fechaHora(pago['fechaRegistro'])}', style: VG.cuerpo(size: 12, color: VG.gris)),
            if (anulado && mov != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('Anulado por ${mov['anuladoPor'] ?? '—'} el ${fechaHora(mov['fechaAnulacion'])}: ${mov['motivoAnulacion'] ?? ''}',
                    style: VG.cuerpo(size: 12, color: const Color(0xFFC0264F), peso: FontWeight.w600)),
              ),
          ]),
        ),
        if (admin && !anulado && mov != null)
          TextButton(onPressed: alAnular, style: TextButton.styleFrom(foregroundColor: VG.rojo), child: const Text('Anular')),
      ]),
    );
  }
}
