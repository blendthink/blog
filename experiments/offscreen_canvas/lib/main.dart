import 'dart:js_interop';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'capture.dart';

@JS('performance.mark')
external void mark(String name);

const columns = 12;
const rows = 8;
const cell = 48.0;
const sceneSize = Size(columns * cell, rows * cell);

void main() {
  runApp(
    WidgetsApp(
      debugShowCheckedModeBanner: false,
      color: const Color(0xfff5f7fa),
      builder: (context, _) => const CanvasExperiment(),
    ),
  );
}

class CanvasExperiment extends StatefulWidget {
  const CanvasExperiment({super.key});

  @override
  State<CanvasExperiment> createState() => _CanvasExperimentState();
}

class _CanvasExperimentState extends State<CanvasExperiment> {
  int? selected;
  ui.Image? image;
  bool capturing = false;
  String status = 'Widget を表示中';

  Future<void> toggleFreeze() async {
    if (capturing) return;
    final previous = image;
    if (previous != null) {
      setState(() {
        image = null;
        status = 'Widget を表示中';
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        previous.dispose();
        mark('canvas-thawed');
      });
      return;
    }

    setState(() {
      capturing = true;
      status = '画像を生成中';
    });
    final stopwatch = Stopwatch()..start();
    mark('capture-requested');
    try {
      final snapshot = await captureWidget(
        Directionality(
          textDirection: Directionality.of(context),
          child: TileScene(selected: selected),
        ),
        sceneSize,
        MediaQuery.devicePixelRatioOf(context),
      );
      if (!mounted) {
        snapshot.dispose();
        return;
      }
      stopwatch.stop();
      mark('capture-complete');
      setState(() {
        image = snapshot;
        status =
            '画像を表示中 · ${snapshot.width} × ${snapshot.height} px'
            ' · ${stopwatch.elapsedMicroseconds / 1000} ms';
      });
    } catch (error, stack) {
      debugPrint('Offscreen capture failed: $error\n$stack');
      if (!mounted) return;
      setState(() => status = '画像の生成に失敗しました');
    } finally {
      if (mounted) setState(() => capturing = false);
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xfff5f7fa),
    child: DefaultTextStyle(
      style: const TextStyle(color: Color(0xff203040), fontSize: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('キャンバスの凍結と解凍', style: TextStyle(fontSize: 24)),
                const SizedBox(height: 8),
                const Text('タイルを選択できます。凍結中もキャンバスの移動とズームができます。'),
                const SizedBox(height: 12),
                Semantics(
                  button: true,
                  enabled: !capturing,
                  child: GestureDetector(
                    onTap: capturing ? null : toggleFreeze,
                    child: ColoredBox(
                      color: const Color(0xffd3e3f6),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(image == null ? '凍結' : '解凍'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(status),
              ],
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              constrained: false,
              alignment: Alignment.topLeft,
              boundaryMargin: const EdgeInsets.all(double.infinity),
              minScale: 0.25,
              maxScale: 4,
              child: SizedBox.fromSize(
                size: sceneSize,
                child: image != null
                    ? RawImage(image: image, fit: BoxFit.fill)
                    : GestureDetector(
                        onTapUp: capturing
                            ? null
                            : (event) {
                                final position = event.localPosition;
                                final column = (position.dx / cell).floor();
                                final row = (position.dy / cell).floor();
                                if (column < 0 ||
                                    column >= columns ||
                                    row < 0 ||
                                    row >= rows)
                                  return;
                                setState(
                                  () => selected = row * columns + column,
                                );
                                mark('tile-selected');
                              },
                        child: TileScene(selected: selected),
                      ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class TileScene extends StatelessWidget {
  const TileScene({super.key, required this.selected});

  final int? selected;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xffe6edf5),
    child: Stack(
      children: [
        for (var tile = 0; tile < columns * rows; tile++)
          Positioned(
            left: (tile % columns) * cell + 4,
            top: (tile ~/ columns) * cell + 4,
            width: cell - 8,
            height: cell - 8,
            child: ColoredBox(
              color: tile == selected
                  ? const Color(0xffbf590c)
                  : const Color(0xff3972ad),
            ),
          ),
      ],
    ),
  );
}
