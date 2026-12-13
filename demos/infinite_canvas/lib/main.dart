import 'dart:async';

import 'package:freeze_frame/freeze_frame.dart';
import 'package:material_ui/material_ui.dart';

import 'replay.dart';
import 'viewport.dart';

void main() => runApp(const InfiniteCanvasApp());

const _ink = Color(0xff16232f);
const _paper = Color(0xfff6f8f5);
const _accent = Color(0xff006c60);
const _selectedStroke = Color(0xff70e9d3);
const _homeTile = (x: 0, y: 0);
const _colors = [
  Color(0xffd2f3df),
  Color(0xfffce6b2),
  Color(0xffe6dcfc),
  Color(0xffdbeafa),
  Color(0xfffbe0da),
];
const _colorLabels = ['ミント', '黄', '紫', '青', 'ピンク'];
const _topics = ['配色', '導線', '文言', 'レイアウト', '調査'];

typedef _Tile = ({String title, int color});

class InfiniteCanvasApp extends StatelessWidget {
  const InfiniteCanvasApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '無限キャンバス',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _accent, surface: _paper),
      scaffoldBackgroundColor: _paper,
      useMaterial3: true,
    ),
    home: const _CanvasDemo(),
  );
}

class _CanvasDemo extends StatefulWidget {
  const _CanvasDemo();

  @override
  State<_CanvasDemo> createState() => _CanvasDemoState();
}

class _CanvasDemoState extends State<_CanvasDemo> {
  final _camera = ValueNotifier<CanvasCamera>((center: Offset.zero, zoom: .62));
  final _text = TextEditingController(text: '描画の比較');
  final _editorFocus = FocusNode();
  final _edits = <TileId, _Tile>{};
  final _snapshots = <TileId, FreezeController>{};
  final _viewport = GlobalKey(debugLabel: 'canvas');
  TileId _selected = _homeTile;
  bool _useImages = false;
  String? _working;
  String? _error;
  ({ReplayResult widgets, ReplayResult images, Duration capture})? _result;

  _Tile _tile(TileId id) =>
      _edits[id] ??
      (
        title: switch (id) {
          (x: 0, y: 0) => '描画の比較',
          (x: -1, y: 0) => '下書き',
          (x: 1, y: 0) => '配色メモ',
          _ => '${_topics[(id.x - id.y) % _topics.length]}のメモ',
        },
        color: (id.x * 3 + id.y * 2) % _colors.length,
      );

  void _select(TileId id) {
    if (_selected == id || _working != null) return;
    final previous = _selected;
    _editorFocus.unfocus();
    setState(() {
      _selected = id;
      _text.text = _tile(id).title;
    });
    if (_useImages && _snapshots[previous]?.phase != FreezePhase.frozen) {
      unawaited(_refreeze(previous));
    }
  }

  void _edit({String? title, int? color}) {
    if (_working != null) return;
    final tile = _tile(_selected);
    _snapshots[_selected]?.thaw();
    setState(
      () => _edits[_selected] = (
        title: title ?? tile.title,
        color: color ?? tile.color,
      ),
    );
  }

  Future<bool> _capture(TileId id, TextDirection direction) {
    final tile = _tile(id);
    final controller = _snapshots.putIfAbsent(id, FreezeController.new);
    return controller.freeze(
      () => captureOffscreen(
        Directionality(
          textDirection: direction,
          child: _TileFace(id: id, tile: tile),
        ),
        size: tileSize,
        pixelRatio: 1,
      ),
    );
  }

  Future<void> _refreeze(TileId id) async {
    try {
      await _capture(id, Directionality.of(context));
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _error = '付箋の画像を更新できませんでした。Widget で表示します。');
    }
  }

  Future<Duration> _prepareImages({bool fresh = false}) async {
    if (fresh) {
      for (final controller in _snapshots.values) {
        controller.thaw();
      }
    }
    final direction = Directionality.of(context);
    final pending = boardTiles
        .where(
          (id) =>
              id != _selected && _snapshots[id]?.phase != FreezePhase.frozen,
        )
        .toList();
    final clock = Stopwatch()..start();
    for (var index = 0; index < pending.length; index++) {
      if (!mounted) return clock.elapsed;
      if (index % 12 == 0) {
        setState(() => _working = '画像を準備中 ${index + 1} / ${pending.length}');
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return clock.elapsed;
      }
      if (!await _capture(pending[index], direction)) {
        throw StateError('Image preparation was interrupted.');
      }
    }
    return clock.elapsed;
  }

  Future<void> _toggleMode() async {
    if (_working != null) return;
    if (_useImages) {
      setState(() => _useImages = false);
      return;
    }
    setState(() {
      _working = '画像を準備中';
      _error = null;
    });
    try {
      await _prepareImages();
      if (mounted) setState(() => _useImages = true);
    } catch (_) {
      if (mounted) setState(() => _error = '画像を準備できませんでした。もう一度試せます。');
    } finally {
      if (mounted) setState(() => _working = null);
    }
  }

  Future<void> _compare() async {
    if (_working != null) return;
    final before = _camera.value;
    _editorFocus.unfocus();
    setState(() {
      _useImages = false;
      _working = '再生中 · すべて Widget';
      _error = null;
      _result = null;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final viewport = _viewport.currentContext?.size;
      if (viewport == null || viewport.isEmpty) return;
      void move(CanvasCamera camera) {
        if (!mounted || _viewport.currentContext?.size != viewport) {
          throw StateError('The replay viewport changed.');
        }
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle == AppLifecycleState.hidden ||
            lifecycle == AppLifecycleState.paused) {
          throw StateError('The replay is not visible.');
        }
        _camera.value = camera;
      }

      final widgets = await replayCanvas(
        viewport,
        move,
        recordingLabel: 'widget',
      );
      if (!mounted) return;
      final capture = await _prepareImages(fresh: true);
      if (!mounted) return;
      setState(() {
        _useImages = true;
        _working = '再生中 · 選んだ一枚以外は画像';
      });
      await WidgetsBinding.instance.endOfFrame;
      final images = await replayCanvas(
        viewport,
        move,
        recordingLabel: 'image',
      );
      if (mounted) {
        setState(
          () => _result = (widgets: widgets, images: images, capture: capture),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = '比較を完了できませんでした。表示サイズを保ったまま再試行できます。');
    } finally {
      if (mounted) {
        _camera.value = before;
        setState(() => _working = null);
      }
    }
  }

  String _describeTiles(List<TileId> visible) {
    final images = _useImages
        ? visible
              .where(
                (id) =>
                    id != _selected &&
                    _snapshots[id]?.phase == FreezePhase.frozen,
              )
              .length
        : 0;
    return '画面内 ${visible.length} 枚 · Widget ${visible.length - images} ・ 画像 $images';
  }

  @override
  void dispose() {
    _camera.dispose();
    _text.dispose();
    _editorFocus.dispose();
    for (final controller in _snapshots.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _buildTile(TileId id) {
    final tile = _tile(id);
    final face = _TileFace(id: id, tile: tile);
    final selected = id == _selected;
    final snapshot = _useImages && !selected ? _snapshots[id] : null;
    return Semantics(
      button: true,
      selected: selected,
      label: tile.title,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey(('tile', id.x, id.y)),
          onTap: () => _select(id),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (snapshot == null)
                face
              else
                FreezeView(controller: snapshot, child: face),
              if (selected)
                const DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    border: Border.fromBorderSide(
                      BorderSide(color: _selectedStroke, width: 3),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inspector() => Material(
    color: _paper,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '選択中の付箋  ${_selected.x}, ${_selected.y} · Widget',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const Key('tile-title'),
            controller: _text,
            focusNode: _editorFocus,
            enabled: _working == null,
            maxLength: 32,
            decoration: const InputDecoration(
              labelText: 'タイトル',
              border: OutlineInputBorder(),
              counterText: '',
              isDense: true,
            ),
            onChanged: (text) => _edit(title: text),
          ),
          Wrap(
            children: [
              for (var i = 0; i < _colors.length; i++)
                IconButton(
                  tooltip: _colorLabels[i],
                  onPressed: _working == null ? () => _edit(color: i) : null,
                  icon: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: _colors[i],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _tile(_selected).color == i
                            ? _accent
                            : const Color(0xffccd5ce),
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  String _milliseconds(Duration duration) =>
      '${(duration.inMicroseconds / 1000).toStringAsFixed(1)} ms';

  String _replayDifference(ReplayResult widgets, ReplayResult images) {
    final difference = widgets.prepareTotal - images.prepareTotal;
    if (difference == Duration.zero) return '今回のパン・ズームでは処理量に差が出ませんでした';
    final change = difference.isNegative ? '増えた' : '減った';
    return '画像を使って$change処理時間  ${_milliseconds(difference.abs())}';
  }

  Widget _controls() {
    final result = _result;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              SizedBox(
                width: 160,
                height: 44,
                child: FilledButton.tonal(
                  key: const Key('compare'),
                  onPressed: _working == null ? _compare : null,
                  child: const Text(
                    '同じ動きで比較',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              SizedBox(
                width: 168,
                height: 44,
                child: TextButton(
                  key: const Key('display-mode'),
                  onPressed: _working == null ? _toggleMode : null,
                  child: Text(
                    _useImages ? '表示：画像 + Widget' : '表示：すべて Widget',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
          if (_working case final status?)
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(22),
              child: Semantics(
                liveRegion: true,
                child: Text(status, maxLines: 1),
              ),
            )
          else if (_error case final error?)
            Semantics(liveRegion: true, child: Text(error)),
          if (_working == null && result != null)
            Semantics(
              liveRegion: true,
              child: Text(
                '${_replayDifference(result.widgets, result.images)}\n'
                '画像を作る時間（最初の一度）  ${_milliseconds(result.capture)}\n'
                '描画準備 p95：Widget ${_milliseconds(result.widgets.prepareP95)} / 画像 ${_milliseconds(result.images.prepareP95)}\n'
                'フレーム間隔 p95：${_milliseconds(result.widgets.intervalP95)} / ${_milliseconds(result.images.intervalP95)}\n'
                '※ 処理時間の差は再生中の描画準備の合計',
                key: const Key('comparison-result'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _controls(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, bounds) {
                final wide = bounds.maxWidth >= 760;
                return Flex(
                  direction: wide ? Axis.horizontal : Axis.vertical,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          IgnorePointer(
                            ignoring: _working != null,
                            child: CanvasViewport(
                              key: _viewport,
                              camera: _camera,
                              tile: _buildTile,
                              describeTiles: _describeTiles,
                            ),
                          ),
                          Positioned(
                            left: 16,
                            bottom: 14,
                            child: ExcludeFocus(
                              excluding: _working != null,
                              child: IgnorePointer(
                                ignoring: _working != null,
                                child: _ZoomBar(camera: _camera),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: wide ? 294 : null,
                      height: wide
                          ? null
                          : (bounds.maxHeight * .32)
                                .clamp(0.0, 130.0)
                                .toDouble(),
                      child: _inspector(),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _ZoomBar extends StatelessWidget {
  const _ZoomBar({required this.camera});

  final ValueNotifier<CanvasCamera> camera;

  void _zoom(double factor) {
    final current = camera.value;
    camera.value = (
      center: current.center,
      zoom: (current.zoom * factor).clamp(minZoom, maxZoom).toDouble(),
    );
  }

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff213148),
    borderRadius: BorderRadius.circular(24),
    child: ValueListenableBuilder(
      valueListenable: camera,
      builder: (context, value, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            color: Colors.white,
            tooltip: '縮小',
            onPressed: value.zoom > minZoom ? () => _zoom(1 / 1.25) : null,
            icon: const Icon(Icons.remove),
          ),
          Text(
            '${(value.zoom * 100).round()}%',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            color: Colors.white,
            tooltip: '拡大',
            onPressed: value.zoom < maxZoom ? () => _zoom(1.25) : null,
            icon: const Icon(Icons.add),
          ),
          IconButton(
            color: Colors.white,
            tooltip: '原点に戻る',
            onPressed: () => camera.value = homeCamera,
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
    ),
  );
}

class _TileFace extends StatelessWidget {
  const _TileFace({required this.id, required this.tile});

  final TileId id;
  final _Tile tile;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _colors[tile.color],
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x290c343c),
                  shape: BoxShape.circle,
                ),
                child: SizedBox(width: 8, height: 8),
              ),
              const SizedBox(width: 5),
              Text(
                '${id.x}, ${id.y}',
                style: const TextStyle(
                  inherit: false,
                  color: Color(0xff42575a),
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Text(
              tile.title.isEmpty ? '無題' : tile.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                inherit: false,
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x230c343c),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              child: Text(
                (id.x + id.y).isEven ? '確認待ち' : 'アイデア',
                style: const TextStyle(
                  inherit: false,
                  color: _ink,
                  fontSize: 9,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
