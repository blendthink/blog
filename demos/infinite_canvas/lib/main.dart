import 'package:material_ui/material_ui.dart';
import 'package:freeze_frame/freeze_frame.dart';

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
  final _camera = ValueNotifier<CanvasCamera>(homeCamera);
  final _text = TextEditingController(text: '描画の比較');
  final _editorFocus = FocusNode();
  final _edits = <TileId, _Tile>{};
  final _snapshots = <TileId, FreezeController>{};
  TileId _selected = _homeTile;
  TileId? _failed;

  _Tile _tile(TileId id) =>
      _edits[id] ??
      (
        title: switch (id) {
          (x: 0, y: 0) => '描画の比較',
          (x: -1, y: 0) => '下書き',
          (x: 1, y: 0) => '配色メモ',
          _ => 'タイル ${id.x}, ${id.y}',
        },
        color: (id.x * 3 + id.y * 2) % _colors.length,
      );

  FreezePhase get _phase => _snapshots[_selected]?.phase ?? FreezePhase.live;

  void _select(TileId id) {
    if (_selected == id) return;
    _editorFocus.unfocus();
    setState(() {
      _selected = id;
      _text.text = _tile(id).title;
    });
  }

  void _edit({String? title, int? color}) {
    if (_phase != FreezePhase.live) return;
    final tile = _tile(_selected);
    setState(
      () => _edits[_selected] = (
        title: title ?? tile.title,
        color: color ?? tile.color,
      ),
    );
  }

  Future<void> _freezeSelected() async {
    if (_phase != FreezePhase.live) return;
    final id = _selected;
    final tile = _tile(id);
    final controller = _snapshots.putIfAbsent(id, FreezeController.new);
    final direction = Directionality.of(context);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    _editorFocus.unfocus();
    final pending = controller.freeze(
      () => captureOffscreen(
        Directionality(
          textDirection: direction,
          child: _TileFace(id: id, tile: tile),
        ),
        size: tileSize,
        pixelRatio: ratio,
      ),
    );
    setState(() {
      if (_failed == id) _failed = null;
    });
    try {
      await pending;
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = id);
    }
  }

  Future<void> _thawAndEdit() async {
    final id = _selected;
    setState(() => _snapshots[id]?.thaw());
    await WidgetsBinding.instance.endOfFrame;
    if (mounted && _selected == id && _phase == FreezePhase.live) {
      _editorFocus.requestFocus();
    }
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
    final snapshot = _snapshots[id];
    final selected = id == _selected;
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
              if (snapshot?.phase == FreezePhase.frozen)
                const Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(Icons.lock_outline, color: _accent, size: 17),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _inspector() {
    final phase = _phase;
    final size = _snapshots[_selected]?.pixelSize;
    final disabled = phase != FreezePhase.live;
    final tile = _tile(_selected);
    final detail = switch (phase) {
      FreezePhase.live => _failed == _selected ? '画像を生成できませんでした' : '編集中',
      FreezePhase.capturing => '画像を生成中',
      FreezePhase.frozen =>
        '凍結中 · ${size!.width.toInt()} × ${size.height.toInt()} px',
    };
    return Material(
      color: _paper,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'タイル ${_selected.x}, ${_selected.y}',
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(detail, style: const TextStyle(color: _accent)),
            const SizedBox(height: 16),
            TextField(
              key: const Key('tile-title'),
              controller: _text,
              focusNode: _editorFocus,
              enabled: !disabled,
              maxLength: 32,
              decoration: const InputDecoration(
                labelText: 'タイトル',
                border: OutlineInputBorder(),
                counterText: '',
              ),
              onChanged: (text) => _edit(title: text),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 4,
              children: [
                for (var i = 0; i < _colors.length; i++)
                  IconButton(
                    tooltip: _colorLabels[i],
                    onPressed: disabled ? null : () => _edit(color: i),
                    icon: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: _colors[i],
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: tile.color == i
                              ? _accent
                              : const Color(0xffccd5ce),
                          width: 2,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('toggle-freeze'),
              onPressed: switch (phase) {
                FreezePhase.live => _freezeSelected,
                FreezePhase.capturing => null,
                FreezePhase.frozen => _thawAndEdit,
              },
              icon: Icon(
                phase == FreezePhase.frozen
                    ? Icons.edit_outlined
                    : Icons.lock_outline,
              ),
              label: Text(phase == FreezePhase.frozen ? '解凍して編集' : 'タイルを凍結'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const title = Text(
                  '無限キャンバス',
                  style: TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 24,
                  ),
                );
                const instructions = Text(
                  'ドラッグで移動 · ホイール／ピンチで拡大縮小',
                  style: TextStyle(color: Color(0xff48606b), fontSize: 13),
                );
                return constraints.maxWidth < 650
                    ? const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [title, instructions],
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [title, instructions],
                      );
              },
            ),
          ),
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
                          CanvasViewport(
                            key: const Key('canvas'),
                            camera: _camera,
                            tile: _buildTile,
                          ),
                          Positioned(
                            left: 16,
                            bottom: 14,
                            child: _ZoomBar(camera: _camera),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: wide ? 294 : null,
                      height: wide
                          ? null
                          : (bounds.maxHeight * 0.53)
                                .clamp(0.0, 275.0)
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
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (tile.title != 'タイル ${id.x}, ${id.y}')
            Text(
              '${id.x}, ${id.y}',
              style: const TextStyle(
                inherit: false,
                color: Color(0xff42575a),
                fontSize: 11,
              ),
            ),
          const Spacer(),
          Text(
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
        ],
      ),
    ),
  );
}
