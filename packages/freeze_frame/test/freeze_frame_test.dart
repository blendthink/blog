import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeze_frame/freeze_frame.dart';

ui.Image makeImage() {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawColor(const Color(0xff226699), BlendMode.src);
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(8, 6);
  } finally {
    picture.dispose();
  }
}

void main() {
  testWidgets(
    'the live child unmounts while frozen and can be used after thaw',
    (tester) async {
      final controller = FreezeController();
      final image = makeImage();
      final capture = Completer<ui.Image>();
      var taps = 0;
      await tester.pumpWidget(
        Center(
          child: SizedBox(
            width: 80,
            height: 60,
            child: FreezeView(
              controller: controller,
              child: GestureDetector(
                key: const ValueKey('tile'),
                behavior: HitTestBehavior.opaque,
                onTap: () => taps++,
                child: const ColoredBox(color: Color(0xff226699)),
              ),
            ),
          ),
        ),
      );
      final tile = find.byKey(const ValueKey('tile'));
      final result = controller.freeze(() => capture.future);
      expect(controller.phase, FreezePhase.capturing);
      expect(tile, findsOneWidget);
      capture.complete(image);
      expect(await result, isTrue);
      expect(controller.pixelSize, const Size(8, 6));
      await tester.pump();
      final rawImage = find.byType(RawImage);
      expect(tester.getSize(rawImage), const Size(80, 60));
      expect(tile, findsNothing);
      await tester.tap(rawImage);
      expect(taps, 0);

      controller.thaw();
      expect(image.debugDisposed, isTrue);
      await tester.pump();
      expect(rawImage, findsNothing);
      await tester.tap(tile);
      expect(taps, 1);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );

  test(
    'requests coalesce and a canceled result cannot replace a newer image',
    () async {
      final controller = FreezeController();
      addTearDown(controller.dispose);
      final first = Completer<ui.Image>();
      final stale = makeImage();
      final pending = controller.freeze(() => first.future);
      expect(
        controller.freeze(() => throw StateError('duplicate capture')),
        same(pending),
      );

      controller.thaw();
      expect(await pending, isFalse);
      final fresh = makeImage();
      expect(await controller.freeze(() async => fresh), isTrue);
      first.complete(stale);
      await Future<void>.delayed(Duration.zero);
      expect(stale.debugDisposed, isTrue);
      expect(fresh.debugDisposed, isFalse);
      expect(controller.phase, FreezePhase.frozen);
    },
  );

  test('a failure leaves the controller live and ready to retry', () async {
    final controller = FreezeController();
    addTearDown(controller.dispose);
    await expectLater(
      controller.freeze(() async => throw StateError('capture failed')),
      throwsStateError,
    );
    expect(controller.phase, FreezePhase.live);
    expect(await controller.freeze(() async => makeImage()), isTrue);
  });

  test(
    'disposal cancels an in-flight capture and releases its eventual image',
    () async {
      final controller = FreezeController();
      final capture = Completer<ui.Image>();
      final pending = controller.freeze(() => capture.future);
      controller.dispose();

      final image = makeImage();
      capture.complete(image);
      expect(await pending, isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(image.debugDisposed, isTrue);
    },
  );

  testWidgets('both capture sources respect logical size and pixel ratio', (
    tester,
  ) async {
    const size = Size(32, 24);
    const child = ColoredBox(color: Color(0xff226699));
    final boundaryKey = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: SizedBox.fromSize(
          size: size,
          child: RepaintBoundary(key: boundaryKey, child: child),
        ),
      ),
    );

    await tester.runAsync(() async {
      final painted = await capturePaintedBoundary(boundaryKey, pixelRatio: 2);
      final offscreen = await captureOffscreen(
        child,
        size: size,
        pixelRatio: 2,
      );
      try {
        expect((painted.width, painted.height), (64, 48));
        expect((offscreen.width, offscreen.height), (64, 48));
        final paintedBytes = await painted.toByteData();
        final offscreenBytes = await offscreen.toByteData();
        expect(
          offscreenBytes!.buffer.asUint8List(),
          paintedBytes!.buffer.asUint8List(),
        );
      } finally {
        painted.dispose();
        offscreen.dispose();
      }
    });
  });
}
