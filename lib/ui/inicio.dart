import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/atualizacao.dart';
import '../core/lista.dart';
import '../core/models.dart';
import '../core/nativo.dart';
import '../core/rota.dart';
import 'buscar.dart';
import 'colar_lista.dart';
import 'mapa.dart';
import 'paineis.dart';
import 'tema.dart';

class Inicio extends StatefulWidget {
  const Inicio(this.rota, {super.key});
  final Rota rota;

  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> with WidgetsBindingObserver {
  final _mapa = GlobalKey<MapaState>();
  final _atualizacao = Atualizacao();
  Parada? _ajustando;

  Rota get r => widget.rota;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Nativo.escutar((metodo, dado) async {
      if (metodo == 'compartilhado') _receber(dado as String);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await r.sincronizar();
      if (r.pendentes.isNotEmpty) unawaited(r.recalcular());
      final t = await Nativo.compartilhado();
      if (t != null) _receber(t);
      unawaited(_atualizacao.procurar());
      await r.localizar();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      r.sincronizar();
      _atualizacao.procurar();
      r.localizar(pedir: false);
    } else if (s == AppLifecycleState.paused) {
      r.pausarGps();
    }
  }

  void _avisar(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  /// Endereço, lista ou link enviado pelo "Compartilhar" de outro app.
  Future<void> _receber(String t) async {
    final temLink = RegExp(r'https?://|geo:').hasMatch(t);
    final lidos = lerLista(t);
    if (!temLink || lidos.length > 1 && lidos.any((p) => p.observacao.isNotEmpty)) {
      if (lidos.isEmpty) return _avisar('O texto recebido não tem endereço.');
      await _painel(ColarLista(r, inicial: t));
      return;
    }
    _avisar('Procurando o local compartilhado');
    Lugar? l;
    try {
      l = await r.busca.melhor(t, r.perto);
    } catch (_) {}
    if (!mounted) return;
    if (l == null) return _avisar('Não consegui ler o local deste link.');
    r.adicionar(l);
    _avisar('Parada adicionada: ${l.titulo}');
  }

  Future<T?> _painel<T>(Widget w) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => w);

  void _abrirBusca({bool partida = false}) => Navigator.push(
      context, MaterialPageRoute<void>(builder: (_) => Buscar(r, partida: partida)));

  void _abrirParada(String id) => _painel<void>(PainelParada(r, id,
      aoNavegar: () => _navegar(id),
      aoAjustar: () {
        final p = r.paradas.firstWhere((p) => p.id == id);
        setState(() => _ajustando = p);
        _mapa.currentState
            ?.irPara(p.lugar.ponto, zoom: 17.5, descontarPainel: false);
      }));

  Future<void> _segurou(Ponto p) async {
    if (_ajustando != null) return;
    final l = await r.busca.lugarEm(p);
    if (!mounted) return;
    await _painel<void>(Builder(
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.paddingOf(c).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.titulo,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
            Text(l.detalhe,
                style: TextStyle(
                    fontSize: 16, color: Theme.of(c).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(c);
                r.adicionar(l);
              },
              icon: const Icon(LucideIcons.plus),
              label: const Text('Adicionar parada'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(c);
                r.definirPartida(l);
              },
              icon: const Icon(LucideIcons.flag),
              label: const Text('Partir daqui'),
            ),
          ],
        ),
      ),
    ));
  }

  Future<void> _navegar([String? id]) async {
    if (!r.bolhaExplicada) {
      final rec = await Nativo.recursos();
      if (!mounted) return;
      if (rec['bolha'] != true) {
        final ativar = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: const Text('Seguir sem voltar ao app'),
            content: const Text(
                'Uma bolha pode ficar sobre o Maps ou o Waze. Nela você marca a '
                'entrega e a próxima parada abre sozinha. Para isso, permita a '
                'sobreposição a outros apps na tela a seguir.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Navegar sem bolha')),
              TextButton(
                  onPressed: () => Navigator.pop(c, true),
                  child: const Text('Permitir')),
            ],
          ),
        );
        if (ativar == null) return;
        r.preferencias(bolhaExplicada: true);
        if (ativar) {
          try {
            await Nativo.pedirBolha();
          } catch (_) {
            if (mounted) _avisar('Ative a bolha nas configurações do Android.');
          }
          return;
        }
      }
    }
    if (!await r.navegar(id) && mounted) {
      _avisar('Instale o Google Maps ou o Waze para navegar.');
    }
  }

  Future<void> _novaRota() async {
    if (r.pendentes.isNotEmpty) {
      final sim = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Começar uma rota nova?'),
          content: const Text('Todas as paradas desta rota serão apagadas.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            TextButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Apagar paradas')),
          ],
        ),
      );
      if (sim != true) return;
    }
    r.novaRota();
  }

  Future<void> _confirmarAjuste() async {
    final p = _ajustando!;
    final c = _mapa.currentState?.centro;
    setState(() => _ajustando = null);
    if (c != null) {
      r.moverPonto(p.id, Lugar(p.lugar.titulo, p.lugar.detalhe, c));
    }
    _mapa.currentState?.enquadrar();
  }

  @override
  Widget build(BuildContext context) {
    final altura = MediaQuery.sizeOf(context).height;
    _mapa.currentState?.cobertura = altura * .46;
    return PopScope(
      canPop: _ajustando == null,
      onPopInvokedWithResult: (saiu, _) {
        if (!saiu) setState(() => _ajustando = null);
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          Positioned.fill(
              child: Mapa(r, key: _mapa, aoTocarParada: _abrirParada, aoSegurar: _segurou)),
          if (_ajustando != null)
            _Ajuste(
                titulo: _ajustando!.lugar.titulo,
                aoCancelar: () => setState(() => _ajustando = null),
                aoConfirmar: _confirmarAjuste)
          else ...[
            Positioned(
              right: 12,
              top: MediaQuery.paddingOf(context).top + 8,
              child: Column(children: [
                _BotaoMapa(LucideIcons.settings2, 'Ajustes',
                    () => _painel<void>(PainelAjustes(r, _atualizacao))),
                _BotaoMapa(LucideIcons.locateFixed, 'Minha localização', () {
                  if (r.aqui != null) {
                    _mapa.currentState?.irPara(r.aqui!);
                  } else {
                    r.localizar();
                  }
                }),
                _BotaoMapa(LucideIcons.route, 'Ver rota inteira',
                    () => _mapa.currentState?.enquadrar()),
              ]),
            ),
            DraggableScrollableSheet(
              initialChildSize: .46,
              minChildSize: .24,
              maxChildSize: .92,
              snap: true,
              snapSizes: const [.46],
              builder: (_, rolagem) => ListenableBuilder(
                  listenable: r, builder: (c, _) => _lista(c, rolagem)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ListenableBuilder(listenable: r, builder: (c, _) => _rodape(c)),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _rodape(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    if (r.paradas.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: cores.surface,
        border: Border(top: BorderSide(color: cores.outlineVariant)),
      ),
      child: Row(children: [
        IconButton.outlined(
          tooltip: 'Adicionar parada',
          style: IconButton.styleFrom(
            minimumSize: const Size(58, 54),
            side: BorderSide(color: cores.outlineVariant, width: 1.5),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          onPressed: _abrirBusca,
          icon: Icon(LucideIcons.plus, color: cores.onSurface),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: r.pendentes.isEmpty
              ? FilledButton.icon(
                  onPressed: _novaRota,
                  icon: const Icon(LucideIcons.rotateCcw),
                  label: const Text('Nova rota'))
              : FilledButton.icon(
                  onPressed: _navegar,
                  icon: const Icon(LucideIcons.navigation),
                  label: Text(r.resolvidas.isEmpty
                      ? 'Iniciar rota'
                      : 'Ir para a parada ${r.resolvidas.length + 1}')),
        ),
      ]),
    );
  }

  Widget _lista(BuildContext context, ScrollController rolagem) {
    final cores = Theme.of(context).colorScheme;
    final pend = r.pendentes;
    final feitas = r.resolvidas;
    final apagado = TextStyle(color: cores.onSurfaceVariant, fontSize: 15);
    return Material(
      color: cores.surface,
      elevation: 12,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: CustomScrollView(controller: rolagem, slivers: [
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 6),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                    color: cores.outlineVariant,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            _FaixaAtualizacao(_atualizacao),
            if (r.paradas.isNotEmpty) _resumo(cores, apagado),
            if (r.semLocalizacao && r.partida == null) _pedirLocal(cores),
            _LinhaRota(
              marca: const _Marca(cor: azulRota, icone: LucideIcons.flag),
              embaixo: pend.isNotEmpty,
              aoTocar: feitas.isEmpty ? () => _abrirBusca(partida: true) : null,
              child: Row(children: [
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Partindo de', style: apagado.copyWith(fontSize: 14)),
                        Text(r.partida?.titulo ?? 'Minha localização',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600)),
                      ]),
                ),
                if (feitas.isEmpty)
                  Icon(LucideIcons.squarePen, size: 20, color: cores.onSurfaceVariant),
              ]),
            ),
            if (r.paradas.isEmpty) _vazio(apagado),
          ]),
        ),
        SliverReorderableList(
          itemCount: pend.length,
          onReorderItem: r.arrastar,
          itemBuilder: (_, i) {
            final p = pend[i];
            final t = r.trechos[p.id];
            final longe = r.origem != null &&
                r.origem!.distancia(p.lugar.ponto) > 100000;
            return Material(
              key: ValueKey(p.id),
              color: cores.surface,
              child: _LinhaRota(
                marca: _Marca(
                    cor: i == 0 ? amarelo : (cores.brightness == Brightness.light ? tinta : const Color(0xFF4A545E)),
                    corTexto: i == 0 ? tinta : Colors.white,
                    texto: '${feitas.length + i + 1}'),
                emcima: true,
                embaixo: i < pend.length - 1 || r.voltar,
                aoTocar: () => _abrirParada(p.id),
                child: Row(children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.lugar.titulo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w600)),
                        Text(
                          [
                            if (t != null)
                              '${formatarTempo(t.segundos)}, ${formatarDistancia(t.metros)}',
                            if (p.lugar.detalhe.isNotEmpty) p.lugar.detalhe,
                          ].join('  ·  '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: apagado,
                        ),
                        if (p.observacao.isNotEmpty)
                          Text(p.observacao,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w600)),
                        if (longe || p.lugar.aviso != null)
                          Text(
                              longe
                                  ? 'Muito longe da partida, confira o endereço'
                                  : p.lugar.aviso!,
                              style: TextStyle(fontSize: 14, color: cores.error)),
                      ],
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: i,
                    child: Semantics(
                      label: 'Arrastar para mudar a ordem',
                      // A cor faz a área inteira responder ao toque, não só o ícone.
                      child: Container(
                          width: 48,
                          height: 48,
                          color: Colors.transparent,
                          child: Icon(LucideIcons.gripVertical,
                              color: cores.onSurfaceVariant)),
                    ),
                  ),
                ]),
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (r.voltar && pend.isNotEmpty)
              _LinhaRota(
                marca: const _Marca(cor: azulRota, icone: LucideIcons.house),
                emcima: true,
                child: Text('Volta ao início',
                    style: apagado.copyWith(fontSize: 16)),
              ),
            if (feitas.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                child: Text('Concluídas',
                    style: apagado.copyWith(fontWeight: FontWeight.w700)),
              ),
            for (final p in feitas)
              _LinhaRota(
                marca: p.situacao == Situacao.entregue
                    ? const _Marca(cor: verde, icone: LucideIcons.check)
                    : const _Marca(cor: vermelho, icone: LucideIcons.x),
                aoTocar: () => _abrirParada(p.id),
                child: Text(p.lugar.titulo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: apagado.copyWith(fontSize: 16)),
              ),
            if (r.paradas.isNotEmpty && pend.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                  child: TextButton.icon(
                      onPressed: _novaRota,
                      icon: const Icon(LucideIcons.rotateCcw, size: 20),
                      label: const Text('Nova rota')),
                ),
              ),
            SizedBox(height: 96 + MediaQuery.paddingOf(context).bottom),
          ]),
        ),
      ]),
    );
  }

  Widget _resumo(ColorScheme cores, TextStyle apagado) {
    final pend = r.pendentes.length;
    final entregues =
        r.resolvidas.where((p) => p.situacao == Situacao.entregue).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              pend == 0
                  ? 'Rota concluída'
                  : r.trechos.isEmpty
                      ? (pend == 1 ? '1 parada' : '$pend paradas')
                      : '${formatarTempo(r.segundos)}, ${formatarDistancia(r.metros)}',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
            ),
            Text(
              pend == 0
                  ? '$entregues de ${r.paradas.length} entregues'
                  : r.calculando
                      ? 'Procurando o melhor caminho'
                      : r.origem == null
                          ? 'Escolha a partida para organizar'
                          : r.estimado
                              ? 'Tempo estimado, sem dados das ruas'
                              : '${pend == 1 ? 'Falta 1 parada' : 'Faltam $pend paradas'}'
                                  '${r.ordemManual ? ', na sua ordem' : ', na melhor ordem'}',
              style: apagado,
            ),
          ]),
        ),
        if (r.calculando)
          const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox.square(
                dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)),
          )
        else if (pend > 1)
          TextButton.icon(
              onPressed: r.reorganizar,
              icon: const Icon(LucideIcons.wandSparkles, size: 20),
              label: const Text('Reorganizar')),
      ]),
    );
  }

  Widget _pedirLocal(ColorScheme cores) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: Icon(LucideIcons.triangleAlert, color: cores.error),
        title: const Text('Localização desligada',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
        subtitle: const Text('Toque para permitir ou escolha a partida abaixo'),
        onTap: () async {
          if (!await Geolocator.isLocationServiceEnabled()) {
            await Geolocator.openLocationSettings();
          } else if (await Geolocator.checkPermission() ==
              LocationPermission.deniedForever) {
            await Geolocator.openAppSettings();
          } else {
            unawaited(_atualizacao.procurar());
      await r.localizar();
          }
        },
      );

  Widget _vazio(TextStyle apagado) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FilledButton.icon(
              onPressed: _abrirBusca,
              icon: const Icon(LucideIcons.plus),
              label: const Text('Adicionar paradas')),
          const SizedBox(height: 10),
          OutlinedButton.icon(
              onPressed: () => _painel<int>(ColarLista(r)),
              icon: const Icon(LucideIcons.clipboardPaste),
              label: const Text('Colar lista de endereços')),
          const SizedBox(height: 14),
          Text(
            'Insira as entregas em qualquer ordem. O app monta o caminho mais '
            'curto. No Google Maps, use Compartilhar para mandar um local para cá.',
            style: apagado,
          ),
        ]),
      );
}

/// Aviso de versão nova, no topo do painel.
class _FaixaAtualizacao extends StatelessWidget {
  const _FaixaAtualizacao(this.a);
  final Atualizacao a;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: a,
      builder: (_, _) {
        if (a.fase == Fase.parada || a.fase == Fase.procurando) {
          return const SizedBox.shrink();
        }
        final baixando = a.fase == Fase.baixando;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Material(
            color: cores.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              ListTile(
                onTap: baixando ? null : a.atualizar,
                leading: const Icon(LucideIcons.download),
                title: Text(
                    baixando
                        ? 'Baixando ${(a.progresso * 100).round()}%'
                        : a.fase == Fase.pronta
                            ? 'Instalar versão ${a.nova}'
                            : 'Atualizar para a versão ${a.nova}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                subtitle: a.erro != null
                    ? Text(a.erro!, style: TextStyle(color: cores.error))
                    : a.notas.isEmpty
                        ? null
                        : Text(a.notas, maxLines: 3, overflow: TextOverflow.ellipsis),
              ),
              if (baixando) LinearProgressIndicator(value: a.progresso),
            ]),
          ),
        );
      },
    );
  }
}

/// Linha da lista ligada às vizinhas pelo traço do percurso.
class _LinhaRota extends StatelessWidget {
  const _LinhaRota(
      {required this.marca,
      required this.child,
      this.emcima = false,
      this.embaixo = false,
      this.aoTocar});
  final Widget marca;
  final Widget child;
  final bool emcima;
  final bool embaixo;
  final VoidCallback? aoTocar;

  @override
  Widget build(BuildContext context) {
    Widget traco(bool v) => Expanded(
        child: Container(width: 4, color: v ? azulRota : Colors.transparent));
    return InkWell(
      onTap: aoTocar,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: IntrinsicHeight(
          child: Row(children: [
            SizedBox(
              width: 72,
              child: Column(children: [traco(emcima), marca, traco(embaixo)]),
            ),
            Expanded(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 9, 12, 9), child: child),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Marca extends StatelessWidget {
  const _Marca(
      {required this.cor, this.icone, this.texto, this.corTexto = Colors.white});
  final Color cor;
  final IconData? icone;
  final String? texto;
  final Color corTexto;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
        child: icone != null
            ? Icon(icone, size: 18, color: corTexto)
            : Text(texto!,
                style: TextStyle(
                    color: corTexto, fontSize: 16, fontWeight: FontWeight.w700)),
      );
}

class _BotaoMapa extends StatelessWidget {
  const _BotaoMapa(this.icone, this.nome, this.aoTocar);
  final IconData icone;
  final String nome;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: IconButton(
        tooltip: nome,
        onPressed: aoTocar,
        style: IconButton.styleFrom(
          minimumSize: const Size.square(48),
          backgroundColor: cores.surface,
          foregroundColor: cores.onSurface,
          elevation: 3,
          shadowColor: Colors.black54,
        ),
        icon: Icon(icone, size: 22),
      ),
    );
  }
}

class _Ajuste extends StatelessWidget {
  const _Ajuste(
      {required this.titulo, required this.aoCancelar, required this.aoConfirmar});
  final String titulo;
  final VoidCallback aoCancelar;
  final VoidCallback aoConfirmar;

  @override
  Widget build(BuildContext context) => Positioned.fill(
        child: Stack(children: [
          // Alvo exatamente no centro do mapa.
          IgnorePointer(
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: vermelho, width: 4),
                ),
                child: const Center(
                    child: CircleAvatar(radius: 3, backgroundColor: vermelho)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              elevation: 12,
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    20, 18, 20, 14 + MediaQuery.paddingOf(context).bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(titulo,
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w700)),
                    const Text('Mova o mapa até o alvo ficar na entrada certa.',
                        style: TextStyle(fontSize: 16)),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                          child: OutlinedButton(
                              onPressed: aoCancelar, child: const Text('Cancelar'))),
                      const SizedBox(width: 10),
                      Expanded(
                          child: FilledButton(
                              onPressed: aoConfirmar,
                              child: const Text('Salvar ponto'))),
                    ]),
                  ],
                ),
              ),
            ),
          ),
        ]),
      );
}
