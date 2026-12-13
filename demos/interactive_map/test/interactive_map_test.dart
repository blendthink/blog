import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freeze_frame/freeze_frame.dart';
import 'package:interactive_map_demo/main.dart';
import 'package:material_ui/material_ui.dart';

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
  testWidgets(
    'a frozen map pans and zooms, and tapping a marker thaws only that marker',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1120, 760);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final viewport = find.byKey(const Key('map-viewport'));
      final background = find.byKey(const Key('map-background'));
      Finder marker(String name) => find.byKey(ValueKey('marker-$name'));
      FreezeController controllerOf(Finder child) => tester
          .widget<FreezeView>(
            find.descendant(of: child, matching: find.byType(FreezeView)),
          )
          .controller;

      await tester.runAsync(() async {
        await tester.pumpWidget(const InteractiveMapApp());
        await tester.pump();
        await Future.wait([
          waitForFrozen(tester.widget<FreezeView>(background).controller),
          waitForFrozen(controllerOf(marker('park'))),
          waitForFrozen(controllerOf(marker('bridge'))),
          waitForFrozen(controllerOf(marker('deck'))),
          waitForFrozen(controllerOf(marker('garden'))),
          waitForFrozen(controllerOf(marker('landing'))),
        ]);
      });
      await tester.pump();
      expect(
        find.descendant(of: background, matching: find.byType(RawImage)),
        findsOneWidget,
      );

      final camera = tester
          .widget<InteractiveViewer>(viewport)
          .transformationController!;
      final initial = camera.value.clone();
      await tester.dragFrom(
        tester.getCenter(viewport) - const Offset(112, 0),
        const Offset(44, 32),
      );
      await tester.pumpAndSettle();
      expect(camera.value.getTranslation(), isNot(initial.getTranslation()));

      final zoomBefore = camera.value.entry(0, 0);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(viewport),
          kind: PointerDeviceKind.mouse,
          scrollDelta: const Offset(0, -120),
        ),
      );
      await tester.pumpAndSettle();
      expect(camera.value.entry(0, 0), greaterThan(zoomBefore));
      expect(
        tester.widget<FreezeView>(background).controller.phase,
        FreezePhase.frozen,
      );

      await tester.tap(find.byTooltip('全体表示'));
      await tester.pumpAndSettle();
      final beforeSelection = camera.value.clone();
      final park = controllerOf(marker('park'));
      final bridge = controllerOf(marker('bridge'));
      await tester.tap(marker('park'));
      await tester.pump();
      expect(park.phase, FreezePhase.live);
      expect(bridge.phase, FreezePhase.frozen);
      expect(
        tester.widget<Text>(find.byKey(const Key('place-title'))).data,
        'くすのき公園',
      );
      expect(camera.value.storage, orderedEquals(beforeSelection.storage));

      await tester.runAsync(() async {
        await tester.tap(marker('bridge'));
        await tester.pump();
        await waitForFrozen(park);
      });
      await tester.pump();
      expect(park.phase, FreezePhase.frozen);
      expect(bridge.phase, FreezePhase.live);
      expect(
        tester.widget<FreezeView>(background).controller.phase,
        FreezePhase.frozen,
      );

      for (var step = 0; step < 8 && camera.value.entry(0, 0) < 1; step++) {
        await tester.tap(find.byTooltip('拡大'));
        await tester.pumpAndSettle();
      }
      expect(camera.value.entry(0, 0), greaterThanOrEqualTo(1));
      expect(park.phase, FreezePhase.live);
      expect(bridge.phase, FreezePhase.live);
      expect(
        tester.widget<FreezeView>(background).controller.phase,
        FreezePhase.frozen,
      );

      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('全体表示'));
        await tester.pump();
        await waitForFrozen(park);
      });
      await tester.pumpAndSettle();
      expect(bridge.phase, FreezePhase.live);
      expect(camera.value.storage, orderedEquals(beforeSelection.storage));

      await tester.tap(find.byKey(const Key('freeze-map')));
      await tester.pump();
      expect(
        tester.widget<FreezeView>(background).controller.phase,
        FreezePhase.live,
      );
      expect(park.phase, FreezePhase.live);
      expect(
        tester.widget<Text>(find.byKey(const Key('place-title'))).data,
        'アーチ橋',
      );
    },
  );

  testWidgets('a compact layout keeps the map and location list available', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 670);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(const InteractiveMapApp());
    expect(find.byKey(const Key('map-viewport')), findsOneWidget);
    expect(find.text('くすのき公園'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
