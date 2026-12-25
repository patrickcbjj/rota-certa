import 'busca.dart' show normalizar, separarLista;

/// Uma entrega lida de um texto colado.
class Pedido {
  const Pedido(this.endereco, {this.cidade, this.observacao = ''});

  /// Só o que serve para localizar: rua, número, bairro, cidade e CEP.
  final String endereco;

  /// Cidade escrita no pedido; resultados de outra cidade são descartados.
  final String? cidade;

  /// Nome, telefone, complemento e referência.
  final String observacao;

  @override
  String toString() => '$endereco | $cidade | $observacao';
}

enum _Tipo { telefone, rua, local, outro }

class _Linha {
  _Linha(this.texto, this.tipo);
  final String texto;
  final _Tipo tipo;
}

final _telefone = RegExp(
    r'^\D{0,14}(?:\+?55\s*)?(?:\(?0?\d{2}\)?\s*)?(?:9\s?)?\d{4}[-.\s]?\d{4}\D{0,3}$');
final _rua = RegExp(
    r'^(?:rua|r\.|av\.?|avenida|travessa|trav\.?|tv\.?|alameda|al\.|praca|pca\.?|largo|ladeira|rodovia|rod\.|estrada|estr\.|caminho|via|viela|beco|passagem|servidao|quadra|qd\.?|br[ -]?\d{3})(?=[\s\d])',
    caseSensitive: false);
final _conjunto = RegExp(
    r'^(?:condominio|cond\.?|residencial|conjunto|conj\.?|loteamento|fazenda|sitio|chacara|povoado|distrito|vila)\s',
    caseSensitive: false);
final _cep = RegExp(r'\(?\s*(?:cep:?\s*)?\b\d{5}-?\d{3}\b\s*\)?', caseSensitive: false);
final _link = RegExp(r'https?://|geo:');
final _rotulo = RegExp(
    r'^\*?(nome|cliente|telefone|tel|fone|celular|whatsapp|contato|endereco|end|rua|logradouro|numero|bairro|cidade|cep|complemento|referencia|ponto de referencia)\*?\s*:\s*\*?\s*',
    caseSensitive: false);

/// Troca letras acentuadas uma a uma, preservando posições.
String _semAcento(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇ';
  const para = 'aaaaaeeeeiiiiooooouuuucAAAAAEEEEIIIIOOOOOUUUUC';
  return s.split('').map((c) {
    final i = de.indexOf(c);
    return i < 0 ? c : para[i];
  }).join();
}

bool _temNumero(String s) => RegExp(r',\s*(?:n\S?\s*)?\d|\s\d{1,5}\s*$').hasMatch(s);

List<_Linha> _ler(String bloco) {
  final saida = <_Linha>[];
  for (var l in bloco.split('\n')) {
    l = l
        .replaceFirst(RegExp(r'^\s*\[\d[^\]]*\]\s*[^:]{1,40}:\s*'), '')
        .replaceAll('*', '')
        .trim();
    if (l.isEmpty) continue;
    final m = _rotulo.firstMatch(_semAcento(l));
    if (m != null) {
      final campo = m[1]!.toLowerCase();
      final valor = l.substring(m.end).trim();
      if (valor.isEmpty) continue;
      if (campo == 'numero') {
        final i = saida.lastIndexWhere((x) => x.tipo == _Tipo.rua);
        if (i >= 0) {
          saida[i] = _Linha('${saida[i].texto}, $valor', _Tipo.rua);
          continue;
        }
      }
      saida.add(switch (campo) {
        'endereco' || 'end' || 'logradouro' => _Linha(valor, _Tipo.rua),
        'rua' => _Linha(
            _rua.hasMatch(_semAcento(valor)) ? valor : 'Rua $valor', _Tipo.rua),
        'bairro' || 'cidade' || 'cep' => _Linha(valor, _Tipo.local),
        'telefone' || 'tel' || 'fone' || 'celular' || 'whatsapp' || 'contato' =>
          _Linha(valor, _Tipo.telefone),
        _ => _Linha(valor, _Tipo.outro),
      });
      continue;
    }
    final semItem = l.replaceFirst(RegExp(r'^(?:[-•–]+|\d{1,3}\s*[.)ºª-]\s)\s*'), '');
    final s = _semAcento(semItem);
    if (_link.hasMatch(s) || _rua.hasMatch(s)) {
      saida.add(_Linha(semItem, _Tipo.rua));
    } else if (_cep.hasMatch(s) && !_telefone.hasMatch(s.replaceAll(RegExp(r'[()]'), ''))) {
      saida.add(_Linha(semItem, _Tipo.local));
    } else if (_telefone.hasMatch(s)) {
      saida.add(_Linha(semItem, _Tipo.telefone));
    } else {
      saida.add(_Linha(semItem, _Tipo.outro));
    }
  }
  return saida;
}

/// Lê a lista mandada pelo estabelecimento.
///
/// Se o texto traz dados de cliente (telefone, rótulos, bairro em outra
/// linha), agrupa tudo por entrega. Senão, cada linha é um endereço.
List<Pedido> lerLista(String texto) {
  texto = texto.replaceAll('\r', '').replaceAll(RegExp('[\u200b-\u200f\u202a-\u202e\u2060-\u2069\ufeff]'), '').replaceAll('\u00a0', ' ');
  final tudo = _ler(texto);
  final estruturado = tudo.any((l) => l.tipo == _Tipo.telefone) ||
      texto.split('\n').any((l) => _rotulo.hasMatch(_semAcento(l.trim()))) ||
      [
        for (var i = 1; i < tudo.length; i++)
          tudo[i].tipo == _Tipo.local && tudo[i - 1].tipo == _Tipo.rua &&
              _cep.firstMatch(tudo[i - 1].texto) == null &&
              RegExp('[A-Za-z]{4}').hasMatch(tudo[i].texto.replaceAll(_cep, '')) &&
              !_temNumero(tudo[i].texto.replaceAll(_cep, ''))
      ].contains(true);
  if (!estruturado) return [for (final l in separarLista(texto)) Pedido(l)];

  var blocos = [
    for (final b in texto.split(RegExp(r'\n\s*\n'))) _ler(b)
  ].where((b) => b.isNotEmpty).toList();
  bool tem(List<_Linha> b, _Tipo t) => b.any((l) => l.tipo == t);
  // Linha em branco dentro do mesmo cliente: ela não separa entregas.
  if (blocos.any((b) =>
      tem(b, _Tipo.telefone) && !tem(b, _Tipo.rua) && !tem(b, _Tipo.local) && b.length <= 2)) {
    blocos = [tudo];
  }

  final pedidos = <Pedido>[];
  for (final b in blocos.expand(_separar)) {
    final p = _montar(b);
    if (p != null) {
      pedidos.add(p);
    } else if (pedidos.isNotEmpty) {
      // Sobra sem endereço: vira observação, para nada sumir calado.
      final u = pedidos.removeLast();
      pedidos.add(Pedido(u.endereco,
          cidade: u.cidade,
          observacao: _juntar([u.observacao, for (final l in b) l.texto])));
    }
  }
  return pedidos;
}

/// Divide um bloco com vários clientes sem linha em branco entre eles.
Iterable<List<_Linha>> _separar(List<_Linha> b) sync* {
  final fones = [
    for (var i = 0; i < b.length; i++)
      if (b[i].tipo == _Tipo.telefone && (i == 0 || b[i - 1].tipo != _Tipo.telefone)) i
  ];
  final ruas = [
    for (var i = 0; i < b.length; i++)
      if (b[i].tipo == _Tipo.rua && (_temNumero(b[i].texto) || _link.hasMatch(b[i].texto))) i
  ];
  final porFone = fones.isNotEmpty && (ruas.isEmpty || fones.first < ruas.first);
  final marcos = porFone ? fones : ruas;
  // Com um telefone só, uma segunda "rua" é ponto de referência.
  if (marcos.length < 2 || !porFone && fones.length == 1) {
    yield b;
    return;
  }
  // Quantas linhas (em geral, o nome) vêm antes do marco de cada cliente.
  final antes = marcos.first > 2 ? 1 : marcos.first;
  var inicio = 0;
  for (final m in marcos.skip(1)) {
    var corte = m;
    while (corte > m - antes && b[corte - 1].tipo == _Tipo.outro) {
      corte--;
    }
    yield b.sublist(inicio, corte);
    inicio = corte;
  }
  yield b.sublist(inicio);
}

Pedido? _montar(List<_Linha> b) {
  int achar(bool Function(_Linha) f) => b.indexWhere(f);
  var r = achar((l) => l.tipo == _Tipo.rua && _temNumero(l.texto));
  if (r < 0) r = achar((l) => l.tipo == _Tipo.rua);
  // Endereço sem "Rua": a linha logo acima do bairro, se não for o nome.
  if (r < 0) {
    final c = achar((l) => l.tipo == _Tipo.local);
    if (c > 1 && b[c - 1].tipo == _Tipo.outro) r = c - 1;
  }
  if (r < 0) r = achar((l) => l.tipo == _Tipo.outro && RegExp(r'[A-Za-zÀ-ú]{4,}.*,\s*\d{1,5}\b').hasMatch(l.texto));
  if (r < 0) r = achar((l) => _conjunto.hasMatch(_semAcento(l.texto)));

  final usadas = <int>{if (r >= 0) r};
  for (var i = 0; i < b.length; i++) {
    if (b[i].tipo == _Tipo.local) usadas.add(i);
  }
  // "Bairro, Cidade" sem CEP, logo abaixo da rua.
  if (r >= 0 && usadas.length == 1 && r + 1 < b.length) {
    final l = b[r + 1];
    if (l.tipo == _Tipo.outro &&
        RegExp(r'^[^\d,]{3,},[^\d,]{3,}$').hasMatch(l.texto) &&
        !_conjunto.hasMatch(_semAcento(l.texto))) {
      usadas.add(r + 1);
    }
  }
  if (usadas.isEmpty) return null;
  final locais = usadas.where((i) => i != r).toList()..sort();

  final partes = <String>[];
  final ceps = <String>[];
  for (final i in [if (r >= 0) r, ...locais]) {
    var t = b[i].texto;
    if (_link.hasMatch(t)) {
      partes.add(t);
      continue;
    }
    for (final m in _cep.allMatches(t)) {
      ceps.add(RegExp(r'\d{5}-?\d{3}').firstMatch(m[0]!)![0]!);
    }
    t = t.replaceAll(_cep, ' ');
    // Dedo que escorregou: "maua6" é "maua".
    t = t.replaceAllMapped(RegExp(r'([a-zà-ú]{3,})\d\b'), (m) => m[1]!);
    partes.addAll(
        t.split(',').map((x) => x.replaceAll(RegExp(r'\s+'), ' ').trim()).where((x) => x.isNotEmpty));
  }
  final doLocal = locais.isEmpty
      ? <String>[]
      : b[locais.last].texto.replaceAll(_cep, '').split(RegExp(r',|\s[-–/]\s')).map((x) => x.trim()).where((x) => x.length > 2).toList();
  return Pedido(
    [...partes, ...ceps.take(1)].join(', '),
    cidade: doLocal.length > 1 ? doLocal.last : null,
    observacao: _juntar([
      for (var i = 0; i < b.length; i++)
        if (!usadas.contains(i)) b[i].texto
    ]),
  );
}

String _juntar(List<String> l) {
  final vistos = <String>{};
  return l.where((x) => x.isNotEmpty && vistos.add(normalizar(x))).join(' · ');
}
