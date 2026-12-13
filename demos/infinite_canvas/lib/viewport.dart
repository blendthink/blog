import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

typedef TileId = ({int x, int y});
typedef CanvasCamera = ({Offset center, double zoom});

const homeCamera = (center: Offset.zero, zoom: 1.0);
const tileSize = Size(164, 112);
const _spacing = Size(184, 132);
const minZoom = 0.10;
const maxZoom = 2.5;
const _canvasColor = Color(0xff101a27);
const _firstColumn = -8;
const _lastColumn = 7;
const _firstRow = -6;
const _lastRow = 5;
const boardSize = Size(16 * 184, 12 * 132);

Iterable<TileId> get boardTiles sync* {
  for (var y = _firstRow; y <= _lastRow; y++) {
    for (var x = _firstColumn; x <= _lastColumn; x++) {
      yield (x: x, y: y);
    }
  }
}

Iterable<TileId> _visibleTiles(Size viewport, CanvasCamera camera) sync* {
  final world = Rect.fromCenter(
    center: camera.center,
    width: viewport.width / camera.zoom + tileSize.width,
    height: viewport.height / camera.zoom + tileSize.height,
  );
  final left = math.max(_firstColumn, (world.left / _spacing.width).ceil());
  final right = math.min(_lastColumn, (world.right / _spacing.width).floor());
  final top = math.max(_firstRow, (world.top / _spacing.height).ceil());
  final bottom = math.min(_lastRow, (world.bottom / _spacing.height).floor());
  for (var y = top; y <= bottom; y++) {
    for (var x = left; x <= right; x++) {
      yield (x: x, y: y);
    }
  }
}

class CanvasViewport extends StatefulWidget {
  const CanvasViewport({
    super.key,
    required this.camera,
    required this.tile,
    required this.describeTiles,
  });

  final ValueNotifier<CanvasCamera> camera;
  final Widget Function(TileId) tile;
  final String Function(List<TileId>) describeTiles;

  @override
  State<CanvasViewport> createState() => _CanvasViewportState();
}

class _CanvasViewportState extends State<CanvasViewport> {
  late Offset _anchorWorld;
  late double _startZoom;

  Offset _toWorld(Offset point, Size viewport) {
    final camera = widget.camera.value;
    return camera.center + (point - viewport.center(Offset.zero)) / camera.zoom;
  }

  void _moveAnchor(
    Offset anchorWorld,
    double zoom,
    Offset point,
    Size viewport,
  ) {
    final scale = zoom.clamp(minZoom, maxZoom).toDouble();
    widget.camera.value = (
      center: anchorWorld - (point - viewport.center(Offset.zero)) / scale,
      zoom: scale,
    );
  }

  void _onPointerSignal(PointerSignalEvent event, Size viewport) {
    if (event is! PointerScrollEvent) return;
    if (event.scrollDelta.dy == 0) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      final focalPoint = event.localPosition;
      final delta = event.scrollDelta.dy.clamp(-180.0, 180.0);
      _moveAnchor(
        _toWorld(focalPoint, viewport),
        widget.camera.value.zoom * math.exp(-delta / 420),
        focalPoint,
        viewport,
      );
    });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      return Listener(
        onPointerSignal: (event) => _onPointerSignal(event, size),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: (details) {
            _anchorWorld = _toWorld(details.localFocalPoint, size);
            _startZoom = widget.camera.value.zoom;
          },
          onScaleUpdate: (details) => _moveAnchor(
            _anchorWorld,
            _startZoom * details.scale,
            details.localFocalPoint,
            size,
          ),
          child: ValueListenableBuilder(
            valueListenable: widget.camera,
            builder: (context, camera, _) {
              final half = size.center(Offset.zero);
              final scaledSize = tileSize * camera.zoom;
              final origin = half - camera.center * camera.zoom;
              final visible = _visibleTiles(size, camera).toList();
              return ClipRect(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: _canvasColor,
                      child: CustomPaint(
                        painter: _DotGrid(origin, camera.zoom),
                      ),
                    ),
                    for (final id in visible)
                      Positioned(
                        key: ValueKey<TileId>(id),
                        left:
                            origin.dx +
                            id.x * _spacing.width * camera.zoom -
                            scaledSize.width / 2,
                        top:
                            origin.dy +
                            id.y * _spacing.height * camera.zoom -
                            scaledSize.height / 2,
                        width: scaledSize.width,
                        height: scaledSize.height,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox.fromSize(
                            size: tileSize,
                            child: widget.tile(id),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 10,
                      left: 12,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: _canvasColor.withAlpha(235),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              widget.describeTiles(visible),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    },
  );
}

class _DotGrid extends CustomPainter {
  const _DotGrid(this.origin, this.zoom);

  final Offset origin;
  final double zoom;

  @override
  void paint(Canvas canvas, Size size) {
    final step = math.max(12.0, 24 * zoom);
    final paint = Paint()..color = const Color(0xff344459);
    for (var y = origin.dy % step; y < size.height; y += step) {
      for (var x = origin.dx % step; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 0.8, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DotGrid old) => old.origin != origin || old.zoom != zoom;
}
