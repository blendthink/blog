import 'dart:async';
import 'dart:math' as math;

import 'package:freeze_frame/freeze_frame.dart';
import 'package:material_ui/material_ui.dart';

import 'star_card.dart';

void main() => runApp(const CardTableApp());

const _night = Color(0xff0d1524);
const _panel = Color(0xff142137);
const _border = Color(0xff344660);
const _muted = Color(0xffb2bfd4);
const _mint = Color(0xff96f0d5);

class CardTableApp extends StatelessWidget {
  const CardTableApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '星図カード',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: _mint,
        brightness: Brightness.dark,
        surface: _night,
      ),
      scaffoldBackgroundColor: _night,
      useMaterial3: true,
    ),
    home: const _Table(),
  );
}

class _Table extends StatefulWidget {
  const _Table();

  @override
  State<_Table> createState() => _TableState();
}

class _TableState extends State<_Table> {
  final _snapshots = {
    for (final card in StarCard.values) card: FreezeController(),
  };
  final _handScroll = ScrollController();
  late final _snapshotUpdates = Listenable.merge(_snapshots.values);
  final _played = <StarCard>[];
  final _failed = <StarCard>{};
  StarCard? _selected;
  bool _freezeIdle = true;
  bool _dragging = false;
  bool _syncRequested = false;
  bool _syncing = false;
  bool _refreshScheduled = false;
  double? _ratio;

  Iterable<StarCard> get _hand =>
      StarCard.values.where((card) => !_played.contains(card));

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_refreshSnapshots);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (_ratio == ratio) return;
    _ratio = ratio;
    _refreshSnapshots();
  }

  void _refreshSnapshots() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted || !_freezeIdle) return;
      for (final controller in _snapshots.values) {
        controller.thaw();
      }
      _queueFreeze();
    });
    binding.ensureVisualUpdate();
  }

  void _queueFreeze() {
    _syncRequested = true;
    if (!_syncing) unawaited(_freezeWaitingCards());
  }

  Future<void> _freezeWaitingCards() async {
    _syncing = true;
    try {
      while (mounted && _syncRequested) {
        _syncRequested = false;
        if (!_freezeIdle) break;
        for (final card in StarCard.values) {
          if (!mounted || !_freezeIdle) break;
          if (card == _selected || _played.contains(card)) continue;
          final controller = _snapshots[card]!;
          if (controller.phase != FreezePhase.live) continue;
          final direction = Directionality.of(context);
          try {
            final frozen = await controller.freeze(
              () => captureOffscreen(
                Directionality(
                  textDirection: direction,
                  child: StarCardFace(card: card),
                ),
                size: cardSize,
                pixelRatio: _ratio!,
              ),
            );
            if (mounted && frozen && _failed.contains(card)) {
              setState(() => _failed.remove(card));
            }
          } catch (_) {
            if (mounted) setState(() => _failed.add(card));
          }
        }
      }
    } finally {
      _syncing = false;
    }
  }

  void _setFreezeIdle(bool value) {
    setState(() {
      _freezeIdle = value;
      _failed.clear();
    });
    if (value) {
      _queueFreeze();
    } else {
      for (final controller in _snapshots.values) {
        controller.thaw();
      }
    }
  }

  void _select(StarCard card) {
    if (_dragging || _selected == card) return;
    _snapshots[card]!.thaw();
    setState(() => _selected = card);
    _queueFreeze();
  }

  bool _canPlay(StarCard card) => card == _selected && !_played.contains(card);

  void _play(StarCard card) {
    if (!_canPlay(card)) return;
    setState(() {
      _played.add(card);
      _selected = null;
      _dragging = false;
    });
  }

  void _returnCards() {
    if (_dragging) return;
    setState(() {
      _played.clear();
      _selected = null;
    });
    _queueFreeze();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refreshSnapshots);
    _handScroll.dispose();
    for (final controller in _snapshots.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Widget _handCard(StarCard card) {
    final selected = _selected == card;
    final controller = _snapshots[card]!;
    final face = StarCardFace(card: card);
    final tile = ListenableBuilder(
      listenable: controller,
      child: FreezeView(controller: controller, child: face),
      builder: (context, artwork) => Semantics(
        selected: selected,
        button: true,
        label:
            '${card.title}、${switch (controller.phase) {
              FreezePhase.live => selected ? '選択中' : 'ライブ表示',
              FreezePhase.capturing => '画像を生成中',
              FreezePhase.frozen => '凍結中',
            }}',
        child: Material(
          type: MaterialType.transparency,
          borderRadius: cardRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('hand-${card.name}'),
            onTap: () => _select(card),
            child: SizedBox.fromSize(
              size: cardSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(child: artwork!),
                  if (controller.phase == FreezePhase.frozen)
                    const Positioned(
                      top: 9,
                      right: 9,
                      child: Icon(Icons.lock_outline, size: 16, color: _muted),
                    ),
                  if (selected)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: cardRadius,
                        border: Border.fromBorderSide(
                          BorderSide(color: _mint, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!selected) return tile;
    return Draggable<StarCard>(
      key: ValueKey('drag-${card.name}'),
      data: card,
      maxSimultaneousDrags: 1,
      onDragStarted: () => setState(() => _dragging = true),
      onDragEnd: (_) {
        if (mounted && _dragging) setState(() => _dragging = false);
      },
      feedback: Material(
        color: _panel,
        elevation: 14,
        borderRadius: cardRadius,
        clipBehavior: Clip.antiAlias,
        child: face,
      ),
      childWhenDragging: Opacity(opacity: .38, child: tile),
      child: tile,
    );
  }

  Widget _arena() => DragTarget<StarCard>(
    key: const Key('play-area'),
    onWillAcceptWithDetails: (details) => _canPlay(details.data),
    onAcceptWithDetails: (details) => _play(details.data),
    builder: (context, candidates, _) => AnimatedContainer(
      duration: const Duration(milliseconds: 130),
      decoration: BoxDecoration(
        color: candidates.isEmpty
            ? const Color(0xff101c2e)
            : const Color(0xff183b44),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: candidates.isEmpty ? _border : _mint),
      ),
      child: LayoutBuilder(
        builder: (context, bounds) => SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0, bounds.maxHeight - 28),
            ),
            child: Center(
              child: _played.isEmpty
                  ? const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_to_photos_outlined,
                          color: _mint,
                          size: 30,
                        ),
                        SizedBox(height: 12),
                        Text('ここにカードをドロップ', style: TextStyle(color: _muted)),
                      ],
                    )
                  : Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final card in _played)
                          StarCardFace(
                            key: ValueKey('played-${card.name}'),
                            card: card,
                          ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _handStatus() => ListenableBuilder(
    listenable: _snapshotUpdates,
    builder: (context, _) {
      final frozen = _hand
          .where((card) => _snapshots[card]!.phase == FreezePhase.frozen)
          .length;
      return Text(
        '手札 ${_hand.length}枚 · 凍結 ${frozen}枚',
        style: const TextStyle(color: _muted),
      );
    },
  );

  Widget _handRow() => SizedBox(
    height: cardSize.height + 16,
    child: _hand.isEmpty
        ? const Align(
            alignment: Alignment.centerLeft,
            child: Text('すべてのカードを場に出しました', style: TextStyle(color: _muted)),
          )
        : Scrollbar(
            controller: _handScroll,
            child: SingleChildScrollView(
              controller: _handScroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                children: [
                  for (final card in _hand)
                    Padding(
                      key: ValueKey(card),
                      padding: const EdgeInsets.only(right: 10),
                      child: _handCard(card),
                    ),
                ],
              ),
            ),
          ),
  );

  Widget _header() {
    const title = Text(
      '星図カード',
      style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800),
    );
    final toggle = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('待機札を凍結', style: TextStyle(color: _muted)),
        const SizedBox(width: 10),
        Switch(
          key: const Key('freeze-waiting'),
          value: _freezeIdle,
          onChanged: _setFreezeIdle,
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        return Flex(
          direction: bounds.maxWidth < 500 ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: bounds.maxWidth < 500
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [title, toggle],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, viewport) => SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: SizedBox(
                height: math.max(650, viewport.maxHeight),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    viewport.maxWidth < 600 ? 16 : 28,
                    14,
                    viewport.maxWidth < 600 ? 16 : 28,
                    12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(),
                      Text(
                        _selected == null
                            ? '手札からカードを選ぶとドラッグできます。'
                            : '${_selected!.title}を場へドラッグ',
                        style: const TextStyle(color: _muted),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'プレイエリア · ${_played.length}枚',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextButton(
                            key: const Key('return-cards'),
                            onPressed: _played.isEmpty || _dragging
                                ? null
                                : _returnCards,
                            child: const Text('手札に戻す'),
                          ),
                        ],
                      ),
                      Expanded(child: _arena()),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _handStatus(),
                          TextButton(
                            onPressed: _selected == null || _dragging
                                ? null
                                : () => _play(_selected!),
                            child: const Text('場に出す'),
                          ),
                        ],
                      ),
                      if (_failed.isNotEmpty && _freezeIdle)
                        Text(
                          '一部のカードはライブ表示中',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      _handRow(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
