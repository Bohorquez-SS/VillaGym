import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';
import 'paginacion.dart';

class ItemMenu {
  const ItemMenu(this.ruta, this.texto, this.icono, {this.soloAdmin = false, this.grupo});

  final String ruta, texto;
  final IconData icono;
  final bool soloAdmin;
  final String? grupo;
}

/// Menú completo. Lo que el rol no puede usar no se muestra.
const menu = [
  ItemMenu('/panel', 'Panel', Icons.speed),
  ItemMenu('/usuarios', 'Socios', Icons.groups),
  ItemMenu('/mensualidades', 'Mensualidades', Icons.event_repeat),
  ItemMenu('/entradas', 'Entradas', Icons.login),
  ItemMenu('/personal', 'Personal', Icons.badge_outlined, grupo: 'Equipo'),
  ItemMenu('/jornadas', 'Jornadas', Icons.schedule),
  ItemMenu('/evaluaciones', 'Evaluaciones', Icons.star_outline, soloAdmin: true),
  ItemMenu('/opinion', 'Opinión de socios', Icons.forum_outlined, soloAdmin: true),
  ItemMenu('/mantenimiento', 'Mantenimiento', Icons.build_outlined, grupo: 'Operación'),
  ItemMenu('/avisos', 'Avisos', Icons.notifications_none),
  ItemMenu('/finanzas', 'Finanzas', Icons.account_balance_wallet_outlined, soloAdmin: true, grupo: 'Administración'),
  ItemMenu('/planes', 'Planes', Icons.sell_outlined, soloAdmin: true),
  ItemMenu('/reporte', 'Reporte mensual', Icons.summarize_outlined, soloAdmin: true),
  ItemMenu('/cuentas', 'Cuentas', Icons.manage_accounts_outlined, soloAdmin: true),
  ItemMenu('/app-movil', 'App móvil', Icons.phone_iphone, soloAdmin: true),
];

/// Accesos de la barra inferior en el celular (el resto va en el menú lateral).
const _principales = ['/panel', '/usuarios', '/mensualidades', '/entradas'];

/// Marco de la app: menú lateral fijo en pantallas anchas;
/// en el celular, barra inferior con lo principal y menú desplegable con el resto.
class Marco extends ConsumerStatefulWidget {
  const Marco({super.key, required this.ruta, required this.child});

  final String ruta;
  final Widget child;

  @override
  ConsumerState<Marco> createState() => _MarcoState();
}

class _MarcoState extends ConsumerState<Marco> {
  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_teclas);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_teclas);
    super.dispose();
  }

  /// Atajo «/» para abrir el buscador global (si no se está escribiendo en un campo).
  bool _teclas(KeyEvent e) {
    if (e is! KeyDownEvent || e.character != '/') return false;
    final foco = FocusManager.instance.primaryFocus;
    if (foco?.context?.widget is EditableText || foco?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return false;
    if (ModalRoute.of(context)?.isCurrent == false) return false;
    abrirBuscador(context);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sesionProvider);
    final avisos = ref.watch(avisosProvider);
    final admin = sesion.esAdmin;
    final items = menu.where((m) => admin || !m.soloAdmin).toList();
    final noLeidas = aInt(avisos['noLeidas']);
    final ruta = widget.ruta;

    if (esAncho(context)) {
      return Scaffold(
        body: Row(children: [
          SizedBox(width: 248, child: _MenuLateral(items: items, ruta: ruta, noLeidas: noLeidas)),
          Expanded(
            child: Column(children: [
              _BarraSuperior(noLeidas: noLeidas),
              Expanded(child: widget.child),
            ]),
          ),
        ]),
      );
    }

    final principales = _principales.map((r) => menu.firstWhere((m) => m.ruta == r)).toList();
    var indice = principales.indexWhere((m) => ruta == m.ruta || ruta.startsWith('${m.ruta}/'));
    if (indice < 0) indice = principales.length;

    return Scaffold(
      key: _scaffold,
      appBar: AppBar(
        titleSpacing: 12,
        title: const Marca(oscura: false),
        actions: [
          IconButton(tooltip: 'Buscar socio o personal', onPressed: () => abrirBuscador(context), icon: const Icon(Icons.search)),
          _Campana(noLeidas: noLeidas),
          const SizedBox(width: 4),
        ],
      ),
      drawer: Drawer(
        backgroundColor: VG.indigo,
        width: 290,
        child: SafeArea(child: _MenuLateral(items: items, ruta: ruta, noLeidas: noLeidas, enCajon: true)),
      ),
      body: widget.child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: indice,
        height: 68,
        onDestinationSelected: (i) {
          if (i == principales.length) {
            _scaffold.currentState?.openDrawer();
          } else {
            context.go(principales[i].ruta);
          }
        },
        destinations: [
          for (final m in principales) NavigationDestination(icon: Icon(m.icono), label: m.texto),
          NavigationDestination(
            icon: Badge(isLabelVisible: noLeidas > 0, label: Text('$noLeidas'), child: const Icon(Icons.menu)),
            label: 'Más',
          ),
        ],
      ),
    );
  }
}

/// Logo: disco de colores + «VillaGym».
class Marca extends StatelessWidget {
  const Marca({super.key, this.oscura = true, this.tamano = 24});

  final bool oscura;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'VillaGym',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        DiscoMarca(tamano: tamano + 2, fondo: oscura ? VG.indigo : VG.fondo),
        SizedBox(width: tamano * 0.4),
        ExcludeSemantics(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: 'Villa', style: VG.titulo(size: tamano, color: oscura ? Colors.white : VG.indigo, peso: FontWeight.w600)),
            TextSpan(text: 'Gym', style: VG.titulo(size: tamano, color: oscura ? VG.amarillo : VG.fucsia, peso: FontWeight.w900)),
          ])),
        ),
      ]),
    );
  }
}

class DiscoMarca extends StatelessWidget {
  const DiscoMarca({super.key, this.tamano = 26, this.fondo = VG.indigo});

  final double tamano;
  final Color fondo;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: tamano,
      height: tamano,
      child: Stack(alignment: Alignment.center, children: [
        Container(
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [VG.fucsia, VG.fucsia, VG.amarillo, VG.amarillo, VG.aqua, VG.aqua, VG.violeta, VG.violeta],
                stops: [0, .25, .25, .5, .5, .75, .75, 1]),
          ),
        ),
        Container(
          width: tamano * 0.46,
          height: tamano * 0.46,
          decoration: BoxDecoration(shape: BoxShape.circle, color: fondo, border: Border.all(color: Colors.white, width: tamano * 0.07)),
        ),
      ]),
    );
  }
}

class _MenuLateral extends ConsumerWidget {
  const _MenuLateral({required this.items, required this.ruta, required this.noLeidas, this.enCajon = false});

  final List<ItemMenu> items;
  final String ruta;
  final int noLeidas;
  final bool enCajon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cuenta = ref.watch(sesionProvider).cuenta;
    return Container(
      color: VG.indigo,
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
          child: InkWell(
            onTap: () => context.go('/panel'),
            child: const Align(alignment: Alignment.centerLeft, child: Marca()),
          ),
        ),
        Expanded(
          child: ListView(padding: EdgeInsets.zero, children: [
            for (final m in items) ...[
              if (m.grupo != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
                  child: Text(m.grupo!, style: VG.cuerpo(size: 12.5, color: Colors.white.withValues(alpha: .45), peso: FontWeight.w600)),
                ),
              _EnlaceMenu(
                item: m,
                activo: ruta == m.ruta || ruta.startsWith('${m.ruta}/'),
                insignia: m.ruta == '/avisos' && noLeidas > 0 ? '$noLeidas' : null,
                alTocar: () {
                  if (enCajon) Navigator.of(context).pop();
                  context.go(m.ruta);
                },
              ),
            ],
          ]),
        ),
        const Divider(color: Color(0x1AFFFFFF)),
        const SizedBox(height: 8),
        Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: VG.aqua, shape: BoxShape.circle),
            child: Text(iniciales(cuenta?.nombreCompleto), style: VG.cuerpo(size: 13, color: VG.indigo, peso: FontWeight.w800)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(cuenta?.nombreCompleto ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: VG.cuerpo(color: Colors.white, peso: FontWeight.w700, size: 13.5)),
              Text(cuenta?.rolNombre ?? '', style: VG.cuerpo(color: Colors.white.withValues(alpha: .55), size: 12)),
            ]),
          ),
          IconButton(
            tooltip: 'Cambiar mi contraseña',
            color: Colors.white70,
            onPressed: () {
              if (enCajon) Navigator.of(context).pop();
              context.go('/contrasena');
            },
            icon: const Icon(Icons.key, size: 20),
          ),
          IconButton(
            tooltip: 'Cerrar sesión',
            color: Colors.white70,
            onPressed: () async {
              if (await confirmar(context, 'Cerrar sesión', '¿Quieres salir de VillaGym?', si: 'Salir')) {
                await ref.read(sesionProvider.notifier).salir();
              }
            },
            icon: const Icon(Icons.logout, size: 20),
          ),
        ]),
      ]),
    );
  }
}

class _EnlaceMenu extends StatelessWidget {
  const _EnlaceMenu({required this.item, required this.activo, required this.alTocar, this.insignia});

  final ItemMenu item;
  final bool activo;
  final VoidCallback alTocar;
  final String? insignia;

  @override
  Widget build(BuildContext context) {
    final color = activo ? Colors.white : Colors.white.withValues(alpha: .78);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: activo
              ? BoxDecoration(
                  gradient: const LinearGradient(colors: [VG.fucsia, Color(0xFFFF5FA2)]),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [BoxShadow(color: VG.fucsia.withValues(alpha: .35), blurRadius: 18, offset: const Offset(0, 8), spreadRadius: -8)],
                )
              : null,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            hoverColor: VG.indigo2,
            onTap: alTocar,
            child: Semantics(
              selected: activo,
              button: true,
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Icon(item.icono, color: color, size: 21),
                  const SizedBox(width: 12),
                  Expanded(child: Text(item.texto, style: VG.cuerpo(color: color, peso: FontWeight.w600, size: 15))),
                  if (insignia != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(color: VG.amarillo, borderRadius: BorderRadius.circular(999)),
                      child: Text(insignia!, style: VG.cuerpo(size: 12, color: VG.indigo, peso: FontWeight.w800)),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Campana extends StatelessWidget {
  const _Campana({required this.noLeidas});

  final int noLeidas;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: noLeidas > 0 ? 'Avisos: $noLeidas sin leer' : 'Avisos',
      onPressed: () => context.go('/avisos'),
      icon: Badge(
        isLabelVisible: noLeidas > 0,
        backgroundColor: VG.amarillo,
        textColor: VG.indigo,
        label: Text('$noLeidas'),
        child: const Icon(Icons.notifications_none),
      ),
    );
  }
}

class _BarraSuperior extends StatefulWidget {
  const _BarraSuperior({required this.noLeidas});

  final int noLeidas;

  @override
  State<_BarraSuperior> createState() => _BarraSuperiorState();
}

class _BarraSuperiorState extends State<_BarraSuperior> {
  late Timer _t;
  DateTime _ahora = DateTime.now();

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      final n = DateTime.now();
      if (n.minute != _ahora.minute) setState(() => _ahora = n);
    });
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
      decoration: const BoxDecoration(color: VG.fondo, border: Border(bottom: BorderSide(color: VG.borde))),
      child: Row(children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => abrirBuscador(context),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: VG.borde)),
                  child: Row(children: [
                    const Icon(Icons.search, color: VG.gris),
                    const SizedBox(width: 10),
                    Expanded(child: Text('Buscar socio o personal…', style: VG.cuerpo(color: VG.gris))),
                    if (kIsWeb)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: VG.borde)),
                        child: Text('/', style: VG.cuerpo(color: VG.gris, peso: FontWeight.w700)),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Text(hora(_ahora), style: VG.cifra(size: 24)),
        const SizedBox(width: 8),
        _Campana(noLeidas: widget.noLeidas),
      ]),
    );
  }
}

/// Buscador global de socios y personal.
Future<void> abrirBuscador(BuildContext context) async {
  final destino = await showDialog<String>(
    context: context,
    barrierColor: VG.indigo.withValues(alpha: .45),
    builder: (_) => const _DialogoBuscar(),
  );
  if (destino != null && context.mounted) context.push(destino);
}

class _DialogoBuscar extends StatefulWidget {
  const _DialogoBuscar();

  @override
  State<_DialogoBuscar> createState() => _DialogoBuscarState();
}

class _DialogoBuscarState extends State<_DialogoBuscar> {
  final _texto = TextEditingController();
  final _demora = Demora(250);
  List<Map<String, dynamic>> _res = [];
  bool _buscando = false;
  int _foco = 0;
  int _turno = 0;

  void _buscar(String q) {
    _demora(() async {
      final turno = ++_turno;
      if (q.trim().length < 2) {
        setState(() => _res = []);
        return;
      }
      setState(() => _buscando = true);
      try {
        final r = await api.getLista('/api/buscar', {'q': q.trim()});
        if (turno == _turno && mounted) {
          setState(() {
            _res = r;
            _foco = 0;
          });
        }
      } catch (_) {}
      if (turno == _turno && mounted) setState(() => _buscando = false);
    });
  }

  String _ruta(Map r) => r['tipo'] == 'personal' ? '/personal/${r['id']}' : '/usuarios/${r['id']}';

  @override
  Widget build(BuildContext context) {
    final angosto = esAngosto(context);
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: EdgeInsets.fromLTRB(12, angosto ? 12 : 70, 12, 12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 560),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.arrowDown): () => setState(() => _foco = (_foco + 1).clamp(0, _res.isEmpty ? 0 : _res.length - 1)),
                const SingleActivator(LogicalKeyboardKey.arrowUp): () => setState(() => _foco = (_foco - 1).clamp(0, _res.isEmpty ? 0 : _res.length - 1)),
              },
              child: TextField(
                controller: _texto,
                autofocus: true,
                onChanged: _buscar,
                onSubmitted: (_) {
                  if (_res.isNotEmpty) Navigator.pop(context, _ruta(_res[_foco]));
                },
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: 'Nombre, código (U-0001) o teléfono',
                  suffixIcon: _buscando ? const Padding(padding: EdgeInsets.all(14), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))) : null,
                ),
              ),
            ),
          ),
          if (_texto.text.trim().length >= 2 && !_buscando && _res.isEmpty) const Vacio('Sin resultados.', icono: Icons.search_off),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _res.length,
              itemBuilder: (c, i) {
                final r = _res[i];
                final socio = r['tipo'] == 'socio';
                return ListTile(
                  selected: i == _foco,
                  selectedTileColor: const Color(0xFFFFF0F7),
                  leading: Foto(archivoId: r['fotoId'] as int?, nombre: r['nombre'] ?? '', tamano: 40),
                  title: Text(r['nombre'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                  subtitle: Text([r['codigo'], r['detalle']].where((x) => x != null && '$x'.isNotEmpty).join(' · ')),
                  trailing: Etiqueta(socio ? 'Socio' : 'Personal', color: socio ? VG.fucsia : VG.aquaOscuro),
                  onTap: () => Navigator.pop(context, _ruta(r)),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}
