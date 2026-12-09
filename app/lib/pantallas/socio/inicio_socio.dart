import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/app_socio.dart';
import '../../widgets/comunes.dart';
import '../../widgets/seguimiento.dart';
import 'estado_socio.dart';

/// Inicio del socio: estado del plan, entradas de hoy, último peso y rutina del día.
class PantallaInicioSocio extends ConsumerWidget {
  const PantallaInicioSocio({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(inicioSocioProvider);
    final d = async.value;
    if (d == null) {
      return async.hasError
          ? VistaError(async.error!, reintentar: () => ref.read(inicioSocioProvider.notifier).refrescar())
          : const Cargando();
    }
    final acceso = Map<String, dynamic>.from(d['acceso'] as Map);
    final completo = accesoCompleto(acceso);
    final hoy = aInt(d['entradasHoy']), max = aInt(d['maxEntradas']);
    final medicion = d['ultimaMedicion'] == null ? null : Map<String, dynamic>.from(d['ultimaMedicion'] as Map);
    final rutina = d['rutina'] == null ? null : Map<String, dynamic>.from(d['rutina'] as Map);

    return Contenido(
      maxAncho: 640,
      alRefrescar: () => ref.read(inicioSocioProvider.notifier).refrescar(),
      children: [
        Text('Hola, ${(d['nombres'] ?? '').toString().split(' ').first}', style: VG.titulo(size: 30)),
        const SizedBox(height: 4),
        Text(mayuscula(fechaLarga(DateTime.now())), style: VG.cuerpo(color: VG.gris)),
        separador,
        _TarjetaPlan(acceso: acceso, alTocar: () => context.go('/socio/plan')),
        separador,
        Row(children: [
          Expanded(
            child: Kpi(
              titulo: 'Entradas hoy',
              valor: '$hoy/$max',
              color: hoy >= max ? VG.fucsia : VG.violeta,
              icono: Icons.login,
              sub: Text(
                  const {'gracia', 'restringido', 'sin_plan'}.contains(acceso['estado'])
                      ? 'Renueva para volver a entrar'
                      : hoy >= max
                          ? 'Llegaste al máximo de hoy'
                          : 'Puedes entrar ${plural(max - hoy, 'vez más', 'veces más')}',
                  style: VG.cuerpo(size: 12, color: VG.gris)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Kpi(
              titulo: 'Este mes',
              valor: numero(d['entradasMes']),
              color: VG.aquaOscuro,
              icono: Icons.calendar_month_outlined,
              sub: Text(plural(aInt(d['entradasMes']), 'entrada', 'entradas'), style: VG.cuerpo(size: 12, color: VG.gris)),
            ),
          ),
        ]),
        separador,
        Tarjeta(
          titulo: 'Rutina de hoy',
          icono: Icons.fitness_center,
          relleno: const EdgeInsets.all(16),
          child: !completo
              ? Row(children: [
                  const Icon(Icons.lock_outline, color: VG.fucsia),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Renueva tu plan para ver tu rutina.', style: VG.cuerpo(color: VG.gris))),
                ])
              : rutina == null
                  ? Text('Tu instructor todavía no te asignó una rutina. Pídesela en la sala.', style: VG.cuerpo(color: VG.gris))
                  : Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(rutina['nombre']?.toString() ?? '', style: VG.cuerpo(peso: FontWeight.w800, color: VG.indigo, size: 16)),
                          const SizedBox(height: 2),
                          Text(
                            rutina['hechaHoy'] == true
                                ? '¡Hoy ya entrenaste! Mañana toca el día ${rutina['diaSugerido']}.'
                                : 'Hoy toca el día ${rutina['diaSugerido']} de ${rutina['dias']}.',
                            style: VG.cuerpo(color: VG.gris),
                          ),
                        ]),
                      ),
                      FilledButton(onPressed: () => context.go('/socio/rutina'), child: const Text('Entrenar')),
                    ]),
        ),
        separador,
        Tarjeta(
          titulo: 'Mi progreso',
          icono: Icons.monitor_weight_outlined,
          accion: TextButton(onPressed: () => context.go('/socio/progreso'), child: const Text('Ver todo')),
          relleno: const EdgeInsets.all(16),
          child: medicion == null
              ? Text('Aún no hay mediciones. Pide a tu instructor tu evaluación inicial.', style: VG.cuerpo(color: VG.gris))
              : Wrap(spacing: 24, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.end, children: [
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Peso', style: VG.cuerpo(size: 12.5, color: VG.gris)),
                    Text(Metrica.peso.valor(medicion['pesoKg']), style: VG.cifra(size: 28)),
                  ]),
                  if (medicion['imc'] != null)
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('IMC', style: VG.cuerpo(size: 12.5, color: VG.gris)),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(numero(aDouble(medicion['imc'])), style: VG.cifra(size: 28)),
                        const SizedBox(width: 8),
                        Etiqueta(medicion['categoriaImc']?.toString() ?? '', color: colorImc(medicion['categoriaImc']?.toString())),
                      ]),
                    ]),
                  Text('Medido el ${fecha(medicion['fecha'])}', style: VG.cuerpo(size: 12.5, color: VG.gris)),
                ]),
        ),
        separador,
        _TarjetaOpinion(completo: completo, respuestasNuevas: aInt(d['respuestasNuevas']), alVolver: () => ref.read(inicioSocioProvider.notifier).refrescar()),
      ],
    );
  }
}

/// Estado del plan con la cuenta regresiva.
class _TarjetaPlan extends StatelessWidget {
  const _TarjetaPlan({required this.acceso, required this.alTocar});

  final Map<String, dynamic> acceso;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    final estado = acceso['estado']?.toString();
    final dias = acceso['diasParaVencer'] == null ? null : aInt(acceso['diasParaVencer']);
    final color = colorAcceso(estado);
    final grande = switch (estado) {
      'sin_plan' => '—',
      _ when dias == null => '—',
      _ when dias >= 0 => '$dias',
      'gracia' => '${acceso['diasGraciaRestantes']}',
      _ => '0',
    };
    final pie = switch (estado) {
      'al_dia' || 'por_vencer' => dias == 1 ? 'día para que venza' : 'días para que venza',
      'gracia' => aInt(acceso['diasGraciaRestantes']) == 1 ? 'día de gracia' : 'días de gracia',
      'sin_plan' => 'sin plan activo',
      _ => 'app restringida',
    };
    return Card(
      color: VG.indigo,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: alTocar,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Etiqueta(textoAcceso(estado), color: estado == 'al_dia' ? VG.aqua : color),
                const SizedBox(height: 10),
                Text(acceso['vence'] == null ? 'Sin plan activo' : 'Vence el ${fecha(acceso['vence'])}', style: VG.titulo(size: 20, color: Colors.white)),
                const SizedBox(height: 4),
                Text(acceso['mensaje']?.toString() ?? '', style: VG.cuerpo(color: Colors.white70, size: 13)),
              ]),
            ),
            const SizedBox(width: 12),
            Column(children: [
              Text(grande, style: VG.cifra(size: 46, color: estado == 'al_dia' ? VG.amarillo : Colors.white)),
              SizedBox(width: 90, child: Text(pie, textAlign: TextAlign.center, style: VG.cuerpo(color: Colors.white70, size: 12))),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Acceso a calificar coaches y al buzón; avisa si el administrador respondió.
class _TarjetaOpinion extends StatelessWidget {
  const _TarjetaOpinion({required this.completo, required this.respuestasNuevas, required this.alVolver});

  final bool completo;
  final int respuestasNuevas;
  final VoidCallback alVolver;

  @override
  Widget build(BuildContext context) {
    Future<void> ir(String ver) async {
      await context.push('/socio/opinion?ver=$ver');
      alVolver();
    }

    return Tarjeta(
      titulo: 'Tu opinión cuenta',
      icono: Icons.forum_outlined,
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (respuestasNuevas > 0) ...[
          InkWell(
            onTap: () => ir('buzon'),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                const Icon(Icons.mark_email_unread, color: VG.fucsia),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    respuestasNuevas == 1 ? 'El gimnasio respondió tu sugerencia.' : 'El gimnasio respondió $respuestasNuevas sugerencias.',
                    style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo),
                  ),
                ),
                const Icon(Icons.chevron_right, color: VG.fucsia),
              ]),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          completo
              ? 'Califica a tus coaches o envía una sugerencia al administrador.'
              : 'Envía una sugerencia al administrador; calificar coaches vuelve al renovar.',
          style: VG.cuerpo(color: VG.gris),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (completo) OutlinedButton.icon(onPressed: () => ir('coaches'), icon: const Icon(Icons.star_outline), label: const Text('Calificar coaches')),
          OutlinedButton.icon(onPressed: () => ir('buzon'), icon: const Icon(Icons.mark_email_unread_outlined), label: const Text('Buzón de sugerencias')),
        ]),
      ]),
    );
  }
}
