import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';

String nombreMetodo(String? m) => switch (m) {
      'efectivo' => 'Efectivo',
      'qr' => 'QR',
      'transferencia' => 'Transferencia',
      'tarjeta' => 'Tarjeta',
      null || '' => '—',
      _ => mayuscula(m),
    };

/// Opciones de plan como tarjetas («1 mes · Bs 150»).
class SelectorPlan extends StatelessWidget {
  const SelectorPlan({super.key, required this.planes, required this.valor, required this.alCambiar});

  final List<Map<String, dynamic>> planes;
  final int? valor;
  final ValueChanged<int> alCambiar;

  @override
  Widget build(BuildContext context) {
    if (planes.isEmpty) return const Text('No hay planes activos. Un administrador debe crear uno.');
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final p in planes)
        _OpcionPlan(plan: p, elegido: p['id'] == valor, alTocar: () => alCambiar(p['id'] as int)),
    ]);
  }
}

class _OpcionPlan extends StatelessWidget {
  const _OpcionPlan({required this.plan, required this.elegido, required this.alTocar});

  final Map<String, dynamic> plan;
  final bool elegido;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final meses = aInt(plan['meses']);
    final precio = aDouble(plan['precio']) ?? 0;
    return Semantics(
      selected: elegido,
      button: true,
      child: Material(
        color: elegido ? VG.indigo : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: elegido ? VG.indigo : const Color(0xFFCFC7EA))),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: alTocar,
          child: Container(
            constraints: const BoxConstraints(minWidth: 140, minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(plan['nombre']?.toString() ?? '', style: VG.titulo(size: 17, color: elegido ? Colors.white : VG.indigo, peso: FontWeight.w800)),
              Text(bs(precio), style: VG.cuerpo(peso: FontWeight.w800, color: elegido ? VG.amarillo : VG.fucsia)),
              Text(meses <= 1 ? '1 mes' : '$meses meses · ${bs(precio / meses)}/mes',
                  style: VG.cuerpo(size: 12, color: elegido ? Colors.white70 : VG.gris)),
            ]),
          ),
        ),
      ),
    );
  }
}

class SelectorMetodo extends StatelessWidget {
  const SelectorMetodo({super.key, required this.metodos, required this.valor, required this.alCambiar});

  final List<String> metodos;
  final String valor;
  final ValueChanged<String> alCambiar;

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final m in metodos)
        ChoiceChip(
          label: Text(nombreMetodo(m)),
          selected: m == valor,
          onSelected: (_) => alCambiar(m),
        ),
    ]);
  }
}

List<Map<String, dynamic>> planesDe(Map<String, dynamic>? catalogos) =>
    ((catalogos?['planesActivos'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

List<String> metodosDe(Map<String, dynamic>? catalogos) =>
    ((catalogos?['metodosPago'] as List?) ?? const ['efectivo', 'qr', 'transferencia', 'tarjeta']).map((e) => e.toString()).toList();

/// Cobra un plan al socio (renovar o activar). Devuelve true si se registró.
Future<bool> cobrarPlan(BuildContext context, WidgetRef ref, {required int usuarioId, required String nombre, int? planSugerido, String? vence}) async {
  final cat = await ref.read(catalogosProvider.future).catchError((_) => <String, dynamic>{});
  final planes = planesDe(cat);
  final metodos = metodosDe(cat);
  if (!context.mounted) return false;
  int? plan = planes.any((p) => p['id'] == planSugerido) ? planSugerido : (planes.isEmpty ? null : planes.first['id'] as int);
  var metodo = metodos.first;
  var enviando = false;
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text('Cobrar mensualidad'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(nombre, style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 16)),
              if (vence != null) Text(vence, style: VG.cuerpo(color: VG.gris)),
              const SizedBox(height: 14),
              Text('Plan', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
              const SizedBox(height: 8),
              SelectorPlan(planes: planes, valor: plan, alCambiar: (v) => set(() => plan = v)),
              const SizedBox(height: 16),
              Text('Método de pago', style: VG.cuerpo(peso: FontWeight.w700, color: VG.gris)),
              const SizedBox(height: 8),
              SelectorMetodo(metodos: metodos, valor: metodo, alCambiar: (v) => set(() => metodo = v)),
              const SizedBox(height: 12),
              Text('Si todavía está al día, los meses nuevos empiezan al día siguiente de su vencimiento.',
                  style: VG.cuerpo(size: 12.5, color: VG.gris)),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton.icon(
            onPressed: plan == null || enviando
                ? null
                : () async {
                    set(() => enviando = true);
                    final ok = await intentar(() => api.post('/api/usuarios/$usuarioId/renovar', {'planId': plan, 'metodoPago': metodo}));
                    if (ok != null) avisar(mensajeDe(ok, 'Pago registrado.'));
                    if (c.mounted) {
                      if (ok != null) {
                        Navigator.pop(c, true);
                      } else {
                        set(() => enviando = false);
                      }
                    }
                  },
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Cobrar y activar'),
          ),
        ],
      ),
    ),
  );
  if (r == true) ref.read(avisosProvider.notifier).actualizar();
  return r ?? false;
}
