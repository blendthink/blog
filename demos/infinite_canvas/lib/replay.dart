import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'viewport.dart';

typedef ReplayResult = ({
  Duration prepareTotal,
  Duration prepareP95,
  Duration intervalP95,
});

const _recording = bool.fromEnvironment('CANVAS_RECORDING');

Future<ReplayResult> replayCanvas(
  Size viewport,
  void Function(CanvasCamera) move, {
  String? recordingLabel,
}) async {
  final overview = math
      .min(viewport.width / boardSize.width, viewport.height / boardSize.height)
      .clamp(minZoom, .55)
      .toDouble();
  final preparation = <Duration>[];
  final intervals = <Duration>[];
  int? recordingStart;

  // Exercise the entire path once in each mode before sampling any frames.
  for (final steps in [24, 90]) {
    Duration? previous;
    for (var index = 0; index <= steps; index++) {
      final progress = index / steps;
      final pullBack = math.sin(math.pi * progress);
      final sample = await _step(() {
        if (_recording && steps == 90 && index == 0) {
          recordingStart = DateTime.now().microsecondsSinceEpoch;
        }
        move((
          center: Offset(-92 + 360 * math.sin(2 * math.pi * progress), -66),
          zoom: .62 + (overview - .62) * pullBack,
        ));
      });
      if (steps == 90) {
        preparation.add(sample.work);
        if (previous != null) intervals.add(sample.timestamp - previous);
      }
      previous = sample.timestamp;
    }
  }
  if (_recording && recordingLabel != null) {
    debugPrintSynchronously(
      'CANVAS_REPLAY $recordingLabel $recordingStart ${intervals.map((gap) => gap.inMicroseconds).join(',')}',
    );
  }
  return (
    prepareTotal: preparation.fold(
      Duration.zero,
      (total, sample) => total + sample,
    ),
    prepareP95: _p95(preparation),
    intervalP95: _p95(intervals),
  );
}

Future<({Duration timestamp, Duration work})> _step(VoidCallback move) {
  final scheduler = SchedulerBinding.instance;
  final result = Completer<({Duration timestamp, Duration work})>();
  scheduler.scheduleFrameCallback((timestamp) {
    final clock = Stopwatch()..start();
    try {
      move();
      scheduler.addPostFrameCallback((_) {
        result.complete((timestamp: timestamp, work: clock.elapsed));
      });
    } catch (error, stack) {
      result.completeError(error, stack);
    }
  });
  return result.future;
}

Duration _p95(List<Duration> samples) {
  samples.sort();
  return samples[(samples.length * .95).ceil() - 1];
}
