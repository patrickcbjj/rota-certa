import 'dart:math';

class Ponto {
  const Ponto(this.lat, this.lng);
  final double lat;
  final double lng;

  /// Distância em linha reta, em metros.
  double distancia(Ponto o) {
    const r = 6371000.0;
    double rad(double g) => g * pi / 180;
    final a = pow(sin(rad(o.lat - lat) / 2), 2) +
        cos(rad(lat)) * cos(rad(o.lat)) * pow(sin(rad(o.lng - lng) / 2), 2);
    return 2 * r * asin(min(1, sqrt(a)));
  }

  List<double> toJson() => [lat, lng];
  factory Ponto.fromJson(List<dynamic> j) =>
      Ponto((j[0] as num).toDouble(), (j[1] as num).toDouble());

  @override
  bool operator ==(Object other) =>
      other is Ponto && other.lat == lat && other.lng == lng;
  @override
  int get hashCode => Object.hash(lat, lng);
}

/// Um endereço encontrado, ainda fora da rota.
class Lugar {
  const Lugar(this.titulo, this.detalhe, this.ponto,
      {this.aproximado = false, this.homonima = false});
  final String titulo;
  final String detalhe;
  final Ponto ponto;

  /// O número digitado não foi encontrado: o ponto é o da rua ou do bairro.
  final bool aproximado;

  /// Existe outra rua com o mesmo nome: vale conferir o bairro.
  final bool homonima;

  String? get aviso => homonima
      ? 'Há outra rua com este nome, confira o bairro'
      : aproximado
          ? 'Número não encontrado, ponto aproximado'
          : null;

  Lugar copyWith({String? detalhe, bool? homonima}) =>
      Lugar(titulo, detalhe ?? this.detalhe, ponto,
          aproximado: aproximado, homonima: homonima ?? this.homonima);

  Map<String, dynamic> toJson() =>
      {'t': titulo, 'd': detalhe, 'p': ponto.toJson(), 'a': aproximado, 'h': homonima};
  factory Lugar.fromJson(Map<String, dynamic> j) =>
      Lugar(j['t'], j['d'], Ponto.fromJson(j['p']),
          aproximado: j['a'] ?? false, homonima: j['h'] ?? false);
}

enum Situacao { pendente, entregue, falhou }

class Parada {
  const Parada({
    required this.id,
    required this.lugar,
    this.observacao = '',
    this.situacao = Situacao.pendente,
  });
  final String id;
  final Lugar lugar;
  final String observacao;
  final Situacao situacao;

  bool get pendente => situacao == Situacao.pendente;

  Parada copyWith({Lugar? lugar, String? observacao, Situacao? situacao}) =>
      Parada(
        id: id,
        lugar: lugar ?? this.lugar,
        observacao: observacao ?? this.observacao,
        situacao: situacao ?? this.situacao,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'l': lugar.toJson(),
        'o': observacao,
        's': situacao.name,
      };
  factory Parada.fromJson(Map<String, dynamic> j) => Parada(
        id: j['id'],
        lugar: Lugar.fromJson(j['l']),
        observacao: j['o'] ?? '',
        situacao: Situacao.values.byName(j['s'] ?? 'pendente'),
      );
}
