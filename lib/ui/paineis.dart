import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/atualizacao.dart';
import '../core/models.dart';
import '../core/nativo.dart';
import '../core/rota.dart';

const _titulo = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);

/// Ações de uma parada.
class PainelParada extends StatefulWidget {
  const PainelParada(this.rota, this.id,
      {super.key, required this.aoNavegar, required this.aoAjustar});
  final Rota rota;
  final String id;
  final VoidCallback aoNavegar;
  final VoidCallback aoAjustar;

  @override
  State<PainelParada> createState() => _PainelParadaState();
}

class _PainelParadaState extends State<PainelParada> {
  late final Parada p =
      widget.rota.paradas.firstWhere((p) => p.id == widget.id);
  late final _obs = TextEditingController(text: p.observacao);

  @override
  void dispose() {
    _obs.dispose();
    super.dispose();
  }

  void _fechar(VoidCallback acao) {
    Navigator.pop(context);
    acao();
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 12 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(p.lugar.titulo, style: _titulo),
          if (p.lugar.detalhe.isNotEmpty)
            Text(p.lugar.detalhe,
                style: TextStyle(fontSize: 16, color: cores.onSurfaceVariant)),
          if (p.lugar.aviso != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${p.lugar.aviso}. Se precisar, ajuste o ponto.',
                  style: TextStyle(fontSize: 15, color: cores.error)),
            ),
          const SizedBox(height: 14),
          TextField(
            controller: _obs,
            onChanged: (t) => widget.rota.anotar(p.id, t),
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: 16),
            decoration: const InputDecoration(
              prefixIcon: Icon(LucideIcons.stickyNote),
              hintText: 'Apartamento, quem recebe, troco',
            ),
          ),
          const SizedBox(height: 14),
          if (p.pendente) ...[
            FilledButton.icon(
              onPressed: () => _fechar(widget.aoNavegar),
              icon: const Icon(LucideIcons.navigation),
              label: const Text('Navegar até aqui'),
            ),
            const SizedBox(height: 10),
            Row(children: [
              for (final (t, i, s) in [
                ('Entregue', LucideIcons.check, Situacao.entregue),
                ('Não entregue', LucideIcons.x, Situacao.falhou),
              ]) ...[
                if (s == Situacao.falhou) const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8)),
                    onPressed: () =>
                        _fechar(() => widget.rota.marcar(p.id, s)),
                    child: FittedBox(
                      child: Row(children: [
                        Icon(i, size: 20),
                        const SizedBox(width: 8),
                        Text(t),
                      ]),
                    ),
                  ),
                ),
              ],
            ]),
          ] else
            FilledButton.icon(
              onPressed: () => _fechar(
                  () => widget.rota.marcar(p.id, Situacao.pendente)),
              icon: const Icon(LucideIcons.undo2),
              label: const Text('Devolver para a rota'),
            ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (p.pendente)
                TextButton.icon(
                  onPressed: () => _fechar(widget.aoAjustar),
                  icon: const Icon(LucideIcons.move, size: 20),
                  label: const Text('Ajustar ponto'),
                ),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: cores.error),
                onPressed: () => _fechar(() => widget.rota.remover(p.id)),
                icon: const Icon(LucideIcons.trash2, size: 20),
                label: const Text('Remover'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class PainelAjustes extends StatefulWidget {
  const PainelAjustes(this.rota, this.atualizacao, {super.key});
  final Rota rota;
  final Atualizacao atualizacao;

  @override
  State<PainelAjustes> createState() => _PainelAjustesState();
}

class _PainelAjustesState extends State<PainelAjustes>
    with WidgetsBindingObserver {
  Map<dynamic, dynamic> _rec = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ler();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _ler();
  }

  Future<void> _ler() async {
    final r = await Nativo.recursos();
    if (mounted) setState(() => _rec = r);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rota;
    const forte = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
    Widget escolha<T extends Object>(String nome, T valor,
            List<(T, String, IconData)> opcoes, void Function(T) f) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(nome, style: forte),
              const SizedBox(height: 8),
              SegmentedButton<T>(
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  selectedBackgroundColor:
                      Theme.of(context).colorScheme.primary,
                  selectedForegroundColor:
                      Theme.of(context).colorScheme.onPrimary,
                  textStyle: const TextStyle(
                      fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w600),
                ),
                segments: [
                  for (final (v, t, i) in opcoes)
                    ButtonSegment(value: v, label: Text(t), icon: Icon(i, size: 20)),
                ],
                selected: {valor},
                onSelectionChanged: (s) => f(s.first),
              ),
            ],
          ),
        );
    final falta = _rec[r.navegador] == false;
    return ListenableBuilder(
      listenable: r,
      builder: (context, _) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, 16 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Ajustes', style: _titulo),
            const SizedBox(height: 16),
            escolha('Navegar com', r.navegador, const [
              ('maps', 'Google Maps', LucideIcons.mapPin),
              ('waze', 'Waze', LucideIcons.navigation),
            ], (v) => r.preferencias(navegador: v)),
            if (falta)
              Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Text(
                  'Este app não está instalado no celular.',
                  style: TextStyle(
                      fontSize: 15, color: Theme.of(context).colorScheme.error),
                ),
              ),
            escolha('Veículo', r.moto, const [
              (true, 'Moto', LucideIcons.bike),
              (false, 'Carro', LucideIcons.car),
            ], (v) => r.preferencias(moto: v)),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Voltar ao início', style: forte),
              subtitle: const Text('Conta a volta ao escolher a ordem'),
              value: r.voltar,
              onChanged: r.definirVoltar,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bolha sobre o mapa', style: forte),
              subtitle: const Text(
                  'Marca a entrega e abre a próxima sem sair do Maps ou do Waze'),
              value: _rec['bolha'] == true,
              onChanged: (_) => Nativo.pedirBolha(),
            ),
            ListenableBuilder(
              listenable: widget.atualizacao,
              builder: (_, _) {
                final a = widget.atualizacao;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                      switch (a.fase) {
                        Fase.parada => 'Procurar atualização',
                        Fase.procurando => 'Procurando atualização',
                        Fase.disponivel => 'Atualizar para a versão ${a.nova}',
                        Fase.baixando => 'Baixando ${(a.progresso * 100).round()}%',
                        Fase.pronta => 'Instalar versão ${a.nova}',
                      },
                      style: forte),
                  subtitle: Text(a.erro ??
                      (a.instalada.isEmpty ? 'Versão do app' : 'Versão instalada: ${a.instalada}')),
                  trailing: const Icon(LucideIcons.download),
                  onTap: () => a.fase == Fase.parada
                      ? a.procurar(manual: true)
                      : a.atualizar(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
