import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';

/// Colores y textos del estado de acceso a la app del socio (al día, gracia, restringido…).
Color colorAcceso(String? estado) => switch (estado) {
      'al_dia' => VG.verde,
      'por_vencer' => VG.amarilloTexto,
      'gracia' => VG.fucsia,
      _ => VG.rojo,
    };

String textoAcceso(String? estado) => switch (estado) {
      'al_dia' => 'App completa',
      'por_vencer' => 'Por vencer',
      'gracia' => 'En días de gracia',
      'restringido' => 'App restringida',
      'sin_plan' => 'Sin plan',
      _ => '—',
    };

/// Tarjeta de la ficha del socio (web del personal): activar la app móvil,
/// dar una contraseña temporal nueva o desactivarla.
class TarjetaAppSocio extends StatefulWidget {
  const TarjetaAppSocio({super.key, required this.usuarioId, required this.nombre});

  final int usuarioId;
  final String nombre;

  @override
  State<TarjetaAppSocio> createState() => _TarjetaAppSocioState();
}

class _TarjetaAppSocioState extends State<TarjetaAppSocio> {
  Map<String, dynamic>? _d;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final d = await api.getMapa('/api/usuarios/${widget.usuarioId}/app');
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

  Future<void> _activar(bool nueva) async {
    if (!nueva &&
        !await confirmar(context, 'Nueva contraseña temporal',
            '${widget.nombre} tendrá que entrar con la contraseña temporal y elegir una nueva. Sus sesiones abiertas se cerrarán.',
            si: 'Generar')) {
      return;
    }
    final r = await intentar(() => api.post('/api/usuarios/${widget.usuarioId}/app'));
    if (r is! Map || !mounted) return;
    await _cargar();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.phone_iphone, color: VG.fucsia, size: 36),
        title: Text(nueva ? 'App activada' : 'Contraseña restablecida'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(r['mensaje']?.toString() ?? '', style: VG.cuerpo()),
            const SizedBox(height: 16),
            _Credencial('Código', r['codigo']?.toString() ?? ''),
            const SizedBox(height: 8),
            _Credencial('Contraseña temporal', r['contrasenaTemporal']?.toString() ?? ''),
            const SizedBox(height: 12),
            Text('Entrégasela en persona. No se vuelve a mostrar.', style: VG.cuerpo(size: 12.5, color: VG.gris)),
          ]),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Listo'))],
      ),
    );
  }

  Future<void> _estado(bool activo) async {
    if (activo &&
        !await confirmar(context, 'Desactivar app', '${widget.nombre} ya no podrá entrar a la app móvil. Su sesión se cierra al instante.',
            si: 'Desactivar', peligro: true)) {
      return;
    }
    final r = await intentar(() => api.post('/api/usuarios/${widget.usuarioId}/app/estado'));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    Widget cuerpo;
    if (d == null) {
      cuerpo = _error != null ? VistaError(_error!, reintentar: _cargar) : const Padding(padding: EdgeInsets.all(24), child: Cargando());
    } else {
      final c = d['cuenta'] == null ? null : Map<String, dynamic>.from(d['cuenta'] as Map);
      final a = Map<String, dynamic>.from(d['acceso'] as Map);
      cuerpo = Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, children: [
            if (c == null)
              const Etiqueta('Sin app', color: VG.gris, icono: Icons.phonelink_off)
            else ...[
              Etiqueta(c['activo'] == true ? 'App activada' : 'App desactivada',
                  color: c['activo'] == true ? VG.aquaOscuro : VG.rojo, icono: Icons.phone_iphone),
              if (c['debeCambiar'] == true) const Etiqueta('Contraseña temporal', color: VG.amarilloTexto, icono: Icons.key),
              if (c['bloqueada'] == true) const Etiqueta('Bloqueada por intentos', color: VG.rojo, icono: Icons.lock_clock),
            ],
            Etiqueta(textoAcceso(a['estado']?.toString()), color: colorAcceso(a['estado']?.toString())),
          ]),
          const SizedBox(height: 10),
          Text(a['mensaje']?.toString() ?? '', style: VG.cuerpo(size: 13.5, color: VG.gris)),
          if (c != null) ...[
            const SizedBox(height: 6),
            Text(c['ultimoAcceso'] == null ? 'Todavía no entró a la app.' : 'Último acceso: ${fechaHora(c['ultimoAcceso'])}',
                style: VG.cuerpo(size: 13, color: VG.gris)),
          ],
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (c == null)
              FilledButton.icon(onPressed: () => _activar(true), icon: const Icon(Icons.phone_iphone), label: const Text('Activar app móvil'))
            else ...[
              OutlinedButton.icon(onPressed: () => _activar(false), icon: const Icon(Icons.key), label: const Text('Nueva contraseña temporal')),
              OutlinedButton.icon(
                onPressed: () => _estado(c['activo'] == true),
                style: OutlinedButton.styleFrom(foregroundColor: c['activo'] == true ? VG.rojo : VG.aquaOscuro),
                icon: Icon(c['activo'] == true ? Icons.phonelink_off : Icons.phone_iphone),
                label: Text(c['activo'] == true ? 'Desactivar app' : 'Reactivar app'),
              ),
            ],
          ]),
        ]),
      );
    }
    return Tarjeta(titulo: 'App del socio', icono: Icons.phone_iphone, child: cuerpo);
  }
}

class _Credencial extends StatelessWidget {
  const _Credencial(this.etiqueta, this.valor);

  final String etiqueta, valor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      decoration: BoxDecoration(color: VG.fondo, borderRadius: BorderRadius.circular(10), border: Border.all(color: VG.borde)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(etiqueta, style: VG.cuerpo(size: 12, color: VG.gris)),
            SelectableText(valor, style: VG.cifra(size: 22, color: VG.indigo)),
          ]),
        ),
        IconButton(
          tooltip: 'Copiar',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: valor));
            avisar('$etiqueta copiado.');
          },
          icon: const Icon(Icons.copy),
        ),
      ]),
    );
  }
}
