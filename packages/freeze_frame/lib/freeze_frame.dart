import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

export 'src/capture.dart';

/// The presentation state of one region.
enum FreezePhase { live, capturing, frozen }

/// Owns the captured image and any pending request for one region.
///
/// Keep each region's editable state in its model. Call [thaw] before changing
/// content, logical size, or capture pixel ratio so an outdated capture cannot
/// replace the live view. Dispose the controller when the region is removed.
class FreezeController extends ChangeNotifier {
  ui.Image? _image;
  Completer<bool>? _pending;
  bool _disposed = false;

  FreezePhase get phase => switch ((_image, _pending)) {
    (final ui.Image _, _) => FreezePhase.frozen,
    (_, final Completer<bool> _) => FreezePhase.capturing,
    _ => FreezePhase.live,
  };

  /// The dimensions in physical pixels of the current snapshot, if frozen.
  Size? get pixelSize {
    final image = _image;
    return image == null
        ? null
        : Size(image.width.toDouble(), image.height.toDouble());
  }

  /// Captures the live region and transfers ownership of the image here.
  ///
  /// Concurrent callers join the current request. An existing image is reused
  /// until [thaw] is called. The future resolves to false when the request is
  /// canceled by thawing or disposal. Capture errors leave the view live and
  /// are returned to callers through the future.
  Future<bool> freeze(Future<ui.Image> Function() capture) {
    if (_disposed) throw StateError('The freeze controller has been disposed.');
    if (_image != null) return Future.value(true);
    final pending = _pending;
    if (pending != null) return pending.future;

    final request = Completer<bool>();
    _pending = request;
    notifyListeners();
    unawaited(_completeCapture(request, capture));
    return request.future;
  }

  Future<void> _completeCapture(
    Completer<bool> request,
    Future<ui.Image> Function() capture,
  ) async {
    if (!identical(_pending, request)) return;
    ui.Image image;
    try {
      image = await capture();
    } catch (error, stack) {
      if (!identical(_pending, request)) return;
      _pending = null;
      request.completeError(error, stack);
      notifyListeners();
      return;
    }
    if (!identical(_pending, request)) {
      image.dispose();
      return;
    }

    _pending = null;
    _image = image;
    request.complete(true);
    notifyListeners();
  }

  /// Returns to the live view and discards any finished or pending snapshot.
  void thaw() {
    if (_pending == null && _image == null) return;
    _clear();
    notifyListeners();
  }

  void _clear() {
    _pending?.complete(false);
    _pending = null;
    _image?.dispose();
    _image = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _clear();
    super.dispose();
  }
}

/// Replaces the interactive subtree with the controller's snapshot when frozen.
///
/// Give the view the same logical bounds for live and frozen content. Put
/// gestures that must keep working while frozen on an ancestor. State that
/// must survive thawing belongs above this view, since the live child unmounts
/// while its image is shown.
class FreezeView extends StatelessWidget {
  const FreezeView({super.key, required this.controller, required this.child});

  final FreezeController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    child: child,
    builder: (context, liveChild) {
      final image = controller._image;
      return image == null
          ? liveChild!
          : RawImage(image: image, fit: BoxFit.fill);
    },
  );
}
