import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'capture.dart';

@JS('performance.mark')
external void mark(String name);

@JS('globalThis.startCanvasBenchmark')
external set startCanvasBenchmark(JSFunction? callback);

const sceneSize = Size(576, 384);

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
  final transformation = TransformationController();
  final query = Uri.base.queryParameters;
  final boundaryKey = GlobalKey();
  late final captureFromBoundary = query['mode'] == 'boundary-image';
  Ticker? benchmarkTicker;
  late final snapshotController = query['mode'] == 'snapshot'
      ? SnapshotController(allowSnapshotting: true)
      : null;

  late final columns = switch (query['tiles']) {
    '384' => 24,
    '1536' => 48,
    '6144' => 96,
    _ => 12,
  };
  late final rows = columns * 2 ~/ 3;
  late final cell = sceneSize.width / columns;
  double get captureRatio => switch (query['ratio']) {
    '1' => 1.0,
    '2' => 2.0,
    '3' => 3.0,
    _ => MediaQuery.devicePixelRatioOf(context),
  };

  int? selected;
  ui.Image? image;
  bool capturing = false;
  String status = 'Widget を表示中';

  @override
  void initState() {
    super.initState();
    if (query['benchmark'] == '1') {
      WidgetsBinding.instance.addPostFrameCallback((_) => prepareBenchmark());
    }
  }

  Future<void> prepareBenchmark() async {
    if (!mounted) return;
    if (query['mode'] == 'frozen' || captureFromBoundary) {
      await toggleFreeze();
      if (!mounted || image == null) return;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    benchmarkTicker = Ticker(animateBenchmark);
    startCanvasBenchmark = runBenchmark.toJS;
    mark('benchmark-ready');
  }

  void runBenchmark() {
    final ticker = benchmarkTicker;
    if (ticker == null || ticker.isActive) return;
    ticker.start();
  }

  bool recording = false;

  void animateBenchmark(Duration elapsed) {
    final seconds = elapsed.inMicroseconds / Duration.microsecondsPerSecond;
    if (seconds >= 3) {
      benchmarkTicker!.stop();
      recording = false;
      mark('benchmark-end');
      return;
    }

    final angle = seconds * math.pi * 2;
    final scale = 1.0 + 0.25 * math.sin(angle);
    transformation.value = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(
        36 + 32 * math.sin(angle),
        24 + 20 * math.cos(angle),
        0,
      );
    if (seconds >= 1 && !recording) {
      recording = true;
      mark('benchmark-start');
    }
  }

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
    try {
      if (captureFromBoundary) {
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
      }
      final stopwatch = Stopwatch()..start();
      mark('capture-requested');
      final snapshot = captureFromBoundary
          ? await capturePaintedScene()
          : await captureWidget(
              Directionality(
                textDirection: Directionality.of(context),
                child: TileScene(columns: columns, selected: selected),
              ),
              sceneSize,
              captureRatio,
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
      debugPrint('Canvas capture failed: $error\n$stack');
      if (!mounted) return;
      setState(() => status = '画像の生成に失敗しました');
    } finally {
      if (mounted) setState(() => capturing = false);
    }
  }

  Future<ui.Image> capturePaintedScene() {
    final boundary = boundaryKey.currentContext!.findRenderObject()!;
    return (boundary as RenderRepaintBoundary).toImage(
      pixelRatio: captureRatio,
    );
  }

  @override
  void dispose() {
    if (benchmarkTicker != null) startCanvasBenchmark = null;
    benchmarkTicker?.dispose();
    transformation.dispose();
    snapshotController?.dispose();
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
                  enabled: !capturing && snapshotController == null,
                  child: GestureDetector(
                    onTap: capturing || snapshotController != null
                        ? null
                        : toggleFreeze,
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
              transformationController: transformation,
              constrained: false,
              alignment: Alignment.topLeft,
              boundaryMargin: const EdgeInsets.all(double.infinity),
              minScale: 0.25,
              maxScale: 4,
              child: SizedBox.fromSize(size: sceneSize, child: buildScene()),
            ),
          ),
        ],
      ),
    ),
  );

  Widget buildScene() {
    final frozenImage = image;
    if (frozenImage != null) {
      return RawImage(image: frozenImage, fit: BoxFit.fill);
    }

    final snapshot = snapshotController;
    final scene = GestureDetector(
      onTapUp: capturing || snapshot != null
          ? null
          : (event) {
              final position = event.localPosition;
              final column = (position.dx / cell).floor();
              final row = (position.dy / cell).floor();
              if (column < 0 || column >= columns || row < 0 || row >= rows) {
                return;
              }
              setState(() => selected = row * columns + column);
              mark('tile-selected');
            },
      child: TileScene(columns: columns, selected: selected),
    );

    if (snapshot != null) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(devicePixelRatio: captureRatio),
        child: SnapshotWidget(controller: snapshot, child: scene),
      );
    }
    if (captureFromBoundary) {
      return RepaintBoundary(key: boundaryKey, child: scene);
    }
    return query['mode'] == 'boundary' ? RepaintBoundary(child: scene) : scene;
  }
}

class TileScene extends StatelessWidget {
  const TileScene({super.key, required this.columns, required this.selected});

  final int columns;
  final int? selected;

  @override
  Widget build(BuildContext context) {
    final rows = columns * 2 ~/ 3;
    final cell = sceneSize.width / columns;
    final inset = cell / 12;
    return ColoredBox(
      color: const Color(0xffe6edf5),
      child: Stack(
        children: [
          for (var tile = 0; tile < columns * rows; tile++)
            Positioned(
              left: (tile % columns) * cell + inset,
              top: (tile ~/ columns) * cell + inset,
              width: cell - 2 * inset,
              height: cell - 2 * inset,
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
}
