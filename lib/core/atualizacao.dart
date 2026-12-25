import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'nativo.dart';

enum Fase { parada, procurando, disponivel, baixando, pronta }

/// Atualização pelo próprio app, a partir do último release do GitHub.
class Atualizacao extends ChangeNotifier {
  static const manifesto =
      'https://github.com/patrickcbjj/rota-certa/releases/latest/download/versao.json';

  Fase fase = Fase.parada;
  String instalada = '';
  String nova = '';
  String notas = '';
  double progresso = 0;
  String? erro;
  DateTime? _ultima;
  String _url = '';
  String _sha256 = '';
  String _arquivo = '';

  Future<void> procurar({bool manual = false}) async {
    if (fase != Fase.parada) return;
    final u = _ultima;
    if (!manual && u != null && DateTime.now().difference(u).inHours < 2) return;
    erro = null;
    _mudar(Fase.procurando);
    try {
      final v = await Nativo.versao();
      instalada = v['nome'] as String;
      final r = await http
          .get(Uri.parse(manifesto))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
      _ultima = DateTime.now();
      final apk = (j['apks'] as Map<String, dynamic>)[v['abi']];
      if (apk != null && (j['codigo'] as int) > (v['codigo'] as int)) {
        nova = j['versao'];
        notas = j['notas'] ?? '';
        _url = apk['url'];
        _sha256 = apk['sha256'];
        _mudar(Fase.disponivel);
        return;
      }
    } catch (e) {
      debugPrint('Atualização: $e');
      if (manual) erro = 'Não deu para verificar. Confira a internet.';
    }
    _mudar(Fase.parada);
  }

  Future<void> atualizar() async {
    if (fase == Fase.pronta) return _instalar();
    if (fase != Fase.disponivel) return;
    erro = null;
    progresso = 0;
    _mudar(Fase.baixando);
    final cliente = http.Client();
    try {
      _arquivo = await Nativo.arquivoAtualizacao();
      final r = await cliente
          .send(http.Request('GET', Uri.parse(_url)))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200) throw HttpException('HTTP ${r.statusCode}');
      final total = r.contentLength ?? 0;
      var lido = 0;
      final saida = File(_arquivo).openWrite();
      try {
        await for (final b in r.stream.timeout(const Duration(seconds: 30))) {
          saida.add(b);
          lido += b.length;
          final p = total == 0 ? 0.0 : lido / total;
          if (p - progresso >= .01 || p == 1) {
            progresso = p;
            notifyListeners();
          }
        }
      } finally {
        await saida.close();
      }
      _mudar(Fase.pronta);
    } catch (e) {
      debugPrint('Atualização: $e');
      erro = 'O download falhou. Toque para tentar de novo.';
      _mudar(Fase.disponivel);
      return;
    } finally {
      cliente.close();
    }
    await _instalar();
  }

  Future<void> _instalar() async {
    try {
      switch (await Nativo.instalar(_arquivo, _sha256)) {
        case 'permissao':
          erro = 'Permita a instalação e toque de novo.';
        case 'corrompido':
          erro = 'O arquivo veio com erro. Toque para baixar de novo.';
          fase = Fase.disponivel;
        default:
          erro = null;
      }
    } catch (e) {
      debugPrint('Atualização: $e');
      erro = 'O Android não abriu o instalador. Toque para tentar de novo.';
    }
    notifyListeners();
  }

  void _mudar(Fase f) {
    fase = f;
    notifyListeners();
  }
}
