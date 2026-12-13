import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

Future<ui.Image> captureWidget(
  Widget widget,
  Size size,
  double pixelRatio,
) async {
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
