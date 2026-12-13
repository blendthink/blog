import 'dart:async';
import 'dart:math' as math;

import 'package:freeze_frame/freeze_frame.dart';
import 'package:material_ui/material_ui.dart';

import 'map_art.dart';

void main() => runApp(const InteractiveMapApp());

const _paper = Color(0xfff1f3ec);
const _ink = Color(0xff203b32);
const _muted = Color(0xff536960);
const _line = Color(0xffccd9ce);
const _accent = Color(0xff24654e);
const _detailScale = 1.0;

class InteractiveMapApp extends StatelessWidget {
  const InteractiveMapApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '水辺の案内図',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _accent, surface: _paper),
      scaffoldBackgroundColor: _paper,
      useMaterial3: true,
    ),
    home: const _MapDemo(),
  );
}

class _MapDemo extends StatefulWidget {
  const _MapDemo();

  @override
  State<_MapDemo> createState() => _MapDemoState();
}

class _MapDemoState extends State<_MapDemo> {
  final _background = FreezeController();
  final _markers = {
    for (final place in Place.values) place: FreezeController(),
  };
  late final _layers = [_background, ..._markers.values];
  late final _layerChanges = Listenable.merge(_layers);
  Place? _selected;
  bool _freezeEnabled = true;
  bool _showMarkerDetails = false;
  bool _freezeQueued = false;
  bool _freezing = false;
  bool _refreshScheduled = false;
  String? _error;
  double? _pixelRatio;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_refreshSnapshots);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (_pixelRatio == ratio) return;
    _pixelRatio = ratio;
    _refreshSnapshots();
  }

  void _refreshSnapshots() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted || !_freezeEnabled) return;
      for (final layer in _layers) {
        layer.thaw();
      }
      _queueFreeze();
    });
    binding.ensureVisualUpdate();
  }

  void _queueFreeze() {
    _freezeQueued = true;
    if (!_freezing) unawaited(_freezeLayers());
  }

  Future<void> _freezeLayers() async {
    _freezing = true;
    try {
      while (mounted && _freezeQueued) {
        _freezeQueued = false;
        if (!_freezeEnabled) break;
        await _capture(_background, const MapArtwork(), mapSize);
        for (final place in Place.values) {
          if (!mounted || !_freezeEnabled || _showMarkerDetails) break;
          if (place != _selected) {
            await _capture(
              _markers[place]!,
              PlaceMarker(place: place),
              markerSize,
            );
          }
        }
      }
    } finally {
      _freezing = false;
    }
  }

  Future<void> _capture(FreezeController layer, Widget art, Size size) async {
    if (layer.phase != FreezePhase.live) return;
    final direction = Directionality.of(context);
    try {
      await layer.freeze(
        () => captureOffscreen(
          Directionality(textDirection: direction, child: art),
          size: size,
          pixelRatio: _pixelRatio!,
        ),
      );
    } catch (error, stack) {
      debugPrint('Map snapshot failed: $error\n$stack');
      if (mounted) setState(() => _error = '一部のレイヤーはライブ表示中');
    }
  }

  void _toggleFreeze(bool enabled) {
    setState(() {
      _freezeEnabled = enabled;
      _error = null;
    });
    if (enabled) {
      _queueFreeze();
    } else {
      for (final layer in _layers) {
        layer.thaw();
      }
    }
  }

  void _select(Place? place) {
    if (place == _selected) return;
    if (place != null) _markers[place]!.thaw();
    setState(() => _selected = place);
    _queueFreeze();
  }

  void _updateMarkerDetails(bool showDetails) {
    if (showDetails == _showMarkerDetails) return;
    setState(() => _showMarkerDetails = showDetails);
    if (showDetails) {
      for (final marker in _markers.values) {
        marker.thaw();
      }
    } else if (_freezeEnabled) {
      _queueFreeze();
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refreshSnapshots);
    for (final layer in _layers) {
      layer.dispose();
    }
    super.dispose();
  }

  Widget _map() => _MapViewport(
    onDetailChanged: _updateMarkerDetails,
    child: SizedBox.fromSize(
      size: mapSize,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FreezeView(
            key: const Key('map-background'),
            controller: _background,
            child: const MapArtwork(),
          ),
          for (final place in Place.values)
            Positioned(
              left: place.point.dx - markerSize.width / 2,
              top: place.point.dy - markerSize.height / 2,
              width: markerSize.width,
              height: markerSize.height,
              child: Semantics(
                label: place.title,
                button: true,
                selected: place == _selected,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    key: ValueKey('marker-${place.name}'),
                    customBorder: const CircleBorder(),
                    onTap: () => _select(place),
                    child: FreezeView(
                      controller: _markers[place]!,
                      child: PlaceMarker(
                        place: place,
                        active: place == _selected,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _inspector() {
    final place = _selected;
    return Material(
      color: _paper,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (place != null) ...[
            Row(
              children: [
                Icon(place.icon, color: place.color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    place.title,
                    key: const Key('place-title'),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '選択を解除',
                  icon: const Icon(Icons.close),
                  onPressed: () => _select(null),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${place.kind} · 選択中',
              style: TextStyle(color: place.color, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              place.description,
              style: const TextStyle(color: _ink, height: 1.55),
            ),
            const SizedBox(height: 14),
            const Divider(height: 1, color: _line),
            const SizedBox(height: 12),
          ],
          const Text(
            '地点',
            style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          for (final entry in Place.values)
            TextButton.icon(
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: _ink,
                backgroundColor: entry == place
                    ? const Color(0xffdbeade)
                    : null,
              ),
              icon: Icon(entry.icon, size: 18, color: entry.color),
              onPressed: () => _select(entry),
              label: Text(entry.title),
            ),
        ],
      ),
    );
  }

  Widget _toolbar() {
    const title = Text(
      '水辺の案内図',
      style: TextStyle(color: _ink, fontSize: 26, fontWeight: FontWeight.w800),
    );
    final toggle = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          '地図を凍結',
          style: TextStyle(color: _muted, fontWeight: FontWeight.w600),
        ),
        const SizedBox(width: 10),
        Switch(
          key: const Key('freeze-map'),
          value: _freezeEnabled,
          onChanged: _toggleFreeze,
        ),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      children: [title, toggle],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _toolbar(),
                ListenableBuilder(
                  listenable: _layerChanges,
                  builder: (context, _) {
                    final count = _layers
                        .where((layer) => layer.phase == FreezePhase.frozen)
                        .length;
                    return Text(
                      _error ??
                          '凍結 $count レイヤー · ${!_freezeEnabled
                              ? '全レイヤーを Widget で表示'
                              : _showMarkerDetails
                              ? '拡大表示：マーカーは Widget'
                              : '広域表示：待機中のマーカーを凍結'}',
                      style: const TextStyle(fontSize: 13, color: _muted),
                    );
                  },
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
          const Divider(height: 1, color: _line),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final wide = bounds.maxWidth >= 760;
                return Flex(
                  direction: wide ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _map()),
                    SizedBox(
                      width: wide ? 294 : null,
                      height: wide
                          ? null
                          : (bounds.maxHeight * .39)
                                .clamp(0.0, 235.0)
                                .toDouble(),
                      child: _inspector(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapViewport extends StatefulWidget {
  const _MapViewport({required this.child, required this.onDetailChanged});

  final Widget child;
  final ValueChanged<bool> onDetailChanged;

  @override
  State<_MapViewport> createState() => _MapViewportState();
}

class _MapViewportState extends State<_MapViewport> {
  final _camera = TransformationController();
  static const _minScale = .2;
  static const _maxScale = 3.0;
  Size? _size;

  @override
  void initState() {
    super.initState();
    _camera.addListener(_reportDetail);
  }

  void _reportDetail() =>
      widget.onDetailChanged(_camera.value.entry(0, 0) >= _detailScale);

  void _setScale(double scale, Offset scene, Offset viewportPoint) {
    final zoom = scale.clamp(_minScale, _maxScale).toDouble();
    final pan = viewportPoint - scene * zoom;
    _camera.value = Matrix4.diagonal3Values(zoom, zoom, 1)
      ..setTranslationRaw(pan.dx, pan.dy, 0);
  }

  void _fit(Size size) {
    final scale = math.min(
      (size.width - 22) / mapSize.width,
      (size.height - 22) / mapSize.height,
    );
    _setScale(scale, mapSize.center(Offset.zero), size.center(Offset.zero));
  }

  void _zoom(Size size, double factor) {
    final point = size.center(Offset.zero);
    _setScale(
      _camera.value.entry(0, 0) * factor,
      _camera.toScene(point),
      point,
    );
  }

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final size = bounds.biggest;
      if (_size != size) {
        _size = size;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _size == size) _fit(size);
        });
      }
      return ColoredBox(
        color: const Color(0xffdce6de),
        child: Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              key: const Key('map-viewport'),
              transformationController: _camera,
              alignment: Alignment.topLeft,
              constrained: false,
              boundaryMargin: const EdgeInsets.all(double.infinity),
              minScale: _minScale,
              maxScale: _maxScale,
              child: widget.child,
            ),
            Positioned(
              left: 12,
              bottom: 12,
              child: Material(
                color: _paper,
                elevation: 2,
                borderRadius: BorderRadius.circular(14),
                child: ValueListenableBuilder(
                  valueListenable: _camera,
                  builder: (context, matrix, _) {
                    final zoom = matrix.entry(0, 0);
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: '縮小',
                          icon: const Icon(Icons.remove),
                          onPressed: zoom > _minScale
                              ? () => _zoom(size, .8)
                              : null,
                        ),
                        Text(
                          '${(zoom * 100).floor()}%',
                          style: const TextStyle(color: _ink),
                        ),
                        IconButton(
                          tooltip: '拡大',
                          icon: const Icon(Icons.add),
                          onPressed: zoom < _maxScale
                              ? () => _zoom(size, 1.25)
                              : null,
                        ),
                        IconButton(
                          tooltip: '全体表示',
                          icon: const Icon(Icons.center_focus_strong),
                          onPressed: () => _fit(size),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
