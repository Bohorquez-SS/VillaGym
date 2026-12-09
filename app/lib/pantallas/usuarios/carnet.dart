import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../nucleo/api.dart';
import '../../nucleo/config.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/marco.dart';

/// Carnet del socio (85,6 × 54 mm, tamaño tarjeta). El QR contiene solo el código.
class PantallaCarnet extends StatefulWidget {
  const PantallaCarnet({super.key, required this.id});

  final int id;

  @override
  State<PantallaCarnet> createState() => _PantallaCarnetState();
}

class _PantallaCarnetState extends State<PantallaCarnet> {
  Map<String, dynamic>? _u;
  Uint8List? _foto;
  Object? _error;
  bool _generando = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final u = await api.getMapa('/api/usuarios/${widget.id}');
      final fotoId = u['fotoId'] as int?;
      final foto = fotoId == null ? null : await cargarArchivo(fotoId);
      if (mounted) {
        setState(() {
          _u = u;
          _foto = foto;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  String get _archivo => 'carnet-${_u?['codigo'] ?? widget.id}.pdf';

  Future<Uint8List> _pdf() => generarCarnetPdf(
        nombre: _u!['nombreCompleto'] ?? '',
        codigo: _u!['codigo'] ?? '',
        foto: _foto,
        registro: fecha(_u!['fechaRegistro']),
      );

  Future<void> _imprimir() async {
    setState(() => _generando = true);
    try {
      final bytes = await _pdf();
      await Printing.layoutPdf(onLayout: (_) async => bytes, name: _archivo, format: formatoCarnet);
    } catch (e) {
      avisar('No se pudo generar el carnet: $e', error: true);
    }
    if (mounted) setState(() => _generando = false);
  }

  Future<void> _compartir() async {
    setState(() => _generando = true);
    try {
      await Printing.sharePdf(bytes: await _pdf(), filename: _archivo);
    } catch (e) {
      avisar('No se pudo compartir el carnet: $e', error: true);
    }
    if (mounted) setState(() => _generando = false);
  }

  @override
  Widget build(BuildContext context) {
    final u = _u;
    if (u == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    return Contenido(maxAncho: 900, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => context.canPop() ? context.pop() : context.go('/usuarios/${widget.id}'),
          icon: const Icon(Icons.arrow_back),
          label: const Text('Ficha del socio'),
        ),
      ),
      Cabecera('Carnet', subtitulo: 'Tamaño tarjeta: 85,6 × 54 mm', acciones: [
        FilledButton.icon(
          onPressed: _generando ? null : _imprimir,
          icon: const Icon(Icons.print_outlined),
          label: const Text('Imprimir / Guardar PDF'),
        ),
        if (!kIsWeb)
          OutlinedButton.icon(onPressed: _generando ? null : _compartir, icon: const Icon(Icons.share_outlined), label: const Text('Compartir')),
      ]),
      const SizedBox(height: 8),
      Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AspectRatio(aspectRatio: 85.6 / 54, child: _VistaCarnet(u: u, foto: _foto)),
        ),
      ),
      const SizedBox(height: 16),
      Center(
        child: Text('En recepción se escanea el QR para registrar la entrada.', textAlign: TextAlign.center, style: VG.cuerpo(color: VG.gris)),
      ),
    ]);
  }
}

class _VistaCarnet extends StatelessWidget {
  const _VistaCarnet({required this.u, this.foto});

  final Map<String, dynamic> u;
  final Uint8List? foto;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final k = c.maxWidth / 520; // escala
      return Semantics(
        label: 'Carnet de ${u['nombreCompleto']}, código ${u['codigo']}',
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22 * k),
            gradient: const LinearGradient(colors: [VG.indigo, VG.indigo3], begin: Alignment.topLeft, end: Alignment.bottomRight),
            boxShadow: [BoxShadow(color: VG.indigo.withValues(alpha: .35), blurRadius: 30, offset: const Offset(0, 16), spreadRadius: -10)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(children: [
            Positioned(left: 0, right: 0, bottom: 0, height: 10 * k, child: Row(children: [
              for (final col in [VG.fucsia, VG.amarillo, VG.aqua, VG.violeta]) Expanded(child: Container(color: col)),
            ])),
            Padding(
              padding: EdgeInsets.fromLTRB(24 * k, 20 * k, 24 * k, 26 * k),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Marca(tamano: 22 * k),
                  const Spacer(),
                  Text('SOCIO', style: VG.cuerpo(size: 13 * k, color: VG.amarillo, peso: FontWeight.w800).copyWith(letterSpacing: 2)),
                ]),
                const Spacer(),
                Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Container(
                    width: 110 * k,
                    height: 130 * k,
                    decoration: BoxDecoration(color: const Color(0xFFEDE7FB), borderRadius: BorderRadius.circular(14 * k), border: Border.all(color: Colors.white, width: 3 * k)),
                    clipBehavior: Clip.antiAlias,
                    alignment: Alignment.center,
                    child: foto != null
                        ? Image.memory(foto!, fit: BoxFit.cover, width: double.infinity, height: double.infinity)
                        : Text(iniciales(u['nombreCompleto']), style: VG.titulo(size: 40 * k, color: const Color(0xFF7D6CB8))),
                  ),
                  SizedBox(width: 18 * k),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(u['nombreCompleto'] ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: VG.titulo(size: 26 * k, color: Colors.white)),
                      SizedBox(height: 6 * k),
                      Text(u['codigo'] ?? '', style: VG.cifra(size: 28 * k, color: VG.amarillo)),
                      SizedBox(height: 4 * k),
                      Text('Socio desde ${fecha(u['fechaRegistro'])}', style: VG.cuerpo(size: 12 * k, color: Colors.white70)),
                    ]),
                  ),
                  Container(
                    padding: EdgeInsets.all(8 * k),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12 * k)),
                    child: QrImageView(data: u['codigo'] ?? '', size: 120 * k, padding: EdgeInsets.zero, semanticsLabel: 'Código QR ${u['codigo']}'),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      );
    });
  }
}

final formatoCarnet = PdfPageFormat(85.6 * PdfPageFormat.mm, 54 * PdfPageFormat.mm, marginAll: 0);

/// Genera el PDF del carnet (una página del tamaño de una tarjeta).
Future<Uint8List> generarCarnetPdf({required String nombre, required String codigo, Uint8List? foto, required String registro}) async {
  const indigo = PdfColor.fromInt(0xFF160B33);
  const indigo3 = PdfColor.fromInt(0xFF34206B);
  const amarillo = PdfColor.fromInt(0xFFFFD23F);
  const colores = [PdfColor.fromInt(0xFFFF2E88), amarillo, PdfColor.fromInt(0xFF00E5C7), PdfColor.fromInt(0xFF8B5CF6)];
  final negrita = pw.Font.helveticaBold();
  final normal = pw.Font.helvetica();
  final mm = PdfPageFormat.mm;
  final doc = pw.Document(title: 'Carnet $codigo', author: Gimnasio.nombre);
  doc.addPage(pw.Page(
    pageFormat: formatoCarnet,
    build: (_) => pw.Container(
      decoration: const pw.BoxDecoration(gradient: pw.LinearGradient(colors: [indigo, indigo3], begin: pw.Alignment.topLeft, end: pw.Alignment.bottomRight)),
      child: pw.Stack(children: [
        pw.Positioned(left: 0, right: 0, bottom: 0, child: pw.Row(children: [
          for (final c in colores) pw.Expanded(child: pw.Container(height: 1.6 * mm, color: c)),
        ])),
        pw.Padding(
          padding: pw.EdgeInsets.fromLTRB(4 * mm, 3.4 * mm, 4 * mm, 4.4 * mm),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Row(children: [
              pw.RichText(text: pw.TextSpan(children: [
                pw.TextSpan(text: 'Villa', style: pw.TextStyle(font: normal, fontSize: 11, color: PdfColors.white)),
                pw.TextSpan(text: 'Gym', style: pw.TextStyle(font: negrita, fontSize: 11, color: amarillo)),
              ])),
              pw.Spacer(),
              pw.Text('SOCIO', style: pw.TextStyle(font: negrita, fontSize: 6.5, color: amarillo, letterSpacing: 1.5)),
            ]),
            pw.Spacer(),
            pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
              pw.Container(
                width: 18 * mm,
                height: 22 * mm,
                decoration: pw.BoxDecoration(color: const PdfColor.fromInt(0xFFEDE7FB), border: pw.Border.all(color: PdfColors.white, width: 1.2), borderRadius: pw.BorderRadius.circular(2 * mm)),
                alignment: pw.Alignment.center,
                child: foto != null
                    ? pw.ClipRRect(horizontalRadius: 2 * mm, verticalRadius: 2 * mm, child: pw.Image(pw.MemoryImage(foto), fit: pw.BoxFit.cover, width: 18 * mm, height: 22 * mm))
                    : pw.Text(iniciales(nombre), style: pw.TextStyle(font: negrita, fontSize: 16, color: const PdfColor.fromInt(0xFF7D6CB8))),
              ),
              pw.SizedBox(width: 3 * mm),
              pw.Expanded(
                child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                  pw.Text(nombre, maxLines: 2, style: pw.TextStyle(font: negrita, fontSize: 10.5, color: PdfColors.white)),
                  pw.SizedBox(height: 1 * mm),
                  pw.Text(codigo, style: pw.TextStyle(font: negrita, fontSize: 12, color: amarillo)),
                  pw.SizedBox(height: .6 * mm),
                  pw.Text('Socio desde $registro', style: pw.TextStyle(font: normal, fontSize: 5.5, color: PdfColors.grey300)),
                ]),
              ),
              pw.Container(
                padding: pw.EdgeInsets.all(1.2 * mm),
                decoration: pw.BoxDecoration(color: PdfColors.white, borderRadius: pw.BorderRadius.circular(1.6 * mm)),
                child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: codigo, width: 19 * mm, height: 19 * mm),
              ),
            ]),
          ]),
        ),
      ]),
    ),
  ));
  return doc.save();
}
