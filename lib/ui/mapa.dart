import 'dart:async';
import 'dart:math';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import '../core/rota.dart';

/// Mapa nativo com o percurso e as paradas numeradas.
class Mapa extends StatefulWidget {
  const Mapa(this.rota,
      {super.key, required this.aoTocarParada, required this.aoSegurar});
  final Rota rota;
  final void Function(String id) aoTocarParada;
  final void Function(Ponto) aoSegurar;

  @override
  State<Mapa> createState() => MapaState();
}

class MapaState extends State<Mapa> {
  MapLibreMapController? _c;
  bool _pronto = false;
  bool _desenhando = false;
  bool _redesenhar = false;
  bool _centrado = false;
  String _enquadrado = '';
  Brightness? _tema;

  /// Parte de baixo coberta pelo painel, em pixels lógicos.
  double cobertura = 320;

  Rota get r => widget.rota;

  @override
  void initState() {
    super.initState();
    r.addListener(_atualizar);
  }

  @override
  void dispose() {
    r.removeListener(_atualizar);
    super.dispose();
  }

  Ponto? get centro {
    final t = _c?.cameraPosition?.target;
    return t == null ? null : Ponto(t.latitude, t.longitude);
  }

  void irPara(Ponto p, {double zoom = 16, bool descontarPainel = true}) {
    _c?.updateContentInsets(
        EdgeInsets.only(bottom: descontarPainel ? cobertura : 0));
    _c?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(p.lat, p.lng), zoom),
        duration: const Duration(milliseconds: 600));
  }

  void enquadrar() {
    final pontos = [
      ?r.origem,
      for (final p in r.pendentes) p.lugar.ponto,
    ];
    if (pontos.isEmpty) return;
    if (pontos.length == 1) return irPara(pontos.first);
    final lat = pontos.map((p) => p.lat);
    final lng = pontos.map((p) => p.lng);
    _c?.updateContentInsets(EdgeInsets.zero);
    _c?.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(lat.reduce(min) - .0008, lng.reduce(min) - .0008),
          northeast: LatLng(lat.reduce(max) + .0008, lng.reduce(max) + .0008),
        ),
        left: 48,
        right: 84,
        top: MediaQuery.paddingOf(context).top + 48,
        bottom: cobertura + 32,
      ),
      duration: const Duration(milliseconds: 700),
    );
  }

  Map<String, dynamic> _pontos() {
    final pend = r.pendentes;
    final feitas = r.resolvidas;
    Map<String, dynamic> f(Ponto p, String id, String n, String cor, String txt) => {
          'type': 'Feature',
          'id': id,
          'properties': {'id': id, 'n': n, 'cor': cor, 'txt': txt},
          'geometry': {
            'type': 'Point',
            'coordinates': [p.lng, p.lat]
          },
        };
    return {
      'type': 'FeatureCollection',
      'features': [
        for (final p in feitas)
          f(p.lugar.ponto, p.id, '',
              p.situacao == Situacao.entregue ? '#1E8E5A' : '#D0453A', '#FFFFFF'),
        if (r.partida != null)
          f(r.partida!.ponto, 'partida', '', '#1769E0', '#FFFFFF'),
        // De trás para a frente: a próxima parada fica por cima.
        for (var i = pend.length - 1; i >= 0; i--)
          f(pend[i].lugar.ponto, pend[i].id, '${feitas.length + i + 1}',
              i == 0 ? '#FFC52E' : '#1C2126', i == 0 ? '#1C2126' : '#FFFFFF'),
      ],
    };
  }

  Map<String, dynamic> _linha() => {
        'type': 'FeatureCollection',
        'features': [
          if (r.linha.length > 1)
            {
              'type': 'Feature',
              'properties': <String, dynamic>{},
              'geometry': {'type': 'LineString', 'coordinates': r.linha},
            }
        ],
      };

  Future<void> _estiloCarregado() async {
    final c = _c;
    if (c == null) return;
    await c.addGeoJsonSource('linha', _linha());
    await c.addGeoJsonSource('pontos', _pontos());
    await c.addLineLayer('linha', 'linha-borda',
        const LineLayerProperties(
            lineColor: '#FFFFFF', lineWidth: 9, lineCap: 'round', lineJoin: 'round'),
        enableInteraction: false);
    await c.addLineLayer('linha', 'linha-meio',
        const LineLayerProperties(
            lineColor: '#1769E0', lineWidth: 5.5, lineCap: 'round', lineJoin: 'round'),
        enableInteraction: false);
    await c.addCircleLayer(
        'pontos',
        'pontos-fundo',
        const CircleLayerProperties(
          circleColor: ['get', 'cor'],
          circleRadius: ['case', ['==', ['get', 'n'], ''], 8, 15],
          circleStrokeColor: '#FFFFFF',
          circleStrokeWidth: 2.5,
        ));
    await c.addSymbolLayer(
        'pontos',
        'pontos-numero',
        const SymbolLayerProperties(
          textField: ['get', 'n'],
          textFont: ['Noto Sans Regular'],
          textSize: 14,
          textColor: ['get', 'txt'],
          textHaloColor: ['get', 'txt'],
          textHaloWidth: .5,
          textAllowOverlap: true,
          textIgnorePlacement: true,
        ),
        enableInteraction: false);
    _pronto = true;
    _atualizar();
  }

  Future<void> _atualizar() async {
    if (!_pronto) return;
    if (_desenhando) {
      _redesenhar = true;
      return;
    }
    _desenhando = true;
    do {
      _redesenhar = false;
      try {
        await _c!.setGeoJsonSource('linha', _linha());
        await _c!.setGeoJsonSource('pontos', _pontos());
      } catch (e) {
        debugPrint('Mapa: $e');
      }
    } while (_redesenhar && _pronto);
    _desenhando = false;
    if (!mounted) return;
    final chave = (r.pendentes.map((p) => p.id).toList()..sort()).join();
    if (chave != _enquadrado && r.pendentes.isNotEmpty) {
      _enquadrado = chave;
      _centrado = true;
      enquadrar();
    } else if (!_centrado && r.aqui != null) {
      _centrado = true;
      irPara(r.aqui!, zoom: 15);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = Theme.of(context).brightness;
    if (b != _tema) {
      _tema = b;
      _pronto = false;
    }
    return ListenableBuilder(
      listenable: r,
      builder: (_, _) => MapLibreMap(
        styleString: b == Brightness.dark
            ? 'https://tiles.openfreemap.org/styles/fiord'
            : 'https://tiles.openfreemap.org/styles/liberty',
        initialCameraPosition:
            const CameraPosition(target: LatLng(-14.8, -51), zoom: 3.3),
        trackCameraPosition: true,
        myLocationEnabled: r.aqui != null,
        tiltGesturesEnabled: false,
        compassEnabled: false,
        attributionButtonPosition: AttributionButtonPosition.topLeft,
        attributionButtonMargins:
            Point(12, MediaQuery.paddingOf(context).top + 12),
        onMapCreated: (c) {
          _c = c;
          c.onFeatureTapped.add((_, _, id, _, _) {
            if (r.paradas.any((p) => p.id == id)) widget.aoTocarParada(id);
          });
        },
        onStyleLoadedCallback: _estiloCarregado,
        onMapLongClick: (_, p) =>
            widget.aoSegurar(Ponto(p.latitude, p.longitude)),
      ),
    );
  }
}
