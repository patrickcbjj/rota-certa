import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'busca.dart';
import 'models.dart';
import 'nativo.dart';
import 'otimizador.dart';
import 'ruas.dart';

class Trecho {
  const Trecho(this.segundos, this.metros);
  final double segundos;
  final double metros;
}

/// Estado do app: a rota do dia e tudo que a tela mostra.
class Rota extends ChangeNotifier {
  Rota(this._prefs) {
    _carregar();
  }

  final SharedPreferences _prefs;
  final busca = Busca();
  final _ruas = Ruas();

  /// Nulo quando a partida é a localização atual.
  Lugar? partida;

  /// Onde a rota começou de fato; é para lá que "voltar ao início" aponta.
  Ponto? _inicio;
  List<Parada> paradas = [];
  bool voltar = false;
  bool moto = true;
  String navegador = 'maps';
  bool bolhaExplicada = false;

  /// O entregador arrastou a lista: a ordem dele vale até pedir para reorganizar.
  bool ordemManual = false;

  Ponto? aqui;
  bool semLocalizacao = false;
  bool calculando = false;

  /// Tempos e distâncias em linha reta, porque o servidor de ruas não respondeu.
  bool estimado = false;
  Map<String, Trecho> trechos = {};
  List<List<double>> linha = [];
  int _versao = 0;
  StreamSubscription<Position>? _gps;

  List<Parada> get pendentes => [for (final p in paradas) if (p.pendente) p];
  List<Parada> get resolvidas => [for (final p in paradas) if (!p.pendente) p];
  double get segundos => trechos.values.fold(0, (a, t) => a + t.segundos);
  double get metros => trechos.values.fold(0, (a, t) => a + t.metros);

  /// Referência para buscar endereços por perto.
  Ponto? get perto => aqui ?? partida?.ponto ?? paradas.lastOrNull?.lugar.ponto;

  /// De onde sai o próximo trecho: a partida ou, com a rota em curso, o GPS.
  Ponto? get origem => resolvidas.isEmpty
      ? partida?.ponto ?? aqui
      : aqui ?? resolvidas.last.lugar.ponto;

  // ---- Localização ----

  Future<void> localizar({bool pedir = true}) async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied && pedir) {
        p = await Geolocator.requestPermission();
      }
      semLocalizacao = p == LocationPermission.denied ||
          p == LocationPermission.deniedForever ||
          !await Geolocator.isLocationServiceEnabled();
      if (semLocalizacao) {
        notifyListeners();
        return;
      }
      final ultima = await Geolocator.getLastKnownPosition();
      if (ultima != null &&
          DateTime.now().difference(ultima.timestamp).inMinutes < 5) {
        _moveu(ultima);
      }
      await _gps?.cancel();
      _gps = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 10),
      ).listen(_moveu, onError: (_) {
        semLocalizacao = true;
        notifyListeners();
      });
    } catch (_) {
      semLocalizacao = true;
      notifyListeners();
    }
  }

  void pausarGps() {
    _gps?.cancel();
    _gps = null;
  }

  void _moveu(Position p) {
    final antes = origem;
    aqui = Ponto(p.latitude, p.longitude);
    semLocalizacao = false;
    // A rota esperava a primeira localização para ser calculada.
    if (antes == null && pendentes.isNotEmpty) {
      recalcular();
    } else {
      notifyListeners();
    }
  }

  // ---- Edição da rota ----

  void adicionar(Lugar l, {String observacao = ''}) =>
      adicionarVarios([(l, observacao)]);

  void adicionarVarios(List<(Lugar, String)> novos) {
    var i = 0;
    for (final (l, obs) in novos) {
      final p = Parada(
        id: '${DateTime.now().microsecondsSinceEpoch}-${i++}',
        lugar: l,
        observacao: obs,
      );
      final o = origem;
      if (ordemManual && o != null) {
        paradas = _encaixar(p, o);
      } else {
        paradas = [...paradas, p];
      }
    }
    recalcular();
  }

  /// Com ordem manual, a parada nova entra onde o desvio é menor.
  List<Parada> _encaixar(Parada nova, Ponto o) {
    final fila = pendentes;
    var melhor = double.infinity;
    var onde = fila.length;
    for (var i = 0; i <= fila.length; i++) {
      final a = i == 0 ? o : fila[i - 1].lugar.ponto;
      final b = i == fila.length ? null : fila[i].lugar.ponto;
      final n = nova.lugar.ponto;
      final desvio =
          a.distancia(n) + (b == null ? 0 : n.distancia(b) - a.distancia(b));
      if (desvio < melhor) {
        melhor = desvio;
        onde = i;
      }
    }
    return [...resolvidas, ...fila..insert(onde, nova)];
  }

  void _trocar(String id, Parada Function(Parada) f) =>
      paradas = [for (final p in paradas) p.id == id ? f(p) : p];

  void remover(String id) {
    paradas = [for (final p in paradas) if (p.id != id) p];
    recalcular();
  }

  void anotar(String id, String texto) {
    _trocar(id, (p) => p.copyWith(observacao: texto.trim()));
    _mudou();
  }

  void moverPonto(String id, Lugar l) {
    _trocar(id, (p) => p.copyWith(lugar: l));
    recalcular();
  }

  void marcar(String id, Situacao s) {
    final p = paradas.firstWhere((p) => p.id == id).copyWith(situacao: s);
    final outras = [for (final x in paradas) if (x.id != id) x];
    final feitas = [for (final x in outras) if (!x.pendente) x];
    final faltam = [for (final x in outras) if (x.pendente) x];
    final eraPrimeira = pendentes.firstOrNull?.id == id;
    paradas = [...feitas, p, ...faltam];
    if (s != Situacao.pendente && eraPrimeira) {
      // A ordem do resto não muda: nada de surpresa no meio da rota.
      trechos = {...trechos}..remove(id);
      _mudou();
    } else {
      recalcular();
    }
  }

  void arrastar(int de, int para) {
    final fila = pendentes;
    fila.insert(para, fila.removeAt(de));
    paradas = [...resolvidas, ...fila];
    ordemManual = true;
    recalcular();
  }

  void reorganizar() {
    ordemManual = false;
    recalcular();
  }

  void definirPartida(Lugar? l) {
    partida = l;
    _inicio = null;
    recalcular();
  }

  void definirVoltar(bool v) {
    voltar = v;
    recalcular();
  }

  void preferencias({bool? moto, String? navegador, bool? bolhaExplicada}) {
    this.moto = moto ?? this.moto;
    this.navegador = navegador ?? this.navegador;
    this.bolhaExplicada = bolhaExplicada ?? this.bolhaExplicada;
    _mudou();
  }

  void novaRota() {
    paradas = [];
    _inicio = null;
    ordemManual = false;
    recalcular();
  }

  // ---- Cálculo ----

  /// Ordena na hora com a estimativa e refina com as ruas de verdade.
  Future<void> recalcular() async {
    final versao = ++_versao;
    final o = origem;
    final fila = pendentes;
    if (o == null || fila.isEmpty) {
      trechos = {};
      linha = [];
      calculando = false;
      _mudou();
      return;
    }
    if (resolvidas.isEmpty) _inicio = o;
    final fim = voltar ? (partida?.ponto ?? _inicio ?? o) : null;
    final pontos = [o, for (final p in fila) p.lugar.ponto, ?fim];
    calculando = true;
    if (!await _aplicar(versao, fila, Matriz.estimada(pontos), fim)) return;

    // Espera o entregador terminar de inserir antes de consultar a internet.
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (versao != _versao) return;
    try {
      final m = await _ruas.matriz(pontos);
      if (versao != _versao) return;
      if (!await _aplicar(versao, fila, m, fim)) return;
      estimado = false;
      final l = await _ruas
          .tracado([o, for (final p in pendentes) p.lugar.ponto, ?fim]);
      if (versao != _versao) return;
      linha = l;
    } catch (e) {
      if (versao != _versao) return;
      debugPrint('Rota estimada: $e');
      estimado = true;
    }
    calculando = false;
    _mudou();
  }

  Future<bool> _aplicar(
      int versao, List<Parada> fila, Matriz m, Ponto? fim) async {
    final n = fila.length;
    // Na coluna 0 vai o custo de encerrar a rota no ponto final.
    final custo = [
      for (var i = 0; i <= n; i++)
        [
          fim == null ? 0.0 : m.segundos[i][n + 1],
          for (var j = 1; j <= n; j++) m.segundos[i][j]
        ]
    ];
    final volta = fim != null;
    final ordem = ordemManual
        ? [for (var i = 1; i <= n; i++) i]
        : await _calcular(custo, volta);
    if (versao != _versao) return false;
    var de = 0;
    final t = <String, Trecho>{};
    for (final i in ordem) {
      t[fila[i - 1].id] = Trecho(m.segundos[de][i], m.metros[de][i]);
      de = i;
    }
    if (volta) t['fim'] = Trecho(m.segundos[de][n + 1], m.metros[de][n + 1]);
    trechos = t;
    // Relê as paradas: a observação pode ter mudado durante o cálculo.
    final atuais = {for (final p in paradas) p.id: p};
    paradas = [
      ...resolvidas,
      for (final i in ordem) atuais[fila[i - 1].id]!,
    ];
    linha = [
      for (final p in [origem!, for (final p in pendentes) p.lugar.ponto, ?fim])
        [p.lng, p.lat]
    ];
    _mudou();
    return true;
  }

  static Future<List<int>> _calcular(List<List<double>> custo, bool voltar) =>
      Isolate.run(() => otimizar(custo, voltar: voltar));

  // ---- Navegação ----

  String _filaJson([List<Parada>? itens]) => jsonEncode({
        'app': navegador,
        'moto': moto,
        'feitas': resolvidas.length,
        'itens': [
          for (final p in itens ?? pendentes)
            {
              'id': p.id,
              'titulo': p.lugar.titulo,
              'detalhe': p.lugar.detalhe,
              'obs': p.observacao,
              'lat': p.lugar.ponto.lat,
              'lng': p.lugar.ponto.lng,
            }
        ],
      });

  /// Navega para [id] (ou a próxima parada). Escolher outra a põe na frente.
  Future<bool> navegar([String? id]) async {
    final fila = pendentes;
    final i = id == null ? 0 : fila.indexWhere((p) => p.id == id);
    if (fila.isEmpty || i < 0) return false;
    if (i > 0) {
      fila.insert(0, fila.removeAt(i));
      paradas = [...resolvidas, ...fila];
      ordemManual = true;
      recalcular();
    }
    return Nativo.navegar(_filaJson(fila));
  }

  /// Traz para a lista o que foi marcado na bolha.
  Future<void> sincronizar() async {
    final m = await Nativo.marcadas();
    for (final e in m.entries) {
      if (paradas.any((p) => p.id == e.key && p.pendente)) {
        marcar(e.key as String, Situacao.values.byName(e.value as String));
      }
    }
  }

  // ---- Gravação ----

  void _mudou() {
    _prefs.setString(
        'rota',
        jsonEncode({
          'partida': partida?.toJson(),
          'inicio': _inicio?.toJson(),
          'paradas': [for (final p in paradas) p.toJson()],
          'voltar': voltar,
          'moto': moto,
          'navegador': navegador,
          'manual': ordemManual,
          'bolha': bolhaExplicada,
        }));
    Nativo.atualizarFila(_filaJson()).ignore();
    notifyListeners();
  }

  void _carregar() {
    final s = _prefs.getString('rota');
    if (s == null) return;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      partida = j['partida'] == null ? null : Lugar.fromJson(j['partida']);
      _inicio = j['inicio'] == null ? null : Ponto.fromJson(j['inicio']);
      paradas = [for (final p in j['paradas']) Parada.fromJson(p)];
      voltar = j['voltar'] ?? false;
      moto = j['moto'] ?? true;
      navegador = j['navegador'] ?? 'maps';
      ordemManual = j['manual'] ?? false;
      bolhaExplicada = j['bolha'] ?? false;
    } catch (e) {
      debugPrint('Rota gravada ilegível: $e');
    }
  }
}

String formatarTempo(double s) {
  final m = (s / 60).round();
  if (m < 1) return '1 min';
  return m < 60 ? '$m min' : '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}';
}

String formatarDistancia(double m) => m < 1000
    ? '${(m / 10).round() * 10} m'
    : '${(m / 1000).toStringAsFixed(m < 100000 ? 1 : 0).replaceAll('.', ',')} km';
