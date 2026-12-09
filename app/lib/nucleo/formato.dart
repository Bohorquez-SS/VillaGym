/// Formatos de Bolivia: «Bs 1.575,5» y fechas dd/MM/yyyy.
/// Las fechas llegan de la API con la hora del servidor (Bolivia), sin zona:
/// se muestran tal cual, sin convertir.
library;

String _dos(int n) => n.toString().padLeft(2, '0');

/// 1575.5 → «1.575,5»; 100 → «100»; 12.25 → «12,25».
String numero(num? valor, {int decimales = 2}) {
  if (valor == null) return '—';
  final negativo = valor < 0;
  final fijo = valor.abs().toStringAsFixed(decimales);
  var partes = fijo.split('.');
  var entero = partes[0];
  var dec = partes.length > 1 ? partes[1].replaceFirst(RegExp(r'0+$'), '') : '';
  final b = StringBuffer();
  for (var i = 0; i < entero.length; i++) {
    if (i > 0 && (entero.length - i) % 3 == 0) b.write('.');
    b.write(entero[i]);
  }
  return '${negativo ? '-' : ''}$b${dec.isEmpty ? '' : ',$dec'}';
}

String bs(num? valor) => valor == null ? '—' : 'Bs ${numero(valor)}';

/// Lee una fecha de la API («2026-12-07», «2026-12-07T10:15:00» o con Z).
DateTime? leerFecha(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  final t = v.toString();
  if (t.isEmpty) return null;
  final d = DateTime.tryParse(t);
  if (d == null) return null;
  return d.isUtc ? d.toLocal() : d;
}

String fecha(Object? v) {
  final d = leerFecha(v);
  if (d == null) return '—';
  return '${_dos(d.day)}/${_dos(d.month)}/${d.year}';
}

String hora(Object? v, {bool segundos = false}) {
  final d = leerFecha(v);
  if (d == null) return '—';
  return '${_dos(d.hour)}:${_dos(d.minute)}${segundos ? ':${_dos(d.second)}' : ''}';
}

String fechaHora(Object? v) {
  final d = leerFecha(v);
  if (d == null) return '—';
  return '${fecha(d)} ${hora(d)}';
}

/// Para enviar a la API: «2026-12-07».
String isoFecha(DateTime d) => '${d.year}-${_dos(d.month)}-${_dos(d.day)}';

/// Para enviar a la API: «2026-12».
String isoMes(DateTime d) => '${d.year}-${_dos(d.month)}';

const meses = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'
];
const mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const diasSemana = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

String mayuscula(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

/// «diciembre 2026».
String nombreMes(Object? v) {
  final d = v is String && v.length == 7 ? DateTime.tryParse('$v-01') : leerFecha(v);
  if (d == null) return '—';
  return '${meses[d.month - 1]} ${d.year}';
}

/// «lunes 7 de diciembre».
String fechaLarga(Object? v) {
  final d = leerFecha(v);
  if (d == null) return '—';
  return '${diasSemana[d.weekday - 1]} ${d.day} de ${meses[d.month - 1]}';
}

String plural(int n, String uno, [String? varios]) => '$n ${n == 1 ? uno : (varios ?? '${uno}s')}';

/// «hace 5 min», «hace 2 h», o la fecha.
String haceCuanto(Object? v, {DateTime? ahora}) {
  final d = leerFecha(v);
  if (d == null) return '—';
  final dif = (ahora ?? DateTime.now()).difference(d);
  if (dif.inMinutes < 1) return 'recién';
  if (dif.inMinutes < 60) return 'hace ${dif.inMinutes} min';
  if (dif.inHours < 24) return 'hace ${dif.inHours} h';
  if (dif.inDays < 7) return 'hace ${plural(dif.inDays, 'día')}';
  return fecha(d);
}

String iniciales(String? nombre) {
  final p = (nombre ?? '').trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (p.isEmpty) return '?';
  if (p.length == 1) return p[0].substring(0, 1).toUpperCase();
  return (p[0][0] + p[1][0]).toUpperCase();
}

double? aDouble(Object? v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse(v.toString()));
int aInt(Object? v) => v == null ? 0 : (v is num ? v.toInt() : int.tryParse(v.toString()) ?? 0);
