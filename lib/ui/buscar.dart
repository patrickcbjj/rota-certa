import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/nativo.dart';
import '../core/rota.dart';
import 'colar_lista.dart';

/// Busca de endereço. Para paradas, a tela continua aberta para inserir várias
/// em sequência; para a partida, devolve a escolha e fecha.
class Buscar extends StatefulWidget {
  const Buscar(this.rota, {super.key, this.partida = false});
  final Rota rota;
  final bool partida;

  @override
  State<Buscar> createState() => _BuscarState();
}

class _BuscarState extends State<Buscar> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  Timer? _espera;
  StreamSubscription<List<Lugar>>? _busca;
  List<Lugar> _achados = [];
  bool _buscando = false;
  bool _terminou = false;
  final _novas = <String>[];

  @override
  void dispose() {
    _espera?.cancel();
    _busca?.cancel();
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _digitou(String t) {
    _espera?.cancel();
    _busca?.cancel();
    t = t.trim();
    if (t.length < 3) {
      setState(() {
        _achados = [];
        _buscando = _terminou = false;
      });
      return;
    }
    setState(() {
      _buscando = true;
      _terminou = false;
    });
    _espera = Timer(const Duration(milliseconds: 350), () {
      _busca = widget.rota.busca.procurar(t, widget.rota.perto).listen(
        (l) => setState(() => _achados = l),
        onDone: () => setState(() {
          _buscando = false;
          _terminou = true;
        }),
      );
    });
  }

  Future<void> _falar() async {
    try {
      final t = await Nativo.ouvir();
      if (t == null || !mounted) return;
      _texto.text = t;
      _digitou(t);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Este celular não tem reconhecimento de voz ativo.')));
    }
  }

  void _escolher(Lugar l) {
    if (widget.partida) {
      widget.rota.definirPartida(l);
      Navigator.pop(context);
      return;
    }
    widget.rota.adicionar(l);
    setState(() {
      _novas.insert(0, l.titulo);
      _achados = [];
      _terminou = false;
    });
    _texto.clear();
    _foco.requestFocus();
  }

  Future<void> _lista() async {
    final n = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ColarLista(widget.rota),
    );
    if (n != null && n > 0 && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final apagado = TextStyle(color: cores.onSurfaceVariant, fontSize: 15);
    return Scaffold(
      backgroundColor: cores.surface,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
            child: Row(children: [
              IconButton(
                tooltip: 'Voltar',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(LucideIcons.arrowLeft),
              ),
              Expanded(
                child: TextField(
                  controller: _texto,
                  focusNode: _foco,
                  autofocus: true,
                  onChanged: _digitou,
                  onSubmitted: (_) {
                    if (_achados.isNotEmpty) _escolher(_achados.first);
                  },
                  textInputAction: TextInputAction.search,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    hintText: widget.partida
                        ? 'De onde você sai?'
                        : 'Rua e número, CEP ou nome',
                    suffixIcon: IconButton(
                      tooltip: 'Falar o endereço',
                      onPressed: _falar,
                      icon: const Icon(LucideIcons.mic),
                    ),
                  ),
                ),
              ),
            ]),
          ),
          SizedBox(
            height: 3,
            child: _buscando
                ? const LinearProgressIndicator(backgroundColor: Colors.transparent)
                : null,
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (_texto.text.isEmpty) ...[
                  if (widget.partida)
                    ListTile(
                      leading: const Icon(LucideIcons.locateFixed),
                      title: const Text('Minha localização atual',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      onTap: () {
                        widget.rota.definirPartida(null);
                        widget.rota.localizar();
                        Navigator.pop(context);
                      },
                    )
                  else
                    ListTile(
                      leading: const Icon(LucideIcons.clipboardPaste),
                      title: const Text('Colar lista de endereços',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                      subtitle: Text('Do WhatsApp ou da planilha, um por linha',
                          style: apagado),
                      onTap: _lista,
                    ),
                  if (_novas.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                      child: Text(
                        _novas.length == 1
                            ? '1 parada adicionada'
                            : '${_novas.length} paradas adicionadas',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                    for (final n in _novas)
                      ListTile(
                        dense: true,
                        leading: const Icon(LucideIcons.check, size: 20),
                        title: Text(n, style: const TextStyle(fontSize: 16)),
                      ),
                  ],
                ],
                for (final l in _achados)
                  ListTile(
                    leading: const Icon(LucideIcons.mapPin),
                    title: Text(l.titulo,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (l.detalhe.isNotEmpty) Text(l.detalhe, style: apagado),
                        if (l.aviso != null)
                          Text(l.aviso!,
                              style: TextStyle(color: cores.error, fontSize: 14)),
                      ],
                    ),
                    trailing: widget.partida ? null : const Icon(LucideIcons.plus),
                    onTap: () => _escolher(l),
                  ),
                if (_terminou && _achados.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Nenhum endereço encontrado. Confira a internet ou inclua o '
                      'bairro e a cidade. Você também pode segurar o dedo no mapa '
                      'para marcar o ponto.',
                      style: apagado.copyWith(fontSize: 16),
                    ),
                  ),
              ],
            ),
          ),
          if (_novas.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.route),
                  label: const Text('Ver rota organizada'),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}
