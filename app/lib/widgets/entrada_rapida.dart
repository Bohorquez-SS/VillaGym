import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../nucleo/api.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';

/// Registra la entrada de un socio por nombre o código.
/// Un lector QR/USB funciona solo: escribe el código y presiona Enter.
/// Si hay varios socios que coinciden, se elige uno de la lista.
/// Devuelve los datos de la entrada registrada o null.
Future<Map<String, dynamic>?> registrarEntradaRapida(BuildContext context, String texto) async {
  texto = texto.trim();
  if (texto.isEmpty) return null;
  try {
    final r = Map<String, dynamic>.from(await api.post('/api/asistencias/rapida', {'texto': texto}) as Map);
    if (r['registrada'] == true) {
      final e = Map<String, dynamic>.from(r['entrada'] as Map);
      avisar(e['mensaje']?.toString() ?? 'Entrada registrada.');
      return e;
    }
    final candidatos = (r['candidatos'] as List).map((x) => Map<String, dynamic>.from(x as Map)).toList();
    if (!context.mounted) return null;
    final elegido = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('¿Quién es «$texto»?'),
        children: [
          for (final s in candidatos)
            ListTile(
              leading: Foto(archivoId: s['fotoId'] as int?, nombre: s['nombre'] ?? ''),
              title: Text(s['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
              subtitle: Text([
                s['codigo'],
                s['estado'] == 'activo' ? (s['alDia'] == true ? 'al día' : 'mensualidad vencida') : 'inactivo',
                'entradas hoy: ${s['entradasHoy']}',
              ].join(' · ')),
              trailing: Icon(Icons.circle, size: 12, color: s['estado'] == 'activo' && s['alDia'] == true ? VG.verde : VG.rojo),
              onTap: () => Navigator.pop(c, s),
            ),
        ],
      ),
    );
    if (elegido == null) return null;
    return await registrarEntrada(elegido['id'] as int);
  } catch (e) {
    avisar(ApiError.desde(e).mensaje, error: true);
    return null;
  }
}

/// Registra la entrada de un socio conocido.
Future<Map<String, dynamic>?> registrarEntrada(int usuarioId) async {
  final r = await intentar(() => api.post('/api/asistencias', {'usuarioId': usuarioId}));
  if (r == null) return null;
  final e = Map<String, dynamic>.from(r as Map);
  avisar(e['mensaje']?.toString() ?? 'Entrada registrada.');
  return e;
}

/// Abre la cámara y devuelve el texto del primer QR leído.
/// En la web la cámara solo funciona en localhost o https.
Future<String?> escanearQr(BuildContext context) {
  return showDialog<String>(context: context, builder: (_) => const _DialogoQr());
}

class _DialogoQr extends StatefulWidget {
  const _DialogoQr();

  @override
  State<_DialogoQr> createState() => _DialogoQrState();
}

class _DialogoQrState extends State<_DialogoQr> {
  final _control = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool _listo = false;

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Escanear carnet'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(fit: StackFit.expand, children: [
                MobileScanner(
                  controller: _control,
                  onDetect: (c) {
                    if (_listo) return;
                    final v = c.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
                    if (v == null || v.trim().isEmpty) return;
                    _listo = true;
                    Navigator.pop(context, v.trim());
                  },
                  errorBuilder: (context, error) => Container(
                    color: Colors.black,
                    padding: const EdgeInsets.all(20),
                    alignment: Alignment.center,
                    child: Text(
                      kIsWeb
                          ? 'No se pudo usar la cámara. Permite el acceso en el navegador (solo funciona en localhost o https).'
                          : 'No se pudo usar la cámara. Revisa el permiso de cámara de la app.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 80, vertical: 50),
                    decoration: BoxDecoration(border: Border.all(color: VG.aqua, width: 3), borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Text('Apunta al código QR del carnet del socio.', style: VG.cuerpo(color: VG.gris)),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar'))],
    );
  }
}

/// Bloque «Entrada rápida»: campo + Enter + botón «Escanear QR».
class EntradaRapida extends StatefulWidget {
  const EntradaRapida({super.key, required this.alRegistrar, this.oscura = true});

  final ValueChanged<Map<String, dynamic>> alRegistrar;
  final bool oscura;

  @override
  State<EntradaRapida> createState() => _EntradaRapidaState();
}

class _EntradaRapidaState extends State<EntradaRapida> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  bool _enviando = false;

  Future<void> _enviar(String t) async {
    if (_enviando || t.trim().isEmpty) return;
    setState(() => _enviando = true);
    final r = await registrarEntradaRapida(context, t);
    if (!mounted) return;
    setState(() => _enviando = false);
    _texto.clear();
    _foco.requestFocus();
    if (r != null) widget.alRegistrar(r);
  }

  Future<void> _qr() async {
    final codigo = await escanearQr(context);
    if (codigo != null && mounted) await _enviar(codigo);
  }

  @override
  Widget build(BuildContext context) {
    final angosto = esAngosto(context);
    final campo = TextField(
      controller: _texto,
      focusNode: _foco,
      onSubmitted: _enviar,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        hintText: 'Nombre o código del socio + Enter',
        prefixIcon: const Icon(Icons.how_to_reg),
        suffixIcon: _enviando
            ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
            : IconButton(tooltip: 'Registrar entrada', onPressed: () => _enviar(_texto.text), icon: const Icon(Icons.arrow_forward)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
    );
    final qr = FilledButton.icon(
      onPressed: _qr,
      style: FilledButton.styleFrom(backgroundColor: VG.amarillo, foregroundColor: VG.indigo),
      icon: const Icon(Icons.qr_code_scanner),
      label: const Text('Escanear QR'),
    );
    final textos = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text('Entrada rápida', style: VG.titulo(size: 22, color: Colors.white)),
      const SizedBox(height: 2),
      Text('Escribe el nombre o el código, o usa el lector QR.', style: VG.cuerpo(color: Colors.white70, size: 13.5)),
    ]);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [VG.indigo, VG.indigo3]),
        borderRadius: BorderRadius.circular(18),
      ),
      child: angosto
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [textos, const SizedBox(height: 12), campo, const SizedBox(height: 10), qr])
          : Row(children: [
              Expanded(flex: 4, child: textos),
              const SizedBox(width: 16),
              Expanded(flex: 5, child: campo),
              const SizedBox(width: 10),
              qr,
            ]),
    );
  }
}
