import 'dart:js_interop';

import 'package:flutter/widgets.dart';

@JS('performance.mark')
external void mark(String name);

@JS('requestAnimationFrame')
external void requestAnimationFrame(JSFunction callback);

@JS('parent.postMessage')
external void postToParent(String message, String targetOrigin);

const title = 'Flutter の描画を試す';
const introduction = 'ボタンを押すとデモが起動します。操作するたびに Flutter の Widget が更新されます。';

void afterPaint(VoidCallback callback) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    requestAnimationFrame(
      ((double _) {
        requestAnimationFrame(((double _) => callback()).toJS);
      }).toJS,
    );
  });
}

void main() {
  final demoOnly = Uri.base.queryParameters['demo'] == '1';
  runApp(
    WidgetsApp(
      color: const Color(0xffffffff),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => ColoredBox(
        color: const Color(0xffffffff),
        child: DefaultTextStyle(
          style: const TextStyle(color: Color(0xff202124), fontSize: 16),
          child: demoOnly
              ? const Center(child: Demo(embedded: true))
              : const Article(),
        ),
      ),
    ),
  );
}

class Article extends StatefulWidget {
  const Article({super.key});

  @override
  State<Article> createState() => _ArticleState();
}

class _ArticleState extends State<Article> {
  bool showDemo = false;

  @override
  void initState() {
    super.initState();
    afterPaint(() => mark('article-visible'));
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(title, style: TextStyle(fontSize: 30)),
        const SizedBox(height: 12),
        const Text(introduction),
        const SizedBox(height: 16),
        if (showDemo)
          const Demo()
        else
          DemoButton(
            onActivate: () {
              mark('demo-requested');
              setState(() => showDemo = true);
            },
            label: 'デモを起動',
          ),
      ],
    ),
  );
}

class Demo extends StatefulWidget {
  const Demo({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  int count = 0;

  @override
  void initState() {
    super.initState();
    afterPaint(() {
      if (!mounted) return;
      mark('demo-ready');
      if (widget.embedded) postToParent('demo-ready', Uri.base.origin);
    });
  }

  @override
  Widget build(BuildContext context) => DemoButton(
    onActivate: () {
      setState(() => count++);
      afterPaint(() => mark('demo-interaction'));
    },
    label: '更新回数 $count',
  );
}

class DemoButton extends StatefulWidget {
  const DemoButton({super.key, required this.label, required this.onActivate});

  final String label;
  final VoidCallback onActivate;

  @override
  State<DemoButton> createState() => _DemoButtonState();
}

class _DemoButtonState extends State<DemoButton> {
  bool showFocus = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: FocusableActionDetector(
      onShowFocusHighlight: (show) => setState(() => showFocus = show),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            widget.onActivate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        onTap: widget.onActivate,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xffedf2fa),
            border: Border.all(
              width: 2,
              color: Color(showFocus ? 0xff244480 : 0xff8295ad),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(widget.label),
          ),
        ),
      ),
    ),
  );
}
