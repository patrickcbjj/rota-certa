import 'package:flutter/services.dart';

import 'models.dart';

/// Ponte com o código Kotlin (MainActivity e BolhaService).
class Nativo {
  static const _canal = MethodChannel('rotacerta');

  static void escutar(Future<void> Function(String metodo, dynamic dado) f) =>
      _canal.setMethodCallHandler((c) => f(c.method, c.arguments));

  static Future<List<Map<dynamic, dynamic>>> enderecos(
          String texto, Ponto? perto) async =>
      (await _canal.invokeListMethod<Map<dynamic, dynamic>>('enderecos',
          {'texto': texto, 'lat': perto?.lat, 'lng': perto?.lng})) ??
      [];

  static Future<Map<dynamic, dynamic>?> enderecoDe(Ponto p) =>
      _canal.invokeMapMethod('enderecoDe', {'lat': p.lat, 'lng': p.lng});

  static Future<String?> ouvir() => _canal.invokeMethod('ouvir');

  /// {'maps': bool, 'waze': bool, 'bolha': bool}
  static Future<Map<dynamic, dynamic>> recursos() async =>
      (await _canal.invokeMapMethod('recursos')) ?? {};

  static Future<void> pedirBolha() => _canal.invokeMethod('pedirBolha');

  /// Abre a navegação na primeira parada da fila e entrega a fila à bolha.
  static Future<bool> navegar(String filaJson) async =>
      await _canal.invokeMethod<bool>('navegar', filaJson) ?? false;

  static Future<void> atualizarFila(String filaJson) =>
      _canal.invokeMethod('atualizarFila', filaJson);

  /// O que foi marcado na bolha com o app fechado: {id: situação}.
  static Future<Map<dynamic, dynamic>> marcadas() async =>
      (await _canal.invokeMapMethod('marcadas')) ?? {};

  /// {'nome': '1.1.0', 'codigo': 2, 'abi': 'arm64-v8a'}
  static Future<Map<dynamic, dynamic>> versao() async =>
      (await _canal.invokeMapMethod('versao'))!;

  static Future<String> arquivoAtualizacao() async =>
      (await _canal.invokeMethod<String>('arquivoAtualizacao'))!;

  /// Confere o arquivo e abre o instalador: 'ok', 'permissao' ou 'corrompido'.
  static Future<String> instalar(String arquivo, String sha256) async =>
      (await _canal.invokeMethod<String>(
          'instalar', {'arquivo': arquivo, 'sha256': sha256}))!;

  static Future<String?> compartilhado() =>
      _canal.invokeMethod('compartilhado');
}
