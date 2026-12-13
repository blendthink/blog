import 'package:flutter_test/flutter_test.dart';
import 'package:infinite_canvas_demo/main.dart';
import 'package:infinite_canvas_demo/replay.dart';
import 'package:infinite_canvas_demo/viewport.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the replay applies the same camera points on each pass', (
    tester,
  ) async {
    Future<List<CanvasCamera>> runReplay() async {
      final positions = <CanvasCamera>[];
      final result = replayCanvas(const Size(390, 450), positions.add);
      for (var step = 0; step < 116; step++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect((await result).intervalP95, const Duration(milliseconds: 16));
      return positions;
    }

    final first = await runReplay();
    expect(first, hasLength(116));
    expect(first.any((camera) => camera.zoom < .2), isTrue);
    expect(await runReplay(), first);
  });

  testWidgets('editing and viewport culling use the same tile data', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 720);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const InfiniteCanvasApp());

    final editor = find.byKey(const Key('tile-title'));
    final origin = find.byKey(const ValueKey(('tile', 0, 0)));
    final canvas = find.byType(CanvasViewport);
    await tester.enterText(editor, '編集中のメモ');
    await tester.pump();
    expect(
      find.descendant(of: origin, matching: find.text('編集中のメモ')),
      findsOneWidget,
    );

    await tester.drag(canvas, const Offset(570, 0));
    await tester.pump();
    expect(origin, findsNothing);
    await tester.tap(find.byTooltip('原点に戻る'));
    await tester.pump();
    expect(
      find.descendant(of: origin, matching: find.text('編集中のメモ')),
      findsOneWidget,
    );
    expect(tester.widget<TextField>(editor).controller!.text, '編集中のメモ');
  });

  testWidgets('the editor and viewport fit a compact layout', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const InfiniteCanvasApp());
    expect(tester.takeException(), isNull);
    expect(find.byType(CanvasViewport), findsOneWidget);
    expect(find.byKey(const Key('compare')), findsOneWidget);
    expect(find.byKey(const Key('tile-title')), findsOneWidget);
  });
}
