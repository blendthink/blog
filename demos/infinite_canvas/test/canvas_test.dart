import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeze_frame/freeze_frame.dart';
import 'package:infinite_canvas_demo/main.dart';

void main() {
  testWidgets(
    'freeze survives zoom and culling, then editing resumes on the same tile',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 720);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(const InfiniteCanvasApp());

      final editor = find.byKey(const Key('tile-title'));
      final toggle = find.byKey(const Key('toggle-freeze'));
      final origin = find.byKey(const ValueKey(('tile', 0, 0)));
      final canvas = find.byKey(const Key('canvas'));
      final image = find.descendant(
        of: origin,
        matching: find.byType(RawImage),
      );

      await tester.enterText(editor, '編集中のメモ');
      await tester.pump();
      expect(find.text('編集中のメモ'), findsWidgets);

      await tester.runAsync(() async {
        await tester.tap(toggle);
        await tester.pump();
        final view = tester.widget<FreezeView>(
          find.descendant(of: origin, matching: find.byType(FreezeView)),
        );
        expect(
          await view.controller.freeze(
            () => throw StateError('unexpected duplicate capture'),
          ),
          isTrue,
        );
      });
      await tester.pump();
      expect(image, findsOneWidget);
      expect(tester.widget<TextField>(editor).enabled, isFalse);

      await tester.tap(find.byTooltip('拡大'));
      await tester.pump();
      expect(find.text('125%'), findsOneWidget);
      expect(image, findsOneWidget);

      await tester.drag(canvas, const Offset(570, 0));
      await tester.pump();
      expect(origin, findsNothing);
      await tester.tap(find.byTooltip('原点に戻る'));
      await tester.pump();
      expect(image, findsOneWidget);

      await tester.tap(toggle);
      await tester.pump();
      await tester.pump();
      final liveEditor = tester.widget<TextField>(editor);
      expect(liveEditor.enabled, isTrue);
      expect(liveEditor.focusNode!.hasFocus, isTrue);
      expect(liveEditor.controller!.text, '編集中のメモ');
      expect(image, findsNothing);
      await tester.enterText(editor, '編集を再開');
      await tester.pump();
      expect(
        find.descendant(of: origin, matching: find.text('編集を再開')),
        findsOneWidget,
      );
    },
  );

  testWidgets('the editor and viewport fit a compact layout', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const InfiniteCanvasApp());
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('canvas')), findsOneWidget);
    expect(find.byKey(const Key('tile-title')), findsOneWidget);
  });
}
