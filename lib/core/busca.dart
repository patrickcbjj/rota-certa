import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'nativo.dart';
import 'ruas.dart' show agente;

final _cep = RegExp(r'\b(\d{5})-?(\d{3})\b');

/// Número da casa em um endereço brasileiro ("Rua X, 120", "Rua X 120").
/// Ignora CEP, data no nome da rua ("7 de Setembro") e complementos.
String? numeroDaCasa(String texto) {
  final t = texto.replaceAll(_cep, ' ');
  final virgula = RegExp(r'(?:,|\bn[º°o.]*)\s*(\d{1,5})(?![\d/])\b', caseSensitive: false)
      .firstMatch(t);
  if (virgula != null) return virgula[1];
  final solto = RegExp(
    r'(?<!\b(?:apto?|ap|casa|bloco|bl|lote|lt|quadra|qd|sala|br|ba|sp|km)[ .-]*)(?<=\D{3})\b(\d{1,5})\b(?!\s*(?:de|do|da)\b)',
    caseSensitive: false,
  ).firstMatch(t);
  return solto?[1];
}

/// Separa um texto colado (WhatsApp, planilha) em endereços, um por linha.
List<String> separarLista(String texto) => texto
    .split(RegExp(r'[\r\n;]+'))
    .map((l) => l
        .replaceFirst(RegExp(r'^\s*(?:[-*•–]+|\d{1,3}\s*[.)ºª-]\s)\s*'), '')
        .trim())
    .where((l) => l.length > 4 && RegExp(r'[A-Za-zÀ-ú]|\d{5}-?\d{3}').hasMatch(l))
    .toList();

/// Lê a coordenada de um link do Google Maps, do Waze ou de um "geo:".
Ponto? pontoDoLink(String url) {
  final u = Uri.decodeFull(url.replaceAll('%2C', ',').replaceAll('%2c', ','));
  const num = r'(-?\d{1,2}\.\d+),\s*\+?(-?\d{1,3}\.\d+)';
  for (final padrao in [
    r'!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)',
    '[?&](?:q|query|ll|destination|daddr)=(?:loc:)?$num',
    '/(?:search|place)/$num',
    '^geo:$num',
    '@$num',
  ]) {
    final m = RegExp(padrao).firstMatch(u);
    if (m == null) continue;
    final p = Ponto(double.parse(m[1]!), double.parse(m[2]!));
    if (p.lat != 0 || p.lng != 0) return p;
  }
  return null;
}

String normalizar(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const para = 'aaaaaeeeeiiiiooooouuuuc';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : para[i]);
  }
  return b
      .toString()
      .replaceAll(RegExp(r'\bav\b\.?'), 'avenida')
      .replaceAll(RegExp(r'\br\b\.'), 'rua')
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim();
}

String _rua(Lugar l) => normalizar(l.titulo.split(',').first);

/// Junta as fontes e procura ruas homônimas.
///
/// O Google às vezes devolve o nome de uma rua com o ponto de outra igual em
/// outro bairro ([divergentes]). Se o mapa aberto conhece a mesma rua longe
/// dali, as opções vão marcadas para o entregador conferir.
List<Lugar> conferir(String texto, List<Lugar> google, List<Lugar> aberto,
    {Set<Lugar> divergentes = const {}}) {
  if (google.isEmpty) return aberto;
  final g = google.first;
  final rua = _rua(g);
  final outras = <Lugar>[];
  for (final l in aberto) {
    if (_rua(l) == rua &&
        l.ponto.distancia(g.ponto) > 1500 &&
        l.ponto.distancia(g.ponto) < 60000 &&
        outras.every((o) => o.ponto.distancia(l.ponto) > 1500)) {
      outras.add(l);
    }
  }
  final resto = [
    ...google.skip(1),
    for (final l in aberto) if (!outras.contains(l)) l,
  ];
  final longa = RegExp(r'^(avenida|rodovia|estrada|via)\b').hasMatch(rua);
  final diverge = divergentes.contains(g);
  // Uma avenida longa aparece em vários trechos: não é homônima.
  if (outras.isEmpty || longa && !diverge) {
    return [...google, ...aberto];
  }

  // O bairro digitado resolve a dúvida.
  final t = ' ${normalizar(texto)} ';
  bool citada(Lugar l) {
    final bairros = l.detalhe.split(',').map(normalizar).toList();
    // Os dois últimos são cidade e estado, iguais em todas as opções.
    return bairros
        .take(bairros.length > 2 ? bairros.length - 2 : 0)
        .any((b) => b.length > 3 && t.contains(' $b '));
  }

  final opcoes = [g, ...outras];
  final certas = opcoes.where(citada).toList();
  if (certas.length == 1) {
    return [certas.single, for (final o in opcoes) if (o != certas.single) o, ...resto];
  }
  final ordem = diverge ? [...outras, g] : opcoes;
  return [for (final o in ordem) o.copyWith(homonima: true), ...resto];
}

class Busca {
  final _http = http.Client();

  /// Busca completa: endereços do Google (pelo próprio Android), com o mapa
  /// aberto como reforço. Emite resultados assim que cada fonte responde.
  Stream<List<Lugar>> procurar(String texto, Ponto? perto) {
    final saida = StreamController<List<Lugar>>();
    var google = <Lugar>[];
    var aberto = <Lugar>[];
    void emitir() {
      if (saida.isClosed) return;
      final juntos = <Lugar>[];
      for (final l in conferir(texto, google, aberto, divergentes: _divergentes)) {
        if (juntos.every((j) => j.ponto.distancia(l.ponto) > 25)) juntos.add(l);
      }
      // Com o número exato na mão, os pontos aproximados só atrapalham.
      final exatos = [
        for (final l in juntos) if (!l.aproximado || l.homonima) l
      ];
      saida.add((exatos.isEmpty ? juntos : exatos).take(8).toList());
    }

    () async {
      final completo = await _expandirCep(texto);
      await Future.wait([
        _google(completo, perto).then((r) {
          google = r;
          emitir();
        }, onError: (_) {}),
        _photon(completo, perto).then((r) {
          aberto = r;
          emitir();
        }, onError: (_) {}),
      ]);
      if (google.isEmpty && aberto.isEmpty) emitir();
      await saida.close();
    }();
    return saida.stream;
  }

  /// Resultados do Google cujo ponto caiu em bairro diferente do nome.
  final _divergentes = <Lugar>{};

  /// Melhor resultado para uma linha de lista ou um link compartilhado.
  Future<Lugar?> melhor(String texto, Ponto? perto) async =>
      (await opcoes(texto, perto)).firstOrNull;

  /// Opções para uma linha de lista, da mais provável para a menos.
  ///
  /// Com [cidade], só vale resultado dela: melhor dizer que não achou do que
  /// mandar o entregador para outro estado.
  Future<List<Lugar>> opcoes(String texto, Ponto? perto, {String? cidade}) async {
    final achados = _daCidade(await _opcoes(texto, perto), cidade);
    if (cidade == null) return achados;
    if (achados.any((l) => !l.aproximado)) return achados;
    // Bairro ou CEP errado atrapalha a busca: tenta só rua, número e cidade.
    final partes = texto.split(',').map((x) => x.trim()).toList();
    final n = partes.length > 1 && RegExp(r'^\D{0,3}\d').hasMatch(partes[1]) ? 2 : 1;
    final curto = _daCidade(
        await _opcoes([...partes.take(n), cidade].join(', '), perto), cidade);
    return curto.any((l) => !l.aproximado) || achados.isEmpty ? curto : achados;
  }

  List<Lugar> _daCidade(List<Lugar> l, String? cidade) {
    if (cidade == null) return l;
    final c = normalizar(cidade);
    return [
      for (final x in l)
        if (' ${normalizar(x.detalhe)} '.contains(' $c ')) x
    ];
  }

  Future<List<Lugar>> _opcoes(String texto, Ponto? perto) async {
    final link = RegExp(r'(?:https?://|geo:)\S+').firstMatch(texto)?[0];
    if (link != null) return [?await _doLink(link, texto, perto)];
    final completo = await _expandirCep(texto);
    final (g, p) = await (
      _google(completo, perto).catchError((_) => <Lugar>[]),
      _photon(completo, perto).catchError((_) => <Lugar>[]),
    ).wait;
    return conferir(completo, g, p, divergentes: _divergentes);
  }

  Future<Lugar?> _doLink(String link, String texto, Ponto? perto) async {
    var url = link;
    for (var i = 0; i < 6; i++) {
      final p = pontoDoLink(url);
      if (p != null) {
        final nome = RegExp(r'/place/([^/@]+)').firstMatch(url)?[1];
        final titulo = nome == null
            ? null
            : Uri.decodeComponent(nome.replaceAll('+', ' ')).split(',').first;
        final daqui = await lugarEm(p);
        return titulo == null || RegExp(r'^-?\d').hasMatch(titulo)
            ? daqui
            : Lugar(titulo, '${daqui.titulo}, ${daqui.detalhe}', p);
      }
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.isScheme('https') && !uri.isScheme('http')) break;
      final q = uri.queryParameters['q'] ?? uri.queryParameters['query'];
      if (q != null && q.isNotEmpty) return melhor(q, perto);
      final r = await _http
          .send(http.Request('GET', uri)..followRedirects = false)
          .timeout(const Duration(seconds: 10));
      await r.stream.drain<void>();
      final destino = r.headers['location'];
      if (destino == null) break;
      url = uri.resolve(destino).toString();
    }
    // O link não trouxe coordenada: tenta o nome no caminho ou no texto.
    final nome = RegExp(r'/place/([^/@?]+)').firstMatch(url)?[1];
    final resto = nome != null
        ? Uri.decodeComponent(nome.replaceAll('+', ' '))
        : texto.replaceAll(link, ' ').trim();
    return resto.length > 4 && !resto.contains('://') ? melhor(resto, perto) : null;
  }

  /// Endereço de um ponto tocado no mapa.
  Future<Lugar> lugarEm(Ponto p) async {
    try {
      final r = await Nativo.enderecoDe(p);
      if (r != null) {
        final l = _deAndroid(r, null);
        return Lugar(l.titulo, l.detalhe, p);
      }
    } catch (_) {}
    return Lugar('Ponto no mapa',
        '${p.lat.toStringAsFixed(5)}, ${p.lng.toStringAsFixed(5)}', p);
  }

  /// CEP sozinho não localiza bem: troca pelo nome da rua, bairro e cidade.
  Future<String> _expandirCep(String texto) async {
    final m = _cep.firstMatch(texto);
    if (m == null) return texto;
    final resto = texto.replaceAll(_cep, '').replaceAll(RegExp(r'\bcep:?', caseSensitive: false), '').trim();
    if (RegExp(r'[A-Za-zÀ-ú]{4,}').hasMatch(resto)) return texto;
    try {
      final r = await _http
          .get(Uri.parse('https://viacep.com.br/ws/${m[1]}${m[2]}/json/'),
              headers: agente)
          .timeout(const Duration(seconds: 5));
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j['erro'] != null) return texto;
      final numero = RegExp(r'\d{1,5}').firstMatch(resto)?[0];
      return [
        if (j['logradouro'] != '')
          numero == null ? j['logradouro'] : '${j['logradouro']}, $numero',
        if (j['bairro'] != '') j['bairro'],
        '${j['localidade']} - ${j['uf']}',
        '${m[1]}-${m[2]}',
      ].join(', ');
    } catch (_) {
      return texto;
    }
  }

  Future<List<Lugar>> _google(String texto, Ponto? perto) async {
    final numero = numeroDaCasa(texto);
    var r = await Nativo.enderecos(texto, perto);
    if (r.isEmpty && perto != null) r = await Nativo.enderecos(texto, null);
    return Future.wait([
      for (final e in r) _comBairroDoPonto(_deAndroid(e, numero), e['bairro'] as String?)
    ]);
  }

  /// Confere em que bairro o ponto cai e mostra esse, não o do nome.
  Future<Lugar> _comBairroDoPonto(Lugar l, String? bairro) async {
    try {
      final real = await Nativo.enderecoDe(l.ponto);
      final b = real?['bairro'] as String?;
      if (b == null || bairro == null || normalizar(b) == normalizar(bairro)) {
        return l;
      }
      final corrigido = l.copyWith(detalhe: l.detalhe.replaceFirst(bairro, b));
      _divergentes.add(corrigido);
      return corrigido;
    } catch (_) {
      return l;
    }
  }

  Lugar _deAndroid(Map<dynamic, dynamic> e, String? numero) {
    String? s(String k) {
      final v = (e[k] as String?)?.trim();
      return v == null || v.isEmpty ? null : v;
    }

    final rua = s('rua');
    // "860-1385" é a faixa da quadra, não o número da casa.
    final lido = s('numero');
    final n = lido != null && RegExp(r'^\d+\s*-\s*\d{2,}$').hasMatch(lido) ? null : lido;
    final nome = s('nome');
    final titulo = rua != null
        ? (n != null ? '$rua, $n' : rua)
        : nome ?? s('bairro') ?? s('cidade') ?? 'Endereço';
    final bairro = s('bairro');
    final cidade = s('cidade');
    final detalhe = [
      if (nome != null && nome != n && nome != rua && nome != titulo && !RegExp(r'^\d').hasMatch(nome)) nome,
      ?bairro,
      ?cidade,
      ?s('uf'),
    ].join(', ');
    return Lugar(
      titulo,
      detalhe,
      Ponto(e['lat'] as double, e['lng'] as double),
      aproximado: numero != null && n != numero,
    );
  }

  Future<List<Lugar>> _photon(String texto, Ponto? perto) async {
    final numero = numeroDaCasa(texto);
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': texto,
      'limit': '6',
      'bbox': '-74,-34,-34,6',
      if (perto != null) ...{'lat': '${perto.lat}', 'lon': '${perto.lng}'},
    });
    final r = await _http
        .get(uri, headers: agente)
        .timeout(const Duration(seconds: 7));
    if (r.statusCode != 200) return [];
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final lista = <Lugar>[];
    for (final f in j['features'] as List) {
      final p = f['properties'] as Map<String, dynamic>;
      if (p['countrycode'] != 'BR') continue;
      final c = f['geometry']['coordinates'] as List;
      final rua = p['street'] as String?;
      final n = p['housenumber'] as String?;
      final nome = p['name'] as String?;
      final endereco = rua == null ? null : (n == null ? rua : '$rua, $n');
      final titulo = nome ?? endereco;
      if (titulo == null) continue;
      lista.add(Lugar(
        titulo,
        <String>{
          if (nome != null) ?endereco,
          ?p['district'],
          ?p['city'],
          ?p['state'],
        }.join(', '),
        Ponto((c[1] as num).toDouble(), (c[0] as num).toDouble()),
        aproximado: numero != null && n != numero,
      ));
    }
    return lista;
  }
}
