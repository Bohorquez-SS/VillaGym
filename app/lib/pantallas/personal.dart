import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../nucleo/api.dart';
import '../nucleo/formato.dart';
import '../nucleo/sesion.dart';
import '../nucleo/tema.dart';
import '../widgets/archivos.dart';
import '../widgets/comunes.dart';
import '../widgets/paginacion.dart';

List<Map<String, dynamic>> _lista(Object? v) => ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

// ===================================================================== Lista

class PantallaPersonal extends ConsumerStatefulWidget {
  const PantallaPersonal({super.key});

  @override
  ConsumerState<PantallaPersonal> createState() => _PantallaPersonalState();
}

class _PantallaPersonalState extends ConsumerState<PantallaPersonal> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  int? _categoria;
  String? _estado = 'activo';

  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/personal', {
        'buscar': _buscar.text,
        'categoriaId': _categoria,
        'estado': _estado,
        'pagina': pagina,
        'tamano': tamano,
      }));

  @override
  void initState() {
    super.initState();
    _p.reiniciar();
  }

  @override
  void dispose() {
    _p.dispose();
    _demora.cancelar();
    super.dispose();
  }

  Future<void> _abrir(String ruta) async {
    await context.push(ruta);
    _p.recargar();
  }

  @override
  Widget build(BuildContext context) {
    final admin = ref.watch(sesionProvider).esAdmin;
    final categorias = _lista(ref.watch(catalogosProvider).value?['categoriasPersonal']);
    return ListaPaginada(
      paginador: _p,
      titulo: 'Personal',
      vacio: 'Nadie del personal coincide con los filtros.',
      encabezado: [
        Cabecera('Personal', subtitulo: admin ? 'Equipo del gimnasio' : 'Equipo del gimnasio (solo consulta)', acciones: [
          if (admin) FilledButton.icon(onPressed: () => _abrir('/personal/nuevo'), icon: const Icon(Icons.person_add_alt_1), label: const Text('Nuevo empleado')),
        ]),
        ListenableBuilder(listenable: _p, builder: (_, _) => _kpis()),
        separador,
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          CampoBuscar(controller: _buscar, pista: 'Código o nombre', alCambiar: (_) => _demora(_p.reiniciar)),
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<int?>(
              initialValue: _categoria,
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas')),
                for (final c in categorias) DropdownMenuItem(value: c['id'] as int, child: Text(c['nombre'] ?? '')),
              ],
              onChanged: (v) {
                setState(() => _categoria = v);
                _p.reiniciar();
              },
            ),
          ),
          for (final (valor, texto) in const [('activo', 'Activos'), ('inactivo', 'Inactivos'), (null, 'Todos')])
            ChoiceChip(
              label: Text(texto),
              selected: _estado == valor,
              onSelected: (_) {
                setState(() => _estado = valor);
                _p.reiniciar();
              },
            ),
        ]),
        separador,
      ],
      cabeceraTabla: CabeceraColumnas(inicio: 40, principal: 'Empleado', columnas: [
        (2, 'Categoría'),
        (2, 'Teléfono'),
        if (admin) (1, 'Sueldo'),
        if (admin) (1, 'Nota'),
        (1, 'Estado'),
      ]),
      fila: (context, x) => FilaLista(
        alTocar: () => _abrir('/personal/${x['id']}'),
        inicio: Foto(archivoId: x['fotoId'] as int?, nombre: x['nombreCompleto'] ?? '', tamano: 40),
        titulo: Row(children: [
          Flexible(child: Text(x['nombreCompleto'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15))),
          if (x['enTurno'] == true) ...[const SizedBox(width: 6), const Icon(Icons.circle, size: 10, color: VG.aqua, semanticLabel: 'En turno')],
        ]),
        subtitulo: Text(x['codigo'] ?? ''),
        columnas: [
          (2, Text(x['categoria'] ?? '—', style: VG.cuerpo(size: 13.5, peso: FontWeight.w600))),
          (2, Text(x['telefono'] ?? '—', style: VG.cuerpo(size: 13.5))),
          if (admin) (1, Text(bs(x['sueldoMensual']), style: VG.cuerpo(size: 13.5))),
          if (admin) (1, x['promedio'] == null ? const Text('—') : Estrellas(aDouble(x['promedio']), tamano: 14)),
          (1, Align(alignment: Alignment.centerLeft, child: Etiqueta(textoEstado(x['estado']), color: colorEstado(x['estado'])))),
        ],
      ),
    );
  }

  Widget _kpis() {
    final r = _p.resumen ?? const {};
    final cats = _lista(r['porCategoria']);
    const colores = [VG.fucsia, VG.aquaOscuro, VG.violeta, VG.amarilloTexto, VG.indigo3, VG.rojo];
    return RejillaKpis(hijos: [
      Kpi(titulo: 'Personal', valor: numero(r['total'] ?? 0), icono: Icons.badge_outlined, color: VG.indigo3, sub: Text('${aInt(r['activos'])} activos')),
      Kpi(titulo: 'En turno', valor: numero(r['enTurno'] ?? 0), icono: Icons.work_history_outlined, color: VG.aquaOscuro, alTocar: () => context.go('/jornadas')),
      for (var i = 0; i < cats.length; i++)
        Kpi(
          titulo: cats[i]['categoria'] ?? '',
          valor: numero(cats[i]['total']),
          color: colores[i % colores.length],
          sub: Text('${aInt(cats[i]['enTurno'])} en turno'),
        ),
    ]);
  }
}

// ===================================================================== Ficha

class PantallaFichaPersonal extends ConsumerStatefulWidget {
  const PantallaFichaPersonal({super.key, required this.id});

  final int id;

  @override
  ConsumerState<PantallaFichaPersonal> createState() => _PantallaFichaPersonalState();
}

class _PantallaFichaPersonalState extends ConsumerState<PantallaFichaPersonal> {
  Map<String, dynamic>? _x;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final x = await api.getMapa('/api/personal/${widget.id}');
      if (mounted) {
        setState(() {
          _x = x;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _foto() async {
    final a = await elegirFoto(context);
    if (a == null) return;
    final r = await intentar(() => api.put('/api/personal/${widget.id}/foto', FormData.fromMap({'foto': a.parte()})));
    if (r != null) {
      avisar(mensajeDe(r, 'Foto actualizada.'));
      _cargar();
    }
  }

  Future<void> _estado() async {
    final activo = _x!['estado'] == 'activo';
    if (activo && !await confirmar(context, 'Desactivar empleado', '${_x!['nombreCompleto']} ya no aparecerá para marcar jornadas.', si: 'Desactivar', peligro: true)) return;
    final r = await intentar(() => api.post('/api/personal/${widget.id}/estado'));
    if (r != null) {
      avisar(mensajeDe(r));
      _cargar();
    }
  }

  Future<void> _certificado() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => _DialogoCertificado(personalId: widget.id));
    if (ok == true) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final x = _x;
    if (x == null) return _error != null ? VistaError(_error!, reintentar: _cargar) : const Cargando();
    final admin = ref.watch(sesionProvider).esAdmin;
    final activo = x['estado'] == 'activo';
    final certificados = _lista(x['certificados']);
    final jornadas = _lista(x['jornadas']);
    final ev = x['evaluaciones'] == null ? null : Map<String, dynamic>.from(x['evaluaciones'] as Map);
    final cs = x['calificacionSocios'] == null ? null : Map<String, dynamic>.from(x['calificacionSocios'] as Map);

    return Contenido(alRefrescar: _cargar, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => context.canPop() ? context.pop() : context.go('/personal'), icon: const Icon(Icons.arrow_back), label: const Text('Personal')),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Wrap(spacing: 20, runSpacing: 14, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Stack(children: [
              Foto(archivoId: x['fotoId'] as int?, nombre: x['nombreCompleto'] ?? '', tamano: 96),
              if (admin)
                Positioned(
                  right: -4,
                  bottom: -4,
                  child: IconButton.filled(
                    tooltip: 'Cambiar foto',
                    style: IconButton.styleFrom(backgroundColor: VG.fucsia, minimumSize: const Size(40, 40)),
                    onPressed: _foto,
                    icon: const Icon(Icons.photo_camera, size: 18),
                  ),
                ),
            ]),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(x['nombreCompleto'] ?? '', style: VG.titulo(size: 28)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 6, children: [
                Etiqueta(x['codigo'] ?? '', color: VG.indigo3),
                Etiqueta(x['categoria'] ?? '', color: VG.aquaOscuro),
                Etiqueta(textoEstado(x['estado']), color: colorEstado(x['estado'])),
                if (x['enTurno'] == true) const Etiqueta('En turno', color: VG.aquaOscuro, icono: Icons.circle),
              ]),
            ]),
          ]),
        ),
      ),
      separador,
      if (admin)
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: () async {
              await context.push('/personal/${widget.id}/editar');
              _cargar();
            },
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Editar'),
          ),
          OutlinedButton.icon(onPressed: _certificado, icon: const Icon(Icons.workspace_premium_outlined), label: const Text('Agregar certificado')),
          OutlinedButton.icon(
            onPressed: () => context.push('/evaluaciones/nueva?personal=${widget.id}').then((_) => _cargar()),
            icon: const Icon(Icons.star_outline),
            label: const Text('Evaluar'),
          ),
          OutlinedButton.icon(
            onPressed: _estado,
            style: OutlinedButton.styleFrom(foregroundColor: activo ? VG.rojo : VG.aquaOscuro),
            icon: Icon(activo ? Icons.person_off_outlined : Icons.person_outline),
            label: Text(activo ? 'Desactivar' : 'Activar'),
          ),
        ]),
      if (admin) separador,
      DosColumnas(
        flexIzq: 1,
        flexDer: 1,
        izquierda: Tarjeta(
          titulo: 'Datos',
          icono: Icons.person_outline,
          relleno: const EdgeInsets.all(16),
          child: Column(children: [
            Dato('Código', x['codigo']),
            Dato('Categoría', x['categoria']),
            Dato('Teléfono', x['telefono']),
            Dato('Correo', x['email']),
            Dato('Ingreso', fecha(x['fechaIngreso'])),
            if (admin) Dato('Sueldo mensual', bs(x['sueldoMensual'])),
          ]),
        ),
        derecha: Tarjeta(
          titulo: 'Certificados',
          icono: Icons.workspace_premium_outlined,
          child: certificados.isEmpty
              ? const Vacio('Sin certificados.')
              : Column(children: [
                  for (final c in certificados)
                    ListTile(
                      leading: Icon((c['tipoMime'] ?? '').toString().contains('pdf') ? Icons.picture_as_pdf : Icons.image_outlined, color: VG.fucsia),
                      title: Text(c['titulo'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo)),
                      subtitle: Text('${c['institucion']} · ${fecha(c['fechaEmision'])}'),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () => abrirArchivo(context, c['archivoId'] as int, nombre: c['nombreOriginal'], tipo: c['tipoMime']),
                    ),
                ]),
        ),
      ),
      separador,
      DosColumnas(
        flexIzq: 1,
        flexDer: 1,
        izquierda: Tarjeta(
          titulo: 'Últimas jornadas',
          icono: Icons.schedule,
          child: jornadas.isEmpty
              ? const Vacio('Sin jornadas registradas.')
              : Column(children: [
                  for (final j in jornadas)
                    ListTile(
                      dense: true,
                      title: Text(mayuscula(fechaLarga(j['entrada'])), style: VG.cuerpo(peso: FontWeight.w600)),
                      subtitle: Text('${hora(j['entrada'])} – ${j['salida'] == null ? 'en turno' : hora(j['salida'])}'),
                      trailing: Text(j['minutos'] == null ? '—' : '${aInt(j['minutos']) ~/ 60} h ${aInt(j['minutos']) % 60} min',
                          style: VG.cuerpo(peso: FontWeight.w700)),
                    ),
                ]),
        ),
        derecha: admin && ev != null ? _evaluaciones(ev) : const SizedBox.shrink(),
      ),
      // Solo aparece para quien tiene calificaciones de socios (los coaches)
      if (admin && cs != null && aInt(cs['cantidad']) > 0) ...[separador, _calificacionSocios(cs, ev)],
    ]);
  }

  /// Lo que opinan los socios, junto a la evaluación interna para compararlas.
  Widget _calificacionSocios(Map<String, dynamic> cs, Map<String, dynamic>? ev) {
    final ultimas = _lista(cs['ultimas']);
    Widget cifra(String titulo, Object? valor, String pie) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: VG.cuerpo(size: 12.5, color: VG.gris)),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(valor == null ? '—' : numero(aDouble(valor), decimales: 1), style: VG.cifra(size: 30)),
            const SizedBox(width: 8),
            Estrellas(valor == null ? null : aDouble(valor), tamano: 15),
          ]),
          Text(pie, style: VG.cuerpo(size: 12, color: VG.gris)),
        ]);
    return Tarjeta(
      titulo: 'Calificación de los socios',
      icono: Icons.reviews_outlined,
      accion: TextButton(onPressed: () => context.push('/opinion/coaches'), child: const Text('Ver ranking')),
      relleno: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 32, runSpacing: 12, children: [
          cifra('Socios (histórico)', cs['promedio'], plural(aInt(cs['cantidad']), 'calificación', 'calificaciones')),
          cifra('Socios este mes', cs['promedioMes'], plural(aInt(cs['cantidadMes']), 'calificación', 'calificaciones')),
          cifra('Evaluación interna', ev?['promedio'], plural(aInt(ev?['cantidad']), 'evaluación', 'evaluaciones')),
        ]),
        const Divider(height: 24),
        Text('El coach ve su promedio y los comentarios sin nombres; aquí se ve quién calificó.', style: VG.cuerpo(size: 12, color: VG.gris)),
        const SizedBox(height: 8),
        for (final c in ultimas)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Estrellas(aDouble(c['puntuacion']), tamano: 14),
                const SizedBox(width: 6),
                Expanded(child: Text('${c['socio']} (${c['codigo']}) · ${mayuscula(nombreMes(c['periodo']))}', style: VG.cuerpo(size: 12.5, color: VG.gris))),
              ]),
              if ((c['comentario'] ?? '').toString().isNotEmpty) Text('«${c['comentario']}»', style: VG.cuerpo(size: 13.5)),
            ]),
          ),
      ]),
    );
  }

  Widget _evaluaciones(Map<String, dynamic> ev) {
    final aspectos = _lista(ev['porAspecto']);
    final ultimas = _lista(ev['ultimas']);
    return Tarjeta(
      titulo: 'Evaluaciones',
      icono: Icons.star_outline,
      relleno: const EdgeInsets.all(16),
      child: aInt(ev['cantidad']) == 0
          ? const Vacio('Todavía no tiene evaluaciones.')
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(numero(aDouble(ev['promedio']), decimales: 1), style: VG.cifra(size: 38)),
                const SizedBox(width: 10),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Estrellas(aDouble(ev['promedio']), tamano: 18),
                  Text(plural(aInt(ev['cantidad']), 'evaluación', 'evaluaciones'), style: VG.cuerpo(color: VG.gris, size: 12.5)),
                ]),
              ]),
              const SizedBox(height: 10),
              for (final a in aspectos)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Expanded(child: Text('${a['aspecto']} (${a['cantidad']})', style: VG.cuerpo(size: 13.5))),
                    Estrellas(aDouble(a['promedio']), tamano: 14),
                    const SizedBox(width: 6),
                    Text(numero(aDouble(a['promedio']), decimales: 1), style: VG.cuerpo(peso: FontWeight.w700)),
                  ]),
                ),
              const Divider(height: 22),
              for (final e in ultimas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Estrellas(aDouble(e['puntuacion']), tamano: 14),
                      const SizedBox(width: 6),
                      Expanded(child: Text('${e['aspecto']} · ${fecha(e['fecha'])}', style: VG.cuerpo(size: 12.5, color: VG.gris))),
                    ]),
                    Text(e['comentario'] ?? '', style: VG.cuerpo(size: 13.5)),
                    Text('Evaluó ${e['evaluador'] ?? '—'}', style: VG.cuerpo(size: 12, color: VG.gris)),
                  ]),
                ),
            ]),
    );
  }
}

class _DialogoCertificado extends StatefulWidget {
  const _DialogoCertificado({required this.personalId});

  final int personalId;

  @override
  State<_DialogoCertificado> createState() => _DialogoCertificadoState();
}

class _DialogoCertificadoState extends State<_DialogoCertificado> {
  final _form = GlobalKey<FormState>();
  final _titulo = TextEditingController();
  final _institucion = TextEditingController();
  DateTime? _fecha;
  ArchivoLocal? _archivo;
  bool _guardando = false;

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    if (_fecha == null || _archivo == null) {
      avisar(_fecha == null ? 'Indica la fecha de emisión.' : 'Adjunta el certificado (PDF o imagen).', error: true);
      return;
    }
    setState(() => _guardando = true);
    final r = await intentar(() => api.post(
        '/api/personal/${widget.personalId}/certificados',
        FormData.fromMap({
          'titulo': _titulo.text.trim(),
          'institucion': _institucion.text.trim(),
          'fechaEmision': isoFecha(_fecha!),
          'archivo': _archivo!.parte(),
        })));
    if (!mounted) return;
    if (r != null) {
      avisar(mensajeDe(r, 'Certificado agregado.'));
      Navigator.pop(context, true);
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar certificado'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _titulo,
              decoration: const InputDecoration(labelText: 'Título *'),
              maxLength: 150,
              validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el título del certificado.' : null,
            ),
            TextFormField(
              controller: _institucion,
              decoration: const InputDecoration(labelText: 'Institución *'),
              maxLength: 150,
              validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe la institución.' : null,
            ),
            CampoFecha(etiqueta: 'Fecha de emisión *', valor: _fecha, hasta: DateTime.now(), alCambiar: (d) => setState(() => _fecha = d)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                final a = await elegirArchivos(conCamara: true, context: context);
                if (a.isNotEmpty) setState(() => _archivo = a.first);
              },
              icon: Icon(_archivo == null ? Icons.attach_file : (_archivo!.esPdf ? Icons.picture_as_pdf : Icons.image_outlined)),
              label: Text(_archivo?.nombre ?? 'Elegir archivo (PDF, JPG o PNG, hasta 5 MB)', overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        FilledButton(onPressed: _guardando ? null : _guardar, child: const Text('Guardar')),
      ],
    );
  }
}

// ===================================================================== Formulario (solo admin)

class PantallaFormPersonal extends ConsumerStatefulWidget {
  const PantallaFormPersonal({super.key, this.id});

  final int? id;

  @override
  ConsumerState<PantallaFormPersonal> createState() => _PantallaFormPersonalState();
}

class _PantallaFormPersonalState extends ConsumerState<PantallaFormPersonal> {
  final _form = GlobalKey<FormState>();
  final _codigo = TextEditingController();
  final _nombres = TextEditingController();
  final _apellidos = TextEditingController();
  final _telefono = TextEditingController();
  final _email = TextEditingController();
  final _sueldo = TextEditingController();
  int? _categoria;
  DateTime? _ingreso = DateTime.now();
  ArchivoLocal? _foto;
  int? _fotoId;
  bool _cargando = true, _guardando = false;
  Object? _error;

  bool get _nuevo => widget.id == null;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      if (!_nuevo) {
        final x = await api.getMapa('/api/personal/${widget.id}');
        _codigo.text = x['codigo'] ?? '';
        _nombres.text = x['nombres'] ?? '';
        _apellidos.text = x['apellidos'] ?? '';
        _telefono.text = x['telefono'] ?? '';
        _email.text = x['email'] ?? '';
        _sueldo.text = x['sueldoMensual'] == null ? '' : numero(x['sueldoMensual']).replaceAll('.', '');
        _categoria = x['categoriaId'] as int?;
        _ingreso = leerFecha(x['fechaIngreso']);
        _fotoId = x['fotoId'] as int?;
      }
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _cargando = false);
  }

  double? get _valorSueldo => _sueldo.text.trim().isEmpty ? null : double.tryParse(_sueldo.text.trim().replaceAll('.', '').replaceAll(',', '.'));

  Future<void> _guardar() async {
    if (!_form.currentState!.validate()) return;
    if (_ingreso == null) {
      avisar('Indica la fecha de ingreso.', error: true);
      return;
    }
    setState(() => _guardando = true);
    final datos = {
      'codigo': _codigo.text.trim(),
      'nombres': _nombres.text.trim(),
      'apellidos': _apellidos.text.trim(),
      'categoriaId': _categoria,
      'telefono': _telefono.text.trim(),
      'email': _email.text.trim(),
      'fechaIngreso': isoFecha(_ingreso!),
      'sueldoMensual': _valorSueldo,
    };
    try {
      int id;
      String mensaje;
      if (_nuevo) {
        final r = Map<String, dynamic>.from(await api.post('/api/personal', datos) as Map);
        id = r['id'] as int;
        mensaje = mensajeDe(r);
      } else {
        id = widget.id!;
        mensaje = mensajeDe(await api.put('/api/personal/$id', datos));
      }
      if (_foto != null) {
        try {
          await api.put('/api/personal/$id/foto', FormData.fromMap({'foto': _foto!.parte()}));
        } catch (e) {
          mensaje = 'Se guardaron los datos, pero no la foto: ${ApiError.desde(e).mensaje}';
        }
      }
      avisar(mensaje, error: mensaje.startsWith('Se guardaron los datos, pero'));
      ref.invalidate(catalogosProvider);
      if (!mounted) return;
      _nuevo ? context.pushReplacement('/personal/$id') : context.pop(true);
    } catch (e) {
      avisar(ApiError.desde(e).mensaje, error: true);
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Cargando();
    if (_error != null) return VistaError(_error!, reintentar: _cargar);
    final categorias = _lista(ref.watch(catalogosProvider).value?['categoriasPersonal']);
    if (_categoria != null && !categorias.any((c) => c['id'] == _categoria)) {
      categorias.add({'id': _categoria, 'nombre': 'Categoría actual'});
    }
    final foto = Column(children: [
      _foto != null
          ? ClipOval(child: Image.memory(_foto!.bytes, width: 110, height: 110, fit: BoxFit.cover, semanticLabel: 'Foto elegida'))
          : Foto(archivoId: _fotoId, nombre: '${_nombres.text} ${_apellidos.text}', tamano: 110),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () async {
          final a = await elegirFoto(context);
          if (a != null) setState(() => _foto = a);
        },
        icon: const Icon(Icons.photo_camera_outlined),
        label: const Text('Foto'),
      ),
    ]);
    final campos = Column(children: [
      FilaCampos([
        TextFormField(
          controller: _codigo,
          decoration: const InputDecoration(labelText: 'Código *', helperText: 'Ej.: P-010'),
          maxLength: 20,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe el código del empleado.' : null,
        ),
        DropdownButtonFormField<int>(
          initialValue: _categoria,
          decoration: const InputDecoration(labelText: 'Categoría *'),
          items: [for (final c in categorias) DropdownMenuItem(value: c['id'] as int, child: Text(c['nombre'] ?? ''))],
          onChanged: (v) => setState(() => _categoria = v),
          validator: (v) => v == null ? 'Elige la categoría.' : null,
        ),
      ]),
      FilaCampos([
        TextFormField(
          controller: _nombres,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Nombres *'),
          maxLength: 80,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe los nombres.' : null,
        ),
        TextFormField(
          controller: _apellidos,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Apellidos *'),
          maxLength: 80,
          validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe los apellidos.' : null,
        ),
      ]),
      FilaCampos([
        TextFormField(controller: _telefono, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Teléfono'), maxLength: 20),
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(labelText: 'Correo'),
          maxLength: 120,
          validator: (v) {
            final t = (v ?? '').trim();
            return t.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t) ? null : 'El correo no es válido.';
          },
        ),
      ]),
      FilaCampos([
        CampoFecha(etiqueta: 'Fecha de ingreso *', valor: _ingreso, hasta: DateTime.now(), alCambiar: (d) => setState(() => _ingreso = d)),
        TextFormField(
          controller: _sueldo,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Sueldo mensual (Bs)', prefixText: 'Bs '),
          validator: (v) {
            if ((v ?? '').trim().isEmpty) return null;
            final n = _valorSueldo;
            return n == null || n < 0 ? 'Escribe un monto válido.' : null;
          },
        ),
      ]),
    ]);
    return Contenido(maxAncho: 980, children: [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(onPressed: () => context.canPop() ? context.pop() : context.go('/personal'), icon: const Icon(Icons.arrow_back), label: const Text('Volver')),
      ),
      Cabecera(_nuevo ? 'Nuevo empleado' : 'Editar empleado'),
      Form(
        key: _form,
        child: Tarjeta(
          relleno: const EdgeInsets.all(18),
          child: LayoutBuilder(
            builder: (context, c) => c.maxWidth < 640
                ? Column(children: [foto, const SizedBox(height: 16), campos])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [foto, const SizedBox(width: 24), Expanded(child: campos)]),
          ),
        ),
      ),
      separador,
      Wrap(alignment: WrapAlignment.end, spacing: 10, children: [
        OutlinedButton(onPressed: () => context.canPop() ? context.pop() : context.go('/personal'), child: const Text('Cancelar')),
        FilledButton.icon(onPressed: _guardando ? null : _guardar, icon: const Icon(Icons.save_outlined), label: const Text('Guardar')),
      ]),
    ]);
  }
}
