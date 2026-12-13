import 'dart:async';
import 'dart:math' as math;

import 'package:freeze_frame/freeze_frame.dart';
import 'package:material_ui/material_ui.dart';

void main() => runApp(const DocumentEditorApp());

const _canvas = Color(0xffeeeee6);
const _paper = Color(0xfffffdf7);
const _ink = Color(0xff26352e);
const _muted = Color(0xff52675b);
const _accent = Color(0xff22634e);
const _line = Color(0xffd9dfd4);
const _paperPadding = 22.0;
const _pageExtent = 416.0;
const _bodyHeight = 230.0;
const _bodyStyle = TextStyle(
  inherit: false,
  fontSize: 16,
  textBaseline: TextBaseline.alphabetic,
  height: 1.7,
  color: _ink,
);

typedef _SnapshotGeometry = ({
  Size size,
  double ratio,
  TextScaler scaler,
  TextDirection direction,
});

class DocumentEditorApp extends StatelessWidget {
  const DocumentEditorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '水辺の観察ノート',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: _accent, surface: _paper),
      scaffoldBackgroundColor: _canvas,
      useMaterial3: true,
    ),
    home: Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, bounds) {
            final wide = bounds.maxWidth >= 850;
            final outline = wide ? 224.0 : 0.0;
            final gutter = wide ? 24.0 : 12.0;
            final width = math.min(
              720.0,
              bounds.maxWidth - outline - gutter * 2,
            );
            return _Workspace(
              showOutline: wide,
              gutter: gutter,
              pageWidth: width,
              geometry: (
                size: Size(width - _paperPadding * 2, _bodyHeight),
                ratio: MediaQuery.devicePixelRatioOf(context),
                scaler: MediaQuery.textScalerOf(context),
                direction: Directionality.of(context),
              ),
            );
          },
        ),
      ),
    ),
  );
}

class _Page {
  _Page(this.title, String initialText)
    : text = TextEditingController(text: initialText);

  final String title;
  final TextEditingController text;
  final focus = FocusNode();
  final bodyScroll = ScrollController();
  final snapshot = FreezeController();
  TextSelection selection = const TextSelection.collapsed(offset: 0);
  double bodyOffset = 0;

  void rememberPosition() {
    if (text.selection.isValid) selection = text.selection;
    if (bodyScroll.hasClients) bodyOffset = bodyScroll.offset;
  }

  void dispose() {
    snapshot.dispose();
    bodyScroll.dispose();
    focus.dispose();
    text.dispose();
  }
}

class _Workspace extends StatefulWidget {
  const _Workspace({
    required this.showOutline,
    required this.gutter,
    required this.pageWidth,
    required this.geometry,
  });

  final bool showOutline;
  final double gutter;
  final double pageWidth;
  final _SnapshotGeometry geometry;

  @override
  State<_Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<_Workspace> {
  final _pages = [
    _Page(
      '出発前のメモ',
      '朝の観察は、遊歩道の入口から始める。水面に日が当たる前に、橋の下の様子を記録したい。\n\n'
          '持ち物：双眼鏡、予備の鉛筆、折りたたみ地図。\n戻る前に、次に見る場所を地図に印をつける。',
    ),
    _Page(
      '橋のたもと',
      '橋の影に沿って、小さな波紋がいくつも広がった。風向きが変わると、水草の向きも揃って変わる。\n\n'
          '観察時刻と、波紋が出た方向を追記する。',
    ),
    _Page(
      '葦の向こう側',
      '東側の葦は背が高く、足元の泥に細い足跡が残っていた。水際と遊歩道から同じ場所をスケッチした。\n\n'
          '足跡の並びを、地図の余白に描いておく。',
    ),
    _Page(
      '午後の光',
      '午後は対岸の色が変わり、離れた木の輪郭が読み取りやすくなった。午前のスケッチと見比べる。\n\n'
          '次回は同じ時刻に対岸からも観察する。',
    ),
    _Page(
      '次回の観察計画',
      '橋、葦、対岸の順で短く歩く。天気と風を記録してから、前回と同じ位置でメモを取る。\n\n'
          '見落としていたことがあれば、ここに追記する。',
    ),
  ];
  final _scroll = ScrollController();
  late final _updates = Listenable.merge(_pages.map((page) => page.snapshot));
  int _active = 0;
  int _activation = 0;
  bool _queued = false;
  bool _capturing = false;
  bool _refreshScheduled = false;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_refreshSnapshots);
    _refreshSnapshots();
  }

  @override
  void didUpdateWidget(covariant _Workspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.geometry != oldWidget.geometry) _refreshSnapshots();
  }

  void _refreshSnapshots() {
    if (_refreshScheduled) return;
    _refreshScheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted) return;
      for (final page in _pages) {
        page.snapshot.thaw();
      }
      _queueSnapshots();
    });
    binding.ensureVisualUpdate();
  }

  void _queueSnapshots() {
    _queued = true;
    if (!_capturing) unawaited(_freezeIdlePages());
  }

  Future<void> _freezeIdlePages() async {
    _capturing = true;
    try {
      while (mounted && _queued) {
        _queued = false;
        for (var index = 0; index < _pages.length; index++) {
          if (!mounted) return;
          final page = _pages[index];
          if (index == _active || page.snapshot.phase != FreezePhase.live)
            continue;
          final geometry = widget.geometry;
          try {
            await page.snapshot.freeze(
              () => captureOffscreen(
                Directionality(
                  textDirection: geometry.direction,
                  child: _PageText(
                    text: page.text.text,
                    offset: page.bodyOffset,
                    scaler: geometry.scaler,
                  ),
                ),
                size: geometry.size,
                pixelRatio: geometry.ratio,
              ),
            );
          } catch (error, stack) {
            debugPrint('Page snapshot failed: $error\n$stack');
          }
        }
      }
    } finally {
      _capturing = false;
    }
  }

  void _editPage(int index) {
    final page = _pages[index];
    if (_active == index) {
      page.focus.requestFocus();
      return;
    }
    final previous = _pages[_active];
    previous.rememberPosition();
    previous.focus.unfocus();
    page.snapshot.thaw();
    page.text.value = page.text.value.copyWith(
      selection: page.selection,
      composing: TextRange.empty,
    );
    setState(() => _active = index);
    _queueSnapshots();
    final activation = ++_activation;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _activation != activation || page.focus.context == null)
        return;
      if (page.bodyScroll.hasClients) {
        final max = page.bodyScroll.position.maxScrollExtent;
        page.bodyScroll.jumpTo(page.bodyOffset.clamp(0.0, max).toDouble());
      }
      page.focus.requestFocus();
    });
  }

  void _jumpToPage(int index) {
    final controller = _scroll;
    if (!controller.hasClients) return;
    final offset = (index * _pageExtent)
        .clamp(0.0, controller.position.maxScrollExtent)
        .toDouble();
    unawaited(
      controller.animateTo(
        offset,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_refreshSnapshots);
    _scroll.dispose();
    for (final page in _pages) {
      page.dispose();
    }
    super.dispose();
  }

  Widget _outline() => Container(
    width: 224,
    decoration: const BoxDecoration(
      color: Color(0xffe7eadf),
      border: Border(right: BorderSide(color: _line)),
    ),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(14, 20, 14, 16),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(10, 6, 10, 12),
          child: Text(
            'ページ',
            style: TextStyle(color: _muted, fontWeight: FontWeight.w700),
          ),
        ),
        for (var index = 0; index < _pages.length; index++)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: TextButton(
              style: TextButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: index == _active ? _accent : _ink,
                backgroundColor: index == _active
                    ? const Color(0xffd4e5d8)
                    : null,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 13,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              onPressed: () => _jumpToPage(index),
              child: Text('${index + 1}  ${_pages[index].title}', maxLines: 1),
            ),
          ),
      ],
    ),
  );

  Widget _pageCard(int index) {
    final page = _pages[index];
    final active = index == _active;
    return Center(
      child: SizedBox(
        width: widget.pageWidth,
        child: Card(
          key: ValueKey('page-$index'),
          margin: const EdgeInsets.fromLTRB(0, 0, 0, 16),
          color: _paper,
          elevation: 0,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: active ? _accent : _line),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.all(_paperPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: ListenableBuilder(
                        listenable: page.snapshot,
                        builder: (context, _) {
                          final status = active
                              ? '編集中'
                              : switch (page.snapshot.phase) {
                                  FreezePhase.frozen => '凍結中',
                                  FreezePhase.capturing => '画像を生成中',
                                  FreezePhase.live => '待機中',
                                };
                          return Text(
                            '${index + 1} / ${_pages.length}  ·  $status',
                            style: const TextStyle(
                              color: _accent,
                              fontWeight: FontWeight.w600,
                            ),
                          );
                        },
                      ),
                    ),
                    if (!active)
                      TextButton(
                        key: ValueKey('edit-$index'),
                        onPressed: () => _editPage(index),
                        child: const Text('編集を再開'),
                      )
                    else
                      const SizedBox(height: 40),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  page.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 24,
                    color: _ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 11),
                const Divider(height: 1, color: _line),
                const SizedBox(height: 13),
                SizedBox(
                  height: _bodyHeight,
                  child: FreezeView(
                    controller: page.snapshot,
                    child: active
                        ? TextField(
                            key: ValueKey('editor-$index'),
                            controller: page.text,
                            focusNode: page.focus,
                            scrollController: page.bodyScroll,
                            selectAllOnFocus: false,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            keyboardType: TextInputType.multiline,
                            style: _bodyStyle,
                            onTapOutside: (_) {},
                            decoration: const InputDecoration.collapsed(
                              hintText: '本文を入力',
                            ),
                          )
                        : _PageText(
                            text: page.text.text,
                            offset: page.bodyOffset,
                            scaler: widget.geometry.scaler,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 4,
          children: [
            const Text(
              '水辺の観察ノート',
              style: TextStyle(
                color: _ink,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
            ListenableBuilder(
              listenable: _updates,
              builder: (context, _) {
                final frozen = _pages
                    .where((page) => page.snapshot.phase == FreezePhase.frozen)
                    .length;
                return Text(
                  '編集中 ${_active + 1}ページ · 凍結 $frozenページ',
                  style: const TextStyle(
                    color: _muted,
                    fontWeight: FontWeight.w600,
                  ),
                );
              },
            ),
          ],
        ),
      ),
      const Divider(height: 1, color: _line),
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showOutline) _outline(),
            Expanded(
              child: Scrollbar(
                controller: _scroll,
                child: ListView.builder(
                  key: const Key('pages'),
                  controller: _scroll,
                  padding: EdgeInsets.fromLTRB(
                    widget.gutter,
                    20,
                    widget.gutter,
                    16,
                  ),
                  itemExtent: _pageExtent,
                  itemCount: _pages.length,
                  itemBuilder: (context, index) => _pageCard(index),
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _PageText extends StatelessWidget {
  const _PageText({
    required this.text,
    required this.offset,
    required this.scaler,
  });

  final String text;
  final double offset;
  final TextScaler scaler;

  @override
  Widget build(BuildContext context) => ClipRect(
    child: OverflowBox(
      minHeight: 0,
      maxHeight: double.infinity,
      alignment: Alignment.topLeft,
      child: Transform.translate(
        offset: Offset(0, -offset),
        child: Text(text, style: _bodyStyle, textScaler: scaler),
      ),
    ),
  );
}
