import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/lista.dart';
import '../core/models.dart';
import '../core/rota.dart';

/// Transforma um texto com vários endereços em paradas.
class ColarLista extends StatefulWidget {
  const ColarLista(this.rota, {super.key, this.inicial});
  final Rota rota;
  final String? inicial;

  @override
  State<ColarLista> createState() => _ColarListaState();
}

class _ColarListaState extends State<ColarLista> {
  late final _texto = TextEditingController(text: widget.inicial);
  List<Pedido> _linhas = [];
  int _versao = 0;
  final _achados = <int, Lugar?>{};
  final _opcoes = <int, List<Lugar>>{};

  bool get _procurando => _achados.length < _linhas.length;

  @override
  void initState() {
    super.initState();
    if (widget.inicial != null) _procurar();
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  Future<void> _colar() async {
    final d = await Clipboard.getData(Clipboard.kTextPlain);
    if (d?.text != null) _texto.text = d!.text!;
  }

  Future<void> _procurar() async {
    final versao = ++_versao;
    _achados.clear();
    _opcoes.clear();
    _linhas = lerLista(_texto.text).take(150).toList();
    if (mounted) setState(() {});
    var proxima = 0;
    Future<void> trabalhar() async {
      while (versao == _versao && proxima < _linhas.length && mounted) {
        final i = proxima++;
        var o = <Lugar>[];
        try {
          o = await widget.rota.busca.opcoes(
              _linhas[i].endereco, widget.rota.perto,
              cidade: _linhas[i].cidade);
        } catch (_) {}
        if (mounted && versao == _versao) {
          setState(() {
            _opcoes[i] = o;
            _achados[i] = o.firstOrNull;
          });
        }
      }
    }

    await Future.wait([for (var i = 0; i < 3; i++) trabalhar()]);
  }

  Future<void> _trocar(int i) async {
    final l = await showDialog<Lugar>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(_linhas[i].endereco, style: const TextStyle(fontSize: 19)),
        children: [
          for (final o in _opcoes[i]!.take(6))
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              title: Text(o.titulo,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              subtitle: Text(o.detalhe),
              onTap: () => Navigator.pop(c, o),
            ),
        ],
      ),
    );
    // A escolha foi feita à mão: o aviso de homônima já cumpriu o papel.
    if (l != null && mounted) {
      setState(() => _achados[i] = l.copyWith(homonima: false));
    }
  }

  void _adicionar() {
    final bons = [
      for (var i = 0; i < _linhas.length; i++)
        if (_achados[i] != null) (_achados[i]!, _linhas[i].observacao)
    ];
    widget.rota.adicionarVarios(bons);
    final faltaram = _linhas.length - bons.length;
    final aviso = ScaffoldMessenger.of(context);
    Navigator.pop(context, bons.length);
    if (faltaram > 0) {
      aviso.showSnackBar(SnackBar(
          content: Text(faltaram == 1
              ? '1 endereço não foi encontrado e ficou de fora.'
              : '$faltaram endereços não foram encontrados e ficaram de fora.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final bons = _achados.values.nonNulls.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_linhas.isEmpty ? 'Lista de endereços' : 'Confira os endereços',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          if (_linhas.isEmpty) ...[
            TextField(
              controller: _texto,
              minLines: 6,
              maxLines: 10,
              style: const TextStyle(fontSize: 16),
              decoration: const InputDecoration(
                  hintText: 'Rua das Flores, 120, Centro, Salvador\n'
                      'Av. Sete de Setembro, 900\n40060-001, 45'),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                    onPressed: _colar,
                    icon: const Icon(LucideIcons.clipboardPaste),
                    label: const Text('Colar')),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                    onPressed: _procurar, child: const Text('Procurar')),
              ),
            ]),
          ] else ...[
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: _linhas.length,
                itemBuilder: (_, i) {
                  final pronto = _achados.containsKey(i);
                  final l = _achados[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox.square(
                      dimension: 24,
                      child: !pronto
                          ? const Padding(
                              padding: EdgeInsets.all(3),
                              child: CircularProgressIndicator(strokeWidth: 2.5))
                          : Icon(
                              l == null
                                  ? LucideIcons.x
                                  : l.aviso != null
                                      ? LucideIcons.triangleAlert
                                      : LucideIcons.check,
                              color: l == null || l.aviso != null ? cores.error : null),
                    ),
                    title: Text(l?.titulo ?? _linhas[i].endereco,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    subtitle: Text([
                      if (pronto) l == null ? 'Não encontrado' : l.detalhe,
                      ?l?.aviso,
                      if (_linhas[i].observacao.isNotEmpty) _linhas[i].observacao,
                    ].join('\n')),
                    trailing: (_opcoes[i]?.length ?? 0) > 1
                        ? const Icon(LucideIcons.chevronsUpDown, size: 20)
                        : null,
                    onTap: (_opcoes[i]?.length ?? 0) > 1 ? () => _trocar(i) : null,
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _procurando || bons == 0 ? null : _adicionar,
              child: Text(_procurando
                  ? 'Procurando ${_achados.length} de ${_linhas.length}'
                  : bons == 1
                      ? 'Adicionar 1 parada'
                      : 'Adicionar $bons paradas'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _versao++;
                _linhas = [];
                _achados.clear();
              }),
              child: const Text('Editar lista'),
            ),
          ],
        ],
      ),
    );
  }
}
