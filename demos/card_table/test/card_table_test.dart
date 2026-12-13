import 'dart:async';

import 'package:card_table_demo/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeze_frame/freeze_frame.dart';
import 'package:material_ui/material_ui.dart';

FreezeController controllerFor(WidgetTester tester, Finder card) => tester
    .widget<FreezeView>(
      find.descendant(of: card, matching: find.byType(FreezeView)),
    )
    .controller;

Future<void> waitForFrozen(FreezeController controller) async {
  if (controller.phase == FreezePhase.frozen) return;
  final ready = Completer<void>();
  void onChange() {
    if (controller.phase == FreezePhase.frozen && !ready.isCompleted) {
      ready.complete();
    }
  }

  controller.addListener(onChange);
  try {
    await ready.future.timeout(const Duration(seconds: 5));
  } finally {
    controller.removeListener(onChange);
  }
}

void main() {
  testWidgets('only the selected card thaws, then it moves to the table', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1120, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final beacon = find.byKey(const ValueKey('hand-beacon'));
    final dawn = find.byKey(const ValueKey('hand-dawn'));
    final draggable = find.byKey(const ValueKey('drag-beacon'));

    await tester.runAsync(() async {
      await tester.pumpWidget(const CardTableApp());
      await Future.wait([
        waitForFrozen(controllerFor(tester, beacon)),
        waitForFrozen(controllerFor(tester, dawn)),
      ]);
    });
    await tester.pump();
    expect(
      find.descendant(of: beacon, matching: find.byType(RawImage)),
      findsOneWidget,
    );
    expect(draggable, findsNothing);

    await tester.tap(beacon);
    await tester.pump();
    expect(draggable, findsOneWidget);
    expect(controllerFor(tester, beacon).phase, FreezePhase.live);
    expect(controllerFor(tester, dawn).phase, FreezePhase.frozen);

    await tester.tap(dawn);
    await tester.pump();
    expect(find.byKey(const ValueKey('drag-dawn')), findsOneWidget);
    await tester.runAsync(() => waitForFrozen(controllerFor(tester, beacon)));
    await tester.pump();

    await tester.tap(beacon);
    await tester.pump();
    final start = tester.getCenter(beacon);
    final finish = tester.getCenter(find.byKey(const Key('play-area')));
    await tester.dragFrom(start, const Offset(94, 0));
    await tester.pump();
    expect(find.byKey(const ValueKey('played-beacon')), findsNothing);
    expect(draggable, findsOneWidget);

    await tester.dragFrom(start, finish - start);
    await tester.pump();
    expect(beacon, findsNothing);
    expect(find.byKey(const ValueKey('played-beacon')), findsOneWidget);
    expect(controllerFor(tester, dawn).phase, FreezePhase.frozen);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const Key('return-cards')));
      await tester.pump();
      await waitForFrozen(controllerFor(tester, beacon));
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('played-beacon')), findsNothing);
    expect(controllerFor(tester, beacon).phase, FreezePhase.frozen);
  });

  testWidgets('the compact layout allows changing the waiting display', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const CardTableApp());
    await tester.tap(find.byKey(const Key('freeze-waiting')));
    await tester.pump();
    final card = find.byKey(const ValueKey('hand-beacon'));
    expect(controllerFor(tester, card).phase, FreezePhase.live);
    expect(tester.takeException(), isNull);
  });
}
