import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

typedef TileId = ({int x, int y});
typedef CanvasCamera = ({Offset center, double zoom});

const homeCamera = (center: Offset.zero, zoom: 1.0);
const tileSize = Size(164, 112);
const _spacing = Size(184, 132);
const minZoom = 0.4;
const maxZoom = 2.5;
const _canvasColor = Color(0xff101a27);

class CanvasViewport extends StatefulWidget {
  const CanvasViewport({super.key, required this.camera, required this.tile});

  final ValueNotifier<CanvasCamera> camera;
  final Widget Function(TileId) tile;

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
              final world = Rect.fromCenter(
                center: camera.center,
                width: size.width / camera.zoom + tileSize.width,
                height: size.height / camera.zoom + tileSize.height,
              );
              final scaledSize = tileSize * camera.zoom;
              final origin = half - camera.center * camera.zoom;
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
                    for (
                      var y = (world.top / _spacing.height).ceil();
                      y <= (world.bottom / _spacing.height).floor();
                      y++
                    )
                      for (
                        var x = (world.left / _spacing.width).ceil();
                        x <= (world.right / _spacing.width).floor();
                        x++
                      )
                        Positioned(
                          key: ValueKey<TileId>((x: x, y: y)),
                          left:
                              origin.dx +
                              x * _spacing.width * camera.zoom -
                              scaledSize.width / 2,
                          top:
                              origin.dy +
                              y * _spacing.height * camera.zoom -
                              scaledSize.height / 2,
                          width: scaledSize.width,
                          height: scaledSize.height,
                          child: FittedBox(
                            fit: BoxFit.fill,
                            child: SizedBox.fromSize(
                              size: tileSize,
                              child: widget.tile((x: x, y: y)),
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
    final step = 24 * zoom;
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
