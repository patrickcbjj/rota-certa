<div align="center">

<img src="docs/icone.png" width="112" alt="Ícone do Rota Certa">

# Rota Certa

**Coloque as entregas em qualquer ordem. O app monta o melhor caminho.**

[![Versão](https://img.shields.io/github/v/release/patrickcbjj/rota-certa?label=vers%C3%A3o&color=FFC52E&labelColor=1C2126)](https://github.com/patrickcbjj/rota-certa/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/patrickcbjj/rota-certa/total?label=downloads&color=FFC52E&labelColor=1C2126)](https://github.com/patrickcbjj/rota-certa/releases)
![Android 7+](https://img.shields.io/badge/Android-7%2B-1E8E5A?labelColor=1C2126)
![Flutter](https://img.shields.io/badge/Flutter-3.50-1769E0?labelColor=1C2126)

### [Baixar para Android](https://github.com/patrickcbjj/rota-certa/releases/latest/download/RotaCerta.apk)

Celular antigo (32 bits)? [Use esta versão](https://github.com/patrickcbjj/rota-certa/releases/latest/download/RotaCerta-32bits.apk).

</div>

<p align="center">
  <img src="docs/rota.png" width="24%" alt="Rota organizada com oito paradas em Salvador">
  <img src="docs/lista.png" width="24%" alt="Conferência de uma lista de endereços">
  <img src="docs/navegacao.png" width="24%" alt="Navegação no Google Maps com a bolha do app por cima">
  <img src="docs/escuro.png" width="24%" alt="Rota no tema escuro">
</p>

O Google Maps leva você de um ponto a outro, mas não organiza uma lista de entregas. O Rota Certa faz essa parte: evita que o entregador passe duas vezes pelo mesmo lugar e deixa a navegação com o Maps ou o Waze, que ele já conhece.

## O que ele faz

- **Organiza as paradas** pelo tempo nas ruas de verdade, contando as mãos únicas. Dá para arrastar e mudar a ordem.
- **Lê a lista do estabelecimento.** Cole o texto do WhatsApp com nome, telefone, endereço e referência. Cada cliente vira uma parada, e o que não é endereço vira observação.
- **Navega pelo Google Maps ou Waze**, de moto ou de carro.
- **Bolha sobre o mapa:** marque a entrega e a próxima parada abre sozinha, sem voltar ao app.
- **Várias formas de inserir:** digitando, falando, por CEP, segurando o dedo no mapa ou pelo Compartilhar de outro app.
- **Avisa sobre endereço duvidoso**, como número não encontrado ou duas ruas com o mesmo nome na cidade.
- **Continua sem internet:** as paradas já inseridas seguem organizadas, com tempo estimado.
- **Atualiza pelo próprio app.**

Não tem cadastro, anúncio nem mensalidade.

## Instalar

1. Baixe o [APK](https://github.com/patrickcbjj/rota-certa/releases/latest/download/RotaCerta.apk) no celular.
2. Abra o arquivo e permita a instalação quando o Android pedir.
3. Permita a localização e, para usar a bolha, a sobreposição a outros apps.

Em celulares Xiaomi, abra o APK pelo Gerenciador de arquivos.

## Privacidade

O app não tem servidor próprio nem coleta dados. As paradas, com nomes e telefones, ficam guardadas só no celular. Para funcionar, ele envia os endereços buscados e as coordenadas das paradas aos serviços listados abaixo.

## Como funciona por dentro

| Parte | Tecnologia |
| --- | --- |
| App | Flutter e Kotlin |
| Mapa | [MapLibre](https://maplibre.org) com [OpenFreeMap](https://openfreemap.org) |
| Endereços | Geocodificador do Android, [Photon](https://photon.komoot.io) e [ViaCEP](https://viacep.com.br) |
| Tempos e trajeto | [OSRM](https://project-osrm.org) |
| Ordem das paradas | Held-Karp até 11 paradas (ordem ótima para os tempos calculados); acima disso, busca local iterada com 2-opt e Or-opt |

Nenhum serviço exige chave de API. Os servidores do OSRM usados são comunitários, com limite de uso. Para distribuir em grande escala, hospede o seu e troque os endereços em [`lib/core/ruas.dart`](lib/core/ruas.dart).

### Compilar

Requer Flutter 3.50 ou mais novo e JDK 17.

```bash
flutter pub get
flutter test
flutter build apk --release --split-per-abi
```

Sem o arquivo `android/key.properties`, o APK sai com a assinatura de testes e não atualiza a versão oficial.

## Créditos

Criado e mantido por **Patrick Costa** ([@patrickcbjj](https://github.com/patrickcbjj)).

Dados de mapa © colaboradores do [OpenStreetMap](https://www.openstreetmap.org/copyright). Fonte [Barlow](https://github.com/jpt/barlow), sob licença OFL. Ícones [Lucide](https://lucide.dev).

Google Maps e Waze são marcas de seus donos. Este projeto não tem vínculo com eles.
