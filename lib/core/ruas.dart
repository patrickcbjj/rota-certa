import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

const agente = {'User-Agent': 'RotaCerta/1.0 (Android)'};

class Matriz {
  const Matriz(this.segundos, this.metros);
  final List<List<double>> segundos;
  final List<List<double>> metros;

  /// Estimativa sem internet: linha reta com folga para as curvas das ruas.
  factory Matriz.estimada(List<Ponto> p) {
    final m = [
      for (final a in p) [for (final b in p) a.distancia(b) * 1.35]
    ];
    return Matriz([
      for (final l in m) [for (final x in l) x / 7.5]
    ], m);
  }
}

/// Distâncias e traçado pelas ruas de verdade (OSRM), sem chave de API.
///
/// São servidores comunitários, com limite de 1 consulta por segundo. Para
/// publicar o app para muita gente, coloque um OSRM próprio em [servidores].
class Ruas {
  static const servidores = [
    'https://routing.openstreetmap.de/routed-car',
    'https://router.project-osrm.org',
  ];
  static const _bloco = 50;

  final _cliente = http.Client();
  Future<void> _fila = Future.value();

  Future<Map<String, dynamic>> _pedir(String caminho) async {
    Object? erro;
    for (final s in servidores) {
      final vez = _fila;
      _fila = vez.then((_) => Future.delayed(const Duration(seconds: 1)));
      await vez;
      try {
        final r = await _cliente
            .get(Uri.parse('$s$caminho'), headers: agente)
            .timeout(const Duration(seconds: 12));
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
        if (r.statusCode == 200 && j['code'] == 'Ok') return j;
        erro = 'HTTP ${r.statusCode} ${j['code']}';
      } catch (e) {
        erro = e;
      }
    }
    throw Exception('Servidor de ruas indisponível: $erro');
  }

  static String _coord(Iterable<Ponto> p) => p
      .map((e) => '${e.lng.toStringAsFixed(6)},${e.lat.toStringAsFixed(6)}')
      .join(';');

  Future<Matriz> matriz(List<Ponto> p) async {
    final base = Matriz.estimada(p);
    final n = p.length;
    void preencher(Map<String, dynamic> j, List<int> de, List<int> para) {
      for (var a = 0; a < de.length; a++) {
        for (var b = 0; b < para.length; b++) {
          final s = j['durations'][a][b];
          final m = j['distances'][a][b];
          // Sem caminho por rua: mantém a estimativa, com peso alto.
          base.segundos[de[a]][para[b]] =
              s == null ? base.segundos[de[a]][para[b]] * 4 : (s as num).toDouble();
          if (m != null) base.metros[de[a]][para[b]] = (m as num).toDouble();
        }
      }
    }

    if (n <= _bloco * 2) {
      final t = [for (var i = 0; i < n; i++) i];
      preencher(
          await _pedir(
              '/table/v1/driving/${_coord(p)}?annotations=duration,distance'),
          t,
          t);
      return base;
    }
    final blocos = [
      for (var i = 0; i < n; i += _bloco)
        [for (var k = i; k < i + _bloco && k < n; k++) k]
    ];
    for (final de in blocos) {
      for (final para in blocos) {
        final j = await _pedir(
            '/table/v1/driving/${_coord([...de, ...para].map((i) => p[i]))}'
            '?annotations=duration,distance'
            '&sources=${[for (var i = 0; i < de.length; i++) i].join(';')}'
            '&destinations=${[for (var i = 0; i < para.length; i++) i + de.length].join(';')}');
        preencher(j, de, para);
      }
    }
    return base;
  }

  /// Linha do percurso, em [lng, lat] como o mapa espera.
  Future<List<List<double>>> tracado(List<Ponto> p) async {
    final linha = <List<double>>[];
    for (var i = 0; i < p.length - 1; i += 89) {
      final parte = p.sublist(i, i + 90 > p.length ? p.length : i + 90);
      final j = await _pedir('/route/v1/driving/${_coord(parte)}'
          '?overview=full&geometries=geojson&continue_straight=false');
      for (final c in j['routes'][0]['geometry']['coordinates'] as List) {
        linha.add([(c[0] as num).toDouble(), (c[1] as num).toDouble()]);
      }
    }
    return linha;
  }
}
