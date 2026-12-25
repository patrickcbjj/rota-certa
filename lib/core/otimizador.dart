import 'dart:math';

/// Ordena as paradas pelo menor custo total.
///
/// [custo] é uma matriz (pode ser assimétrica: ruas de mão única). O índice 0
/// é a partida. Com [voltar], o percurso termina de volta na partida.
/// Devolve os índices das paradas (1..n-1) na ordem de visita.
List<int> otimizar(
  List<List<double>> custo, {
  bool voltar = false,
  Duration limite = const Duration(milliseconds: 700),
  int semente = 7,
}) {
  final n = custo.length;
  if (n <= 2) return [for (var i = 1; i < n; i++) i];
  if (n <= 12) return _exato(custo, voltar);

  final relogio = Stopwatch()..start();
  final sorte = Random(semente);
  var atual = _melhorar(_vizinhoMaisProximo(custo), custo, voltar);
  var valorAtual = custoTotal(atual, custo, voltar);
  var melhor = atual;
  var melhorValor = valorAtual;
  var parado = 0;

  // Busca local iterada: embaralha um trecho, melhora de novo e fica com o
  // resultado se ele não piorar.
  while (relogio.elapsed < limite && parado < 3000) {
    final tentativa = _melhorar(_perturbar(atual, sorte), custo, voltar);
    final valor = custoTotal(tentativa, custo, voltar);
    if (valor <= valorAtual) {
      atual = tentativa;
      valorAtual = valor;
    }
    if (valor < melhorValor - 1e-6) {
      melhor = tentativa;
      melhorValor = valor;
      parado = 0;
    } else {
      parado++;
    }
  }
  return melhor;
}

double custoTotal(List<int> ordem, List<List<double>> c, bool voltar) {
  var total = 0.0;
  var de = 0;
  for (final para in ordem) {
    total += c[de][para];
    de = para;
  }
  return voltar ? total + c[de][0] : total;
}

/// Held-Karp: garante a melhor ordem possível para poucas paradas.
List<int> _exato(List<List<double>> c, bool voltar) {
  final m = c.length - 1;
  final cheio = (1 << m) - 1;
  final v = List.generate(1 << m, (_) => List.filled(m, double.infinity));
  final pai = List.generate(1 << m, (_) => List.filled(m, -1));
  for (var i = 0; i < m; i++) {
    v[1 << i][i] = c[0][i + 1];
  }
  for (var s = 1; s <= cheio; s++) {
    for (var i = 0; i < m; i++) {
      final base = v[s][i];
      if (base == double.infinity) continue;
      for (var j = 0; j < m; j++) {
        if (s & (1 << j) != 0) continue;
        final t = s | (1 << j);
        final novo = base + c[i + 1][j + 1];
        if (novo < v[t][j]) {
          v[t][j] = novo;
          pai[t][j] = i;
        }
      }
    }
  }
  var fim = 0;
  var melhor = double.infinity;
  for (var i = 0; i < m; i++) {
    final x = v[cheio][i] + (voltar ? c[i + 1][0] : 0);
    if (x < melhor) {
      melhor = x;
      fim = i;
    }
  }
  final ordem = <int>[];
  var s = cheio;
  var i = fim;
  while (i >= 0) {
    ordem.add(i + 1);
    final p = pai[s][i];
    s ^= 1 << i;
    i = p;
  }
  return ordem.reversed.toList();
}

List<int> _vizinhoMaisProximo(List<List<double>> c) {
  final faltam = {for (var i = 1; i < c.length; i++) i};
  final ordem = <int>[];
  var de = 0;
  while (faltam.isNotEmpty) {
    de = faltam.reduce((a, b) => c[de][a] <= c[de][b] ? a : b);
    faltam.remove(de);
    ordem.add(de);
  }
  return ordem;
}

/// Troca dois trechos vizinhos de lugar, sem inverter o sentido deles.
List<int> _perturbar(List<int> o, Random r) {
  final n = o.length;
  final cortes = {r.nextInt(n + 1)};
  while (cortes.length < 3) {
    cortes.add(((cortes.first + r.nextInt(41) - 20) % (n + 1)));
  }
  final k = cortes.toList()..sort();
  return [
    ...o.sublist(0, k[0]),
    ...o.sublist(k[1], k[2]),
    ...o.sublist(k[0], k[1]),
    ...o.sublist(k[2]),
  ];
}

/// Busca local: 2-opt (inverte trechos) e Or-opt (move blocos de 1 a 3).
List<int> _melhorar(List<int> inicio, List<List<double>> c, bool voltar) {
  final o = [0, ...inicio];
  final n = o.length;
  // Custo de sair da posição i para a i; -1 é "fim do percurso".
  double d(int a, int b) => b < 0 ? (voltar ? c[a][0] : 0) : c[a][b];
  int no(int i) => i < n ? o[i] : -1;

  var mudou = true;
  while (mudou) {
    mudou = false;
    for (var i = 1; i < n - 1; i++) {
      var ida = 0.0;
      var volta = 0.0;
      for (var j = i + 1; j < n; j++) {
        ida += c[o[j - 1]][o[j]];
        volta += c[o[j]][o[j - 1]];
        final antes = c[o[i - 1]][o[i]] + ida + d(o[j], no(j + 1));
        final depois = c[o[i - 1]][o[j]] + volta + d(o[i], no(j + 1));
        if (depois < antes - 1e-6) {
          o.setRange(i, j + 1, o.sublist(i, j + 1).reversed.toList());
          mudou = true;
          ida = 0;
          volta = 0;
          for (var k = i + 1; k <= j; k++) {
            ida += c[o[k - 1]][o[k]];
            volta += c[o[k]][o[k - 1]];
          }
        }
      }
    }
    for (var tam = 1; tam <= 3; tam++) {
      for (var i = 1; i + tam <= n; i++) {
        final a = o[i];
        final b = o[i + tam - 1];
        final depois = no(i + tam);
        final ganho = c[o[i - 1]][a] + d(b, depois) - d(o[i - 1], depois);
        if (ganho <= 1e-6) continue;
        var melhorPos = -1;
        var melhorCusto = ganho - 1e-6;
        for (var p = 0; p < n; p++) {
          if (p >= i - 1 && p < i + tam) continue;
          final prox = no(p + 1);
          final x = c[o[p]][a] + d(b, prox) - d(o[p], prox);
          if (x < melhorCusto) {
            melhorCusto = x;
            melhorPos = p;
          }
        }
        if (melhorPos >= 0) {
          final bloco = o.sublist(i, i + tam);
          o.removeRange(i, i + tam);
          o.insertAll(melhorPos < i ? melhorPos + 1 : melhorPos + 1 - tam, bloco);
          mudou = true;
        }
      }
    }
  }
  return o.sublist(1);
}
