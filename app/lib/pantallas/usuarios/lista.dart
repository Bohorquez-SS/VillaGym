import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../nucleo/api.dart';
import '../../nucleo/formato.dart';
import '../../nucleo/tema.dart';
import '../../widgets/comunes.dart';
import '../../widgets/entrada_rapida.dart';
import '../../widgets/paginacion.dart';

class PantallaUsuarios extends StatefulWidget {
  const PantallaUsuarios({super.key});

  @override
  State<PantallaUsuarios> createState() => _PantallaUsuariosState();
}

class _PantallaUsuariosState extends State<PantallaUsuarios> {
  final _buscar = TextEditingController();
  final _demora = Demora();
  String? _estado;
  late final _p = Paginador((pagina, tamano) => api.getPagina('/api/usuarios', {
        'buscar': _buscar.text,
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
    return ListaPaginada(
      paginador: _p,
      titulo: 'Socios',
      vacio: 'Ningún socio coincide con la búsqueda.',
      encabezado: [
        Cabecera('Socios', subtitulo: 'Personas inscritas en el gimnasio', acciones: [
          FilledButton.icon(onPressed: () => _abrir('/usuarios/nuevo'), icon: const Icon(Icons.person_add_alt_1), label: const Text('Nuevo socio')),
        ]),
        ListenableBuilder(listenable: _p, builder: (context, _) => _kpis()),
        separador,
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
          CampoBuscar(
            controller: _buscar,
            pista: 'Código, nombre o teléfono',
            alCambiar: (_) => _demora(_p.reiniciar),
          ),
          for (final (valor, texto) in const [(null, 'Todos'), ('activo', 'Activos'), ('inactivo', 'Inactivos')])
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
      cabeceraTabla: const CabeceraColumnas(
        inicio: 40,
        fin: 48,
        principal: 'Socio',
        columnas: [(2, 'Teléfono'), (2, 'Mensualidad'), (1, 'Hoy'), (1, 'Estado')],
      ),
      fila: (context, u) => _fila(u),
    );
  }

  Widget _kpis() {
    final r = _p.resumen ?? const {};
    return RejillaKpis(maxColumnas: 5, hijos: [
      Kpi(titulo: 'Socios', valor: numero(r['total'] ?? 0), icono: Icons.groups, color: VG.violeta),
      Kpi(titulo: 'Activos', valor: numero(r['activos'] ?? 0), icono: Icons.check_circle_outline, color: VG.verde,
          sub: Text('${aInt(r['inactivos'])} inactivos')),
      Kpi(titulo: 'Vinieron hoy', valor: numero(r['vinieronHoy'] ?? 0), icono: Icons.login, color: VG.fucsia),
      Kpi(titulo: 'Mensualidad vencida', valor: numero(r['vencidos'] ?? 0), icono: Icons.event_busy, color: VG.rojo,
          alTocar: () => context.go('/mensualidades')),
      Kpi(titulo: 'En el límite hoy', valor: numero(r['enLimite'] ?? 0), icono: Icons.block, color: VG.amarilloTexto, sub: const Text('3 entradas')),
    ]);
  }

  Widget _fila(Map<String, dynamic> u) {
    final alDia = u['alDia'] == true;
    final hoy = aInt(u['entradasHoy']);
    final activo = u['estado'] == 'activo';
    return FilaLista(
      alTocar: () => _abrir('/usuarios/${u['id']}'),
      inicio: Foto(archivoId: u['fotoId'] as int?, nombre: u['nombreCompleto'] ?? '', tamano: 40),
      titulo: Text(u['nombreCompleto'] ?? '', style: VG.cuerpo(peso: FontWeight.w700, color: VG.indigo, size: 15)),
      subtitulo: Text(u['codigo'] ?? ''),
      columnas: [
        (2, Text(u['telefono'] ?? '—', style: VG.cuerpo(size: 13.5))),
        (
          2,
          Text(
            u['vence'] == null ? 'Sin pagos' : (alDia ? 'Al día · vence ${fecha(u['vence'])}' : 'Vencida el ${fecha(u['vence'])}'),
            style: VG.cuerpo(size: 13.5, color: alDia ? VG.texto : VG.rojo, peso: alDia ? FontWeight.w500 : FontWeight.w700),
          )
        ),
        (1, Text('$hoy/3 hoy', style: VG.cuerpo(size: 13.5, peso: FontWeight.w600, color: hoy >= 3 ? VG.fucsia : VG.texto))),
        (1, Align(alignment: Alignment.centerLeft, child: Etiqueta(textoEstado(u['estado']), color: colorEstado(u['estado'])))),
      ],
      fin: IconButton(
        tooltip: 'Registrar entrada de ${u['nombreCompleto']}',
        onPressed: activo && alDia && hoy < 3
            ? () async {
                if (await registrarEntrada(u['id'] as int) != null) _p.recargar();
              }
            : null,
        icon: const Icon(Icons.login, color: VG.fucsia),
      ),
    );
  }
}
