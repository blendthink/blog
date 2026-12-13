import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Captures a mounted [RepaintBoundary] after its paint phase.
Future<ui.Image> capturePaintedBoundary(
  GlobalKey key, {
  required double pixelRatio,
}) {
  final boundary = key.currentContext?.findRenderObject();
  if (boundary is! RenderRepaintBoundary || !boundary.attached) {
    throw StateError('The key must identify a mounted RepaintBoundary.');
  }
  _validateDimensions(boundary.size, pixelRatio);
  return boundary.toImage(pixelRatio: pixelRatio);
}

/// Captures a visual-only widget in a separate tree with a fixed logical size.
///
/// Provide the inherited values it needs, such as Directionality and text
/// styles, in the supplied widget. Ownership of the image goes to the caller.
Future<ui.Image> captureOffscreen(
  Widget widget, {
  required Size size,
  required double pixelRatio,
}) async {
  _validateDimensions(size, pixelRatio);
  final boundary = RenderRepaintBoundary();
  final pipeline = PipelineOwner()..rootNode = boundary;
  final focus = FocusManager();
  final build = BuildOwner(focusManager: focus);
  final layer = OffsetLayer()..attach(pipeline);
  RenderObjectToWidgetElement<RenderBox>? root;

  try {
    root = RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
      child: widget,
    ).attachToRenderTree(build);
    boundary.layout(BoxConstraints.tight(size));
    boundary.scheduleInitialPaint(layer);
    pipeline.flushLayout();
    pipeline.flushCompositingBits();
    pipeline.flushPaint();
    return await boundary.toImage(pixelRatio: pixelRatio);
  } finally {
    if (root != null) {
      RenderObjectToWidgetAdapter<RenderBox>(container: boundary)
          .attachToRenderTree(build, root);
      build.buildScope(root);
      build.finalizeTree();
    }
    pipeline.rootNode = null;
    layer.detach();
    boundary.dispose();
    pipeline.dispose();
    focus.dispose();
  }
}

void _validateDimensions(Size size, double pixelRatio) {
  if (size.isEmpty || !size.isFinite) {
    throw ArgumentError.value(size, 'size', 'Must be finite and positive.');
  }
  if (!pixelRatio.isFinite || pixelRatio <= 0) {
    throw ArgumentError.value(
      pixelRatio,
      'pixelRatio',
      'Must be finite and positive.',
    );
  }
}
