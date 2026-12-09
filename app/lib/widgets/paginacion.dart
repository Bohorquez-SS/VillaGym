import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/tema.dart';
import 'comunes.dart';

typedef CargarPagina = Future<Paginado<Map<String, dynamic>>> Function(int pagina, int tamano);

/// Estado de una lista paginada en el servidor (?pagina=&tamano=).
///  * Web: barra de páginas («1–20 de 57») y selector de filas por página.
///  * Celular: scroll infinito (va sumando páginas).
/// Al volver de una acción se llama a [recargar], que conserva la página y los filtros.
class Paginador extends ChangeNotifier {
  Paginador(this._cargar, {this.tamano = 20}) : acumular = !kIsWeb;

  final CargarPagina _cargar;
  final bool acumular;
  static const tamanos = [10, 20, 50, 100];

  List<Map<String, dynamic>> items = [];
  Map<String, dynamic>? resumen;
  int pagina = 1, total = 0, paginas = 0, tamano;
  bool cargando = false, cargandoMas = false, cargado = false;
  Object? error;
  int _turno = 0;

  bool get hayMas => pagina < paginas;

  /// Carga una página (reemplaza la lista).
  Future<void> ir(int p) async {
    final turno = ++_turno;
    cargando = true;
    error = null;
    notifyListeners();
    try {
      final r = await _cargar(math.max(1, p), tamano);
      if (turno != _turno) return;
      // Si la página quedó fuera de rango (se borraron filas), vuelve a la última.
      if (r.items.isEmpty && r.pagina > 1 && r.paginas > 0) {
        cargando = false;
        return await ir(r.paginas);
      }
      _aplicar(r, reemplazar: true);
    } catch (e) {
      if (turno != _turno) return;
      error = e;
    }
    cargando = false;
    cargado = true;
    notifyListeners();
  }

  /// Vuelve a la página 1 (cuando cambian los filtros).
  Future<void> reiniciar() => ir(1);

  /// Recarga sin perder la posición.
  Future<void> recargar() async {
    if (!acumular || pagina <= 1) return ir(pagina);
    final hasta = pagina;
    final turno = ++_turno;
    try {
      final todos = <Map<String, dynamic>>[];
      Paginado<Map<String, dynamic>>? ultima;
      for (var p = 1; p <= hasta; p++) {
        ultima = await _cargar(p, tamano);
        todos.addAll(ultima.items);
        if (p >= ultima.paginas) break;
      }
      if (turno != _turno || ultima == null) return;
      _aplicar(ultima, reemplazar: true);
      items = todos;
      error = null;
    } catch (e) {
      if (turno != _turno) return;
      error = e;
    }
    notifyListeners();
  }

  /// Scroll infinito: agrega la página siguiente.
  Future<void> mas() async {
    if (cargando || cargandoMas || !hayMas) return;
    cargandoMas = true;
    notifyListeners();
    final turno = _turno;
    try {
      final r = await _cargar(pagina + 1, tamano);
      if (turno != _turno) return;
      _aplicar(r, reemplazar: false);
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
    }
    cargandoMas = false;
    notifyListeners();
  }

  void cambiarTamano(int t) {
    tamano = t;
    ir(1);
  }

  void _aplicar(Paginado<Map<String, dynamic>> r, {required bool reemplazar}) {
    items = reemplazar ? r.items : [...items, ...r.items];
    pagina = r.pagina;
    total = r.total;
    paginas = r.paginas;
    resumen = r.resumen;
  }
}

/// Ejecuta una búsqueda cuando la persona deja de escribir.
class Demora {
  Demora([this.ms = 350]);

  final int ms;
  Timer? _t;

  void call(VoidCallback f) {
    _t?.cancel();
    _t = Timer(Duration(milliseconds: ms), f);
  }

  void cancelar() => _t?.cancel();
}

/// Pantalla con encabezado (título, KPIs, filtros) y una lista paginada en una tarjeta.
class ListaPaginada extends StatefulWidget {
  const ListaPaginada({
    super.key,
    required this.paginador,
    required this.fila,
    this.encabezado = const [],
    this.titulo,
    this.accionTitulo,
    this.vacio = 'No hay registros.',
    this.maxAncho = 1500,
    this.cabeceraTabla,
  });

  final Paginador paginador;
  final Widget Function(BuildContext, Map<String, dynamic>) fila;
  final List<Widget> encabezado;
  final String? titulo;
  final Widget? accionTitulo;
  final String vacio;
  final double maxAncho;

  /// Fila de títulos de columna (solo en pantallas anchas).
  final Widget? cabeceraTabla;

  @override
  State<ListaPaginada> createState() => _ListaPaginadaState();
}

class _ListaPaginadaState extends State<ListaPaginada> {
  @override
  Widget build(BuildContext context) {
    final p = widget.paginador;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final relleno = esAngosto(context) ? 14.0 : 24.0;
        Widget vista = LayoutBuilder(builder: (context, c) {
          final lado = math.max(relleno, (c.maxWidth - widget.maxAncho) / 2);
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(lado, relleno, lado, 0),
                sliver: SliverList.list(children: widget.encabezado),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(lado, 0, lado, relleno + 30),
                sliver: DecoratedSliver(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: VG.borde),
                  ),
                  sliver: SliverMainAxisGroup(slivers: [
                    if (widget.titulo != null)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                          child: Row(children: [
                            Expanded(child: Text(widget.titulo!, style: VG.titulo(size: 18, peso: FontWeight.w800))),
                            if (p.cargando && p.cargado) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                            ?widget.accionTitulo,
                          ]),
                        ),
                      ),
                    if (widget.cabeceraTabla != null && esAncho(context) && p.items.isNotEmpty)
                      SliverToBoxAdapter(
                        child: Container(
                          decoration: const BoxDecoration(
                            color: Color(0xFFFAF9FE),
                            border: Border.symmetric(horizontal: BorderSide(color: VG.borde)),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                          child: DefaultTextStyle(style: VG.cuerpo(size: 12.5, color: VG.gris, peso: FontWeight.w700), child: widget.cabeceraTabla!),
                        ),
                      )
                    else if (widget.titulo != null)
                      const SliverToBoxAdapter(child: Divider()),
                    if (!p.cargado || (p.cargando && p.items.isEmpty))
                      const SliverToBoxAdapter(child: Cargando())
                    else if (p.error != null && p.items.isEmpty)
                      SliverToBoxAdapter(child: VistaError(p.error!, reintentar: p.recargar))
                    else if (p.items.isEmpty)
                      SliverToBoxAdapter(child: Vacio(widget.vacio))
                    else
                      SliverList.separated(
                        itemCount: p.items.length,
                        itemBuilder: (c, i) => widget.fila(c, p.items[i]),
                        separatorBuilder: (_, _) => const Divider(),
                      ),
                    if (p.items.isNotEmpty) SliverToBoxAdapter(child: _Pie(p)),
                  ]),
                ),
              ),
            ],
          );
        });
        if (p.acumular) {
          vista = NotificationListener<ScrollNotification>(
            onNotification: (n) {
              if (n.metrics.extentAfter < 500) p.mas();
              return false;
            },
            child: RefreshIndicator(onRefresh: p.recargar, child: vista),
          );
        }
        return vista;
      },
    );
  }
}

class _Pie extends StatelessWidget {
  const _Pie(this.p);

  final Paginador p;

  @override
  Widget build(BuildContext context) {
    final estilo = VG.cuerpo(size: 13, color: VG.gris);
    if (p.acumular) {
      return Container(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: VG.borde))),
        padding: const EdgeInsets.all(14),
        alignment: Alignment.center,
        child: p.cargandoMas
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
            : Text(p.hayMas ? 'Mostrando ${p.items.length} de ${p.total}' : 'Son todos: ${p.total}', style: estilo),
      );
    }
    final desde = (p.pagina - 1) * p.tamano + 1;
    final hasta = math.min(p.total, desde + p.items.length - 1);
    final varias = p.paginas > 1;
    return Container(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: VG.borde))),
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 16,
        runSpacing: 4,
        children: [
          Text('${numero(desde)}–${numero(hasta)} de ${numero(p.total)}', style: estilo),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text('Filas', style: estilo),
            const SizedBox(width: 6),
            DropdownButton<int>(
              value: p.tamano,
              isDense: true,
              underline: const SizedBox.shrink(),
              borderRadius: BorderRadius.circular(12),
              style: VG.cuerpo(size: 13, color: VG.indigo, peso: FontWeight.w600),
              iconSize: 18,
              items: [for (final t in Paginador.tamanos) DropdownMenuItem(value: t, child: Text('$t'))],
              onChanged: (t) => t == null ? null : p.cambiarTamano(t),
            ),
            // Con una sola página no hace falta navegar
            if (varias) ...[
              const SizedBox(width: 12),
              _Flecha(
                tooltip: 'Página anterior',
                icono: Icons.chevron_left,
                alTocar: p.pagina > 1 && !p.cargando ? () => p.ir(p.pagina - 1) : null,
              ),
              for (final n in _numeros(p.pagina, p.paginas))
                n == 0
                    ? Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text('…', style: estilo))
                    : _BotonPagina(n: n, actual: n == p.pagina, alTocar: () => p.ir(n)),
              _Flecha(
                tooltip: 'Página siguiente',
                icono: Icons.chevron_right,
                alTocar: p.hayMas && !p.cargando ? () => p.ir(p.pagina + 1) : null,
              ),
            ],
          ]),
        ],
      ),
    );
  }

  /// 1 … 4 5 [6] 7 8 … 20  (0 = puntos suspensivos)
  static List<int> _numeros(int actual, int total) {
    if (total <= 7) return [for (var i = 1; i <= total; i++) i];
    final r = <int>[1];
    final ini = math.max(2, actual - 1), fin = math.min(total - 1, actual + 1);
    if (ini > 2) r.add(0);
    for (var i = ini; i <= fin; i++) {
      r.add(i);
    }
    if (fin < total - 1) r.add(0);
    r.add(total);
    return r;
  }
}

class _Flecha extends StatelessWidget {
  const _Flecha({required this.tooltip, required this.icono, required this.alTocar});

  final String tooltip;
  final IconData icono;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: alTocar,
      icon: Icon(icono, size: 20),
      color: VG.indigo,
      disabledColor: VG.borde,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      padding: EdgeInsets.zero,
    );
  }
}

/// Número de página: la actual con un fondo suave, las demás solo texto.
class _BotonPagina extends StatelessWidget {
  const _BotonPagina({required this.n, required this.actual, required this.alTocar});

  final int n;
  final bool actual;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: Material(
        color: actual ? VG.fucsia.withValues(alpha: .12) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: actual ? null : alTocar,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text('$n',
                    semanticsLabel: actual ? 'Página $n, actual' : 'Ir a la página $n',
                    style: VG.cuerpo(size: 13, peso: actual ? FontWeight.w700 : FontWeight.w500, color: actual ? VG.fucsia : VG.gris)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fila de tabla adaptable: en pantallas anchas muestra columnas;
/// en el celular, un bloque con título, subtítulo y detalles.
class FilaLista extends StatelessWidget {
  const FilaLista({super.key, this.inicio, required this.titulo, this.subtitulo, this.columnas = const [], this.fin, this.alTocar, this.tachada = false, this.fondo});

  final Widget? inicio;
  final Widget titulo;
  final Widget? subtitulo;

  /// (flex, widget) de las columnas extra en pantallas anchas.
  final List<(int, Widget)> columnas;
  final Widget? fin;
  final VoidCallback? alTocar;
  final bool tachada;
  final Color? fondo;

  @override
  Widget build(BuildContext context) {
    final ancho = esAncho(context);
    Widget cuerpo;
    if (ancho) {
      cuerpo = Row(children: [
        if (inicio != null) ...[inicio!, const SizedBox(width: 12)],
        Expanded(
            flex: 4,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              titulo,
              if (subtitulo != null) DefaultTextStyle(style: VG.cuerpo(size: 12.5, color: VG.gris), child: subtitulo!),
            ])),
        for (final (flex, w) in columnas) Expanded(flex: flex, child: Padding(padding: const EdgeInsets.only(left: 10), child: w)),
        if (fin != null) Padding(padding: const EdgeInsets.only(left: 10), child: fin!),
      ]);
    } else {
      cuerpo = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (inicio != null) ...[inicio!, const SizedBox(width: 12)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            titulo,
            if (subtitulo != null) DefaultTextStyle(style: VG.cuerpo(size: 12.5, color: VG.gris), child: subtitulo!),
            if (columnas.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [for (final (_, w) in columnas) w]),
            ],
            if (fin != null) ...[const SizedBox(height: 8), fin!],
          ]),
        ),
      ]);
    }
    return Material(
      color: fondo ?? (tachada ? const Color(0xFFFBF9FD) : Colors.white),
      child: InkWell(
        onTap: alTocar,
        hoverColor: const Color(0xFFFFF6FA),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: ancho ? 10 : 12),
          child: DefaultTextStyle.merge(
            style: tachada ? const TextStyle(color: Color(0xFF9A93B3)) : null,
            child: cuerpo,
          ),
        ),
      ),
    );
  }
}

/// Cabecera de columnas que acompaña a [FilaLista] en pantallas anchas.
class CabeceraColumnas extends StatelessWidget {
  const CabeceraColumnas({super.key, required this.principal, this.columnas = const [], this.inicio = 0, this.fin = 0});

  final String principal;
  final List<(int, String)> columnas;

  /// Ancho reservado para la foto/ícono inicial y para las acciones finales.
  final double inicio, fin;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      if (inicio > 0) SizedBox(width: inicio + 12),
      Expanded(flex: 4, child: Text(principal)),
      for (final (flex, t) in columnas) Expanded(flex: flex, child: Padding(padding: const EdgeInsets.only(left: 10), child: Text(t))),
      if (fin > 0) SizedBox(width: fin + 10),
    ]);
  }
}
