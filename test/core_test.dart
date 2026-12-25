import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rotacerta/core/busca.dart';
import 'package:rotacerta/core/models.dart';
import 'package:rotacerta/core/otimizador.dart';

List<List<double>> matriz(int n, int semente, {bool assimetrica = true}) {
  final r = Random(semente);
  final p = [for (var i = 0; i < n; i++) (r.nextDouble() * 100, r.nextDouble() * 100)];
  return [
    for (final a in p)
      [
        for (final b in p)
          sqrt(pow(a.$1 - b.$1, 2) + pow(a.$2 - b.$2, 2)) *
              (assimetrica ? 1 + r.nextDouble() * .4 : 1)
      ]
  ];
}

double forcaBruta(List<List<double>> c, bool voltar) {
  var melhor = double.infinity;
  void ir(List<int> o, Set<int> f) {
    if (f.isEmpty) melhor = min(melhor, custoTotal(o, c, voltar));
    for (final x in f) {
      ir([...o, x], {...f}..remove(x));
    }
  }

  ir([], {for (var i = 1; i < c.length; i++) i});
  return melhor;
}

void main() {
  test('poucas paradas: a melhor ordem possível', () {
    for (var s = 0; s < 8; s++) {
      for (final v in [true, false]) {
        final c = matriz(8, s);
        expect(custoTotal(otimizar(c, voltar: v), c, v), closeTo(forcaBruta(c, v), 1e-6));
      }
    }
  });

  test('linha reta embaralhada não vai e volta', () {
    final pos = [0, for (var i = 1; i <= 40; i++) i]..sublist(1);
    final x = [0, ...(pos.sublist(1)..shuffle(Random(3)))];
    final c = [for (final a in x) [for (final b in x) (a - b).abs().toDouble()]];
    expect(custoTotal(otimizar(c), c, false), 40);
  });

  test('visita todas uma vez e respeita o tempo', () {
    for (final n in [13, 60, 150]) {
      final c = matriz(n, n);
      final t = Stopwatch()..start();
      final o = otimizar(c);
      expect(o.toSet(), {for (var i = 1; i < n; i++) i});
      expect(o.length, n - 1);
      expect(t.elapsedMilliseconds, lessThan(3000));
    }
  });

  test('círculo: volta completa sem cruzar', () {
    const n = 50;
    final ang = [for (var i = 0; i < n; i++) i * 2 * pi / n];
    final emb = [0.0, ...(ang.sublist(1)..shuffle(Random(1)))];
    final c = [for (final a in emb) [for (final b in emb) 2 * sin((a - b).abs() / 2)]];
    expect(custoTotal(otimizar(c, voltar: true), c, true), closeTo(n * 2 * sin(pi / n), 1e-6));
  });

  test('número da casa', () {
    expect(numeroDaCasa('Rua das Flores, 120'), '120');
    expect(numeroDaCasa('Avenida Paulista 1578 São Paulo'), '1578');
    expect(numeroDaCasa('Rua A nº 45, apto 302'), '45');
    expect(numeroDaCasa('Rua 7 de Setembro'), null);
    expect(numeroDaCasa('Avenida 7 de Setembro, 33'), '33');
    expect(numeroDaCasa('Rua das Flores apto 302'), null);
    expect(numeroDaCasa('Rua das Flores 01310-100'), null);
  });

  test('lista colada', () {
    expect(
      separarLista('1. Rua A, 10\n2) Rua B, 20\n\n- Rua C, 30\n• 01310-100\nok\n25 de Março, 500'),
      ['Rua A, 10', 'Rua B, 20', 'Rua C, 30', '01310-100', '25 de Março, 500'],
    );
  });

  test('links de mapa', () {
    const p = Ponto(-23.5614, -46.6559);
    for (final u in [
      'https://www.google.com/maps/place/MASP/@-23.5,-46.6,17z/data=!3m1!8m2!3d-23.5614!4d-46.6559',
      'https://maps.google.com/?q=-23.5614,-46.6559',
      'https://www.google.com/maps/search/-23.5614,+-46.6559?entry=tts',
      'https://waze.com/ul?ll=-23.5614%2C-46.6559&navigate=yes',
      'geo:-23.5614,-46.6559?z=17',
      'geo:0.0,0.0?q=-23.5614,-46.6559(Casa)',
    ]) {
      expect(pontoDoLink(u), p, reason: u);
    }
    expect(pontoDoLink('https://maps.app.goo.gl/abc'), null);
  });

  group('ruas homônimas', () {
    const google = Lugar('Rua Chile, 22', 'Plataforma, Salvador, Bahia', Ponto(-12.9001, -38.4869));
    const centro = Lugar('Rua Chile', 'Centro Histórico, Salvador, Bahia', Ponto(-12.9765, -38.5141));
    const perto = Lugar('Rua Chile', 'Plataforma, Salvador, Bahia', Ponto(-12.8988, -38.4830));

    test('avisa e põe na frente a que não diverge', () {
      final r = conferir('Rua Chile, 22, Salvador', [google], [centro, perto], divergentes: {google});
      expect(r.first.ponto, centro.ponto);
      expect(r.first.homonima && r[1].homonima, true);
    });
    test('bairro digitado resolve', () {
      final r = conferir('Rua Chile, 22, Plataforma, Salvador', [google], [centro, perto]);
      expect(r.first, google);
      expect(r.first.homonima, false);
    });
    test('avenida longa não é homônima', () {
      const a = Lugar('Avenida Oceânica, 2400', 'Ondina, Salvador, Bahia', Ponto(-13.0095, -38.509));
      const b = Lugar('Avenida Oceânica', 'Rio Vermelho, Salvador, Bahia', Ponto(-13.012, -38.489));
      expect(conferir('Avenida Oceânica, 2400', [a], [b]), [a, b]);
    });
    test('sem Google usa o mapa aberto', () => expect(conferir('x', [], [centro]), [centro]));
  });
}
