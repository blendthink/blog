import 'dart:async';

import 'package:document_editor_demo/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeze_frame/freeze_frame.dart';
import 'package:material_ui/material_ui.dart';

Future<void> waitForFrozen(FreezeController controller) async {
  if (controller.phase == FreezePhase.frozen) return;
  final ready = Completer<void>();
  void onChange() {
    if (controller.phase == FreezePhase.frozen && !ready.isCompleted)
      ready.complete();
  }

  controller.addListener(onChange);
  try {
    await ready.future.timeout(const Duration(seconds: 6));
  } finally {
    controller.removeListener(onChange);
  }
}

void main() {
  testWidgets(
    'scrolling and thawing preserve each page’s text, caret and selection',
    (tester) async {
      tester.view.physicalSize = const Size(1120, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final list = find.byKey(const Key('pages'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      Finder editor(int index) => find.byKey(ValueKey('editor-$index'));
      Finder action(int index) => find.byKey(ValueKey('edit-$index'));
      Finder paper(int index) => find.byKey(ValueKey('page-$index'));
      FreezeController snapshot(int index) => tester
          .widget<FreezeView>(
            find.descendant(
              of: paper(index),
              matching: find.byType(FreezeView),
            ),
          )
          .controller;
      TextField field(int index) => tester.widget<TextField>(editor(index));

      await tester.runAsync(() async {
        await tester.pumpWidget(const DocumentEditorApp());
        await waitForFrozen(snapshot(1));
      });
      await tester.pump();
      final firstSnapshot = snapshot(0);
      expect(
        find.descendant(of: paper(1), matching: find.byType(RawImage)),
        findsOneWidget,
      );

      await tester.tap(editor(0));
      await tester.pump();
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'first revised',
          selection: TextSelection.collapsed(offset: 5),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        action(1).hitTestable(),
        230,
        scrollable: scrollable,
      );
      await tester.runAsync(() async {
        await tester.tap(action(1));
        await tester.pump();
        await waitForFrozen(firstSnapshot);
      });
      await tester.pump();
      expect(field(1).focusNode!.hasFocus, isTrue);
      expect(snapshot(1).phase, FreezePhase.live);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'second draft',
          selection: TextSelection(baseOffset: 1, extentOffset: 4),
        ),
      );

      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        action(0).hitTestable(),
        -250,
        scrollable: scrollable,
      );
      await tester.tap(action(0));
      await tester.pump();
      await tester.pump();
      expect(field(0).focusNode!.hasFocus, isTrue);
      expect(field(0).controller!.text, 'first revised');
      expect(
        field(0).controller!.selection,
        const TextSelection.collapsed(offset: 5),
      );
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'first! revised',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );

      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        action(1).hitTestable(),
        230,
        scrollable: scrollable,
      );
      await tester.tap(action(1));
      await tester.pump();
      await tester.pump();
      expect(field(1).focusNode!.hasFocus, isTrue);
      expect(field(1).controller!.text, 'second draft');
      expect(
        field(1).controller!.selection,
        const TextSelection(baseOffset: 1, extentOffset: 4),
      );
    },
  );

  testWidgets('the compact layout keeps the editor inside its page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 670);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const DocumentEditorApp());
    expect(find.byKey(const ValueKey('editor-0')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
