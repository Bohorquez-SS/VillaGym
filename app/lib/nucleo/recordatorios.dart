import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdatos;
import 'package:timezone/timezone.dart' as tz;

import 'formato.dart';

/// Recordatorios locales de la mensualidad del socio (no necesitan servidor):
///  * 3 días antes, 1 día antes y el día que vence;
///  * el día siguiente, avisando de los días de gracia;
///  * el último día de gracia, antes de que la app quede restringida.
/// Se reprograman cada vez que la app lee el estado de acceso (p. ej. tras renovar).
/// En la web no hay recordatorios.
class Recordatorios {
  Recordatorios._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _listo = false;
  static String? _ultimaFirma;

  static const _detalles = NotificationDetails(
    android: AndroidNotificationDetails(
      'mensualidad',
      'Mensualidad',
      channelDescription: 'Avisos de vencimiento de tu plan en VillaGym',
      importance: Importance.high,
      priority: Priority.high,
      color: Color(0xFFE6197D),
    ),
    iOS: DarwinNotificationDetails(),
  );

  static bool get disponibles => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> _iniciar() async {
    if (!disponibles) return false;
    if (_listo) return true;
    try {
      tzdatos.initializeTimeZones();
      // Bolivia: UTC−4 todo el año (sin horario de verano)
      tz.setLocalLocation(tz.getLocation('America/La_Paz'));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
        ),
      );
      _listo = true;
    } catch (e) {
      debugPrint('No se pudieron iniciar los recordatorios: $e');
    }
    return _listo;
  }

  /// Pide permiso para mostrar notificaciones (Android 13+ e iOS).
  static Future<void> pedirPermiso() async {
    if (!await _iniciar()) return;
    try {
      await _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
      await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (_) {}
  }

  /// Programa los avisos según el estado de acceso que devuelve la API.
  static Future<void> programar(Map<String, dynamic> acceso) async {
    final vence = leerFecha(acceso['vence']);
    final gracia = aInt(acceso['diasGracia']);
    final firma = '${acceso['vence']}|$gracia';
    if (firma == _ultimaFirma) return; // nada cambió
    if (!await _iniciar()) return;
    _ultimaFirma = firma;
    try {
      await _plugin.cancelAll();
      if (vence == null) return;
      final dia = DateTime(vence.year, vence.month, vence.day);
      final avisos = <(DateTime, String, String)>[
        (dia.subtract(const Duration(days: 3)), 'Tu plan vence en 3 días', 'Renueva en recepción y los meses nuevos empiezan cuando termine el actual.'),
        (dia.subtract(const Duration(days: 1)), 'Tu plan vence mañana', 'Pásate por recepción o escríbenos por WhatsApp para renovarlo.'),
        (dia, 'Tu plan vence hoy', 'Hoy es el último día de tu plan. ¡Renuévalo para seguir entrenando!'),
        if (gracia > 0)
          (dia.add(const Duration(days: 1)), 'Tu plan venció',
              'Tienes ${plural(gracia, 'día', 'días')} de gracia con la app completa. Renueva para no perder tus rutinas.'),
        if (gracia > 0)
          (dia.add(Duration(days: gracia)), 'Último día con la app completa',
              'Mañana tus rutinas y tu seguimiento quedan ocultos hasta que renueves.'),
      ];
      final ahora = tz.TZDateTime.now(tz.local);
      var id = 1;
      for (final (d, titulo, texto) in avisos) {
        final cuando = tz.TZDateTime(tz.local, d.year, d.month, d.day, 9); // 09:00
        if (cuando.isBefore(ahora)) continue;
        await _plugin.zonedSchedule(
          id: id++,
          scheduledDate: cuando,
          notificationDetails: _detalles,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: titulo,
          body: texto,
        );
      }
    } catch (e) {
      debugPrint('No se pudieron programar los recordatorios: $e');
    }
  }

  /// Al cerrar sesión no quedan avisos de otra persona en el teléfono.
  static Future<void> cancelar() async {
    _ultimaFirma = null;
    if (!await _iniciar()) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {}
  }
}
