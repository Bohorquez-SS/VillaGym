import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/marco.dart';
import '../usuarios/carnet.dart' show generarCarnetPdf;

/// Carnet digital del socio. En recepción se escanea el QR (contiene solo el código,
/// igual que el carnet impreso); la API rechaza la entrada si el plan venció.
class PantallaCarnetSocio extends StatefulWidget {
  const PantallaCarnetSocio({super.key});

  @override
  State<PantallaCarnetSocio> createState() => _PantallaCarnetSocioState();
}

class _PantallaCarnetSocioState extends State<PantallaCarnetSocio> {
  Map<String, dynamic>? _c;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final c = await api.getMapa('/api/socio/carnet');
      if (mounted) {
        setState(() {
          _c = c;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _completo() async {
    final c = _c!;
    await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _QrCompleto(codigo: c['codigo'] ?? '', nombre: c['nombreCompleto'] ?? ''),
    ));
  }

  Future<void> _pdf() async {
    final c = _c!;
    await intentar(() async {
      final foto = await cargarRuta('/api/socio/foto');
      final bytes = await generarCarnetPdf(nombre: c['nombreCompleto'] ?? '', codigo: c['codigo'] ?? '', foto: foto, registro: fecha(c['fechaRegistro']));
      await Printing.sharePdf(bytes: bytes, filename: 'carnet_${c['codigo']}.pdf');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (c == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final vigente = c['vigente'] == true;
    return Contenido(
      maxAncho: 460,
      alRefrescar: _cargar,
      children: [
        _Tarjeta(c: c, vigente: vigente),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: _completo,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.qr_code_2),
          label: const Text('Mostrar QR en recepción'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(onPressed: _pdf, icon: const Icon(Icons.picture_as_pdf_outlined), label: const Text('Descargar carnet en PDF')),
        const SizedBox(height: 16),
        Text(
          vigente
              ? 'Muestra el QR en recepción para registrar tu entrada (hasta 3 por día).'
              : 'Tu plan no está vigente: recepción no podrá registrar tu entrada hasta que renueves.',
          textAlign: TextAlign.center,
          style: VG.cuerpo(size: 13, color: vigente ? VG.gris : VG.rojo, peso: vigente ? FontWeight.w400 : FontWeight.w600),
        ),
      ],
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.c, required this.vigente});

  final Map<String, dynamic> c;
  final bool vigente;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Carnet de ${c['nombreCompleto']}, código ${c['codigo']}',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [VG.indigo, VG.indigo3], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: VG.indigo.withValues(alpha: .35), blurRadius: 30, offset: const Offset(0, 16), spreadRadius: -10)],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
            child: Column(children: [
              Row(children: [
                const Marca(tamano: 22),
                const Spacer(),
                Text('SOCIO', style: VG.cuerpo(size: 13, color: VG.amarillo, peso: FontWeight.w800).copyWith(letterSpacing: 2)),
              ]),
              const SizedBox(height: 22),
              Row(children: [
                Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)),
                  child: Foto(ruta: '/api/socio/foto', nombre: c['nombreCompleto'] ?? '', tamano: 84),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c['nombreCompleto'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: VG.titulo(size: 22, color: Colors.white)),
                    const SizedBox(height: 4),
                    Text(c['codigo'] ?? '', style: VG.cifra(size: 26, color: VG.amarillo)),
                    const SizedBox(height: 2),
                    Text('Socio desde ${fecha(c['fechaRegistro'])}', style: VG.cuerpo(size: 12, color: Colors.white70)),
                  ]),
                ),
              ]),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
                child: QrImageView(data: c['qr'] ?? c['codigo'] ?? '', size: 190, padding: EdgeInsets.zero, semanticsLabel: 'Código QR ${c['codigo']}'),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: (vigente ? VG.aqua : VG.rojo).withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: vigente ? VG.aqua : VG.rojo),
                ),
                child: Text(
                  c['vence'] == null ? 'Sin plan activo' : (vigente ? 'Vigente hasta el ${fecha(c['vence'])}' : 'Venció el ${fecha(c['vence'])}'),
                  style: VG.cuerpo(color: Colors.white, peso: FontWeight.w700),
                ),
              ),
            ]),
          ),
          Row(children: [
            for (final col in [VG.fucsia, VG.amarillo, VG.aqua, VG.violeta]) Expanded(child: Container(height: 8, color: col)),
          ]),
        ]),
      ),
    );
  }
}

/// QR grande sobre fondo blanco y con el brillo al máximo, para que el lector de
/// recepción lo lea rápido. Al cerrar vuelve el brillo normal.
class _QrCompleto extends StatefulWidget {
  const _QrCompleto({required this.codigo, required this.nombre});

  final String codigo, nombre;

  @override
  State<_QrCompleto> createState() => _QrCompletoState();
}

class _QrCompletoState extends State<_QrCompleto> {
  bool get _brilloDisponible => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (_brilloDisponible) ScreenBrightness.instance.setApplicationScreenBrightness(1.0).catchError((_) {});
  }

  @override
  void dispose() {
    if (_brilloDisponible) ScreenBrightness.instance.resetApplicationScreenBrightness().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.white, foregroundColor: VG.indigo, title: const Text('Mi QR')),
      body: SafeArea(
        child: Center(
          child: LayoutBuilder(builder: (context, c) {
            final lado = (c.biggest.shortestSide - 48).clamp(180.0, 420.0);
            return Column(mainAxisSize: MainAxisSize.min, children: [
              QrImageView(data: widget.codigo, size: lado, padding: EdgeInsets.zero, semanticsLabel: 'Código QR ${widget.codigo}'),
              const SizedBox(height: 20),
              Text(widget.codigo, style: VG.cifra(size: 40)),
              const SizedBox(height: 6),
              Text(widget.nombre, style: VG.cuerpo(size: 16, color: VG.gris)),
            ]);
          }),
        ),
      ),
    );
  }
}
