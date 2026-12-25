import 'package:flutter_test/flutter_test.dart';
import 'package:rotacerta/core/lista.dart';

// Mesmo formato das listas dos estabelecimentos, com dados fictícios.
const lista = '''
ana souza
(75) 90000-0001
Travessa das Acácias, 200
Jardim das Flores, Cidade Exemplo (40000-111)
Condomínio Bela Vista
No fundo do mercado / Rua da farmácia

Bia Lima
(75) 90000-0002
Caminho Sete,
Vila Nova, Cidade Exemplo (40000-222)
Condomínio Sol Nascente, Casa 12
Ao lado da praça

Caio alves
(75) 90000-0003
Rua barao do norte6, 31
Lagoa azul , Cidade Exemplo
Casa
Padaria da esquina

Davi Reis
(75) 90000-0004
Rua das Palmeiras, 100
Centro, Cidade Exemplo (40000-333)
oficina modelo
oficina modelo
''';

void conferirLista(List<Pedido> p) {
  expect(p.map((x) => x.endereco), [
    'Travessa das Acácias, 200, Jardim das Flores, Cidade Exemplo, 40000-111',
    'Caminho Sete, Vila Nova, Cidade Exemplo, 40000-222',
    'Rua barao do norte, 31, Lagoa azul, Cidade Exemplo',
    'Rua das Palmeiras, 100, Centro, Cidade Exemplo, 40000-333',
  ]);
  expect(p.map((x) => x.cidade).toSet(), {'Cidade Exemplo'});
  expect(p[0].observacao,
      'ana souza · (75) 90000-0001 · Condomínio Bela Vista · No fundo do mercado / Rua da farmácia');
  expect(p[3].observacao, 'Davi Reis · (75) 90000-0004 · oficina modelo');
}

void main() {
  test('dados de clientes viram uma parada cada', () => conferirLista(lerLista(lista)));
  test('sem linha em branco entre clientes',
      () => conferirLista(lerLista(lista.replaceAll('\n\n', '\n'))));
  test('linha em branco entre todas as linhas',
      () => conferirLista(lerLista(lista.replaceAll('\n\n', '\n').replaceAll('\n', '\n\n'))));

  test('telefone depois do endereço', () {
    final p = lerLista('Ana\nRua A, 10\nCentro, Salvador\n75900000001\nBia\nRua B, 20\nCentro, Salvador\n75900000002');
    expect(p.map((x) => x.endereco), ['Rua A, 10, Centro, Salvador', 'Rua B, 20, Centro, Salvador']);
    expect(p.map((x) => x.observacao), ['Ana · 75900000001', 'Bia · 75900000002']);
  });

  test('com rótulos', () {
    final p = lerLista('*Nome:* Ana\n*Endereço:* Rua A\nNúmero: 10\nBairro: Centro\nCidade: Salvador\nCEP: 40000-000\nTelefone: (71) 90000-0001');
    expect(p.single.endereco, 'Rua A, 10, Centro, Salvador, 40000-000');
    expect(p.single.observacao, 'Ana · (71) 90000-0001');
  });

  test('lista simples continua uma parada por linha', () {
    expect(
        lerLista('1. Rua A, 10\n2. Rua B, 20\nMercado Modelo\n40060-001, 45').map((x) => x.endereco),
        ['Rua A, 10', 'Rua B, 20', 'Mercado Modelo', '40060-001, 45']);
    expect(lerLista('Rua A, 10\n\nRua B, 20\n\nRua C, 5').length, 3);
  });

  test('CEP não é telefone e telefone não é CEP', () {
    expect(lerLista('Ana\n(75) 98888-7777\n40000-111, 45').single.endereco, contains('40000-111'));
  });
}
