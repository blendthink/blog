import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'blog_content.dart';

const ogImageWidth = 1200;
const ogImageHeight = 630;

Future<String> writeOgImage(
  BlogArticle article,
  Directory articleDirectory,
  File font,
  Uri avatar,
) async {
  final work = await Directory.systemTemp.createTemp('blog-og-');
  try {
    final svg = File('${work.path}/image.svg');
    final png = File('${work.path}/image.png');
    await svg.writeAsString(_template(article, avatar));
    final result = await Process.run('resvg', [
      '--skip-system-fonts',
      '--use-font-file',
      font.absolute.path,
      svg.path,
      png.path,
    ]);
    if (result.exitCode != 0) {
      throw StateError(
        'OGP rendering failed for ${article.slug}: ${result.stderr}',
      );
    }
    final bytes = await png.readAsBytes();
    final hash = sha256.convert(bytes).toString().substring(0, 16);
    final name = 'og-$hash.png';
    await File('${articleDirectory.path}/$name').writeAsBytes(bytes);
    return '${article.href}$name';
  } finally {
    await work.delete(recursive: true);
  }
}

final _escape = const HtmlEscape(HtmlEscapeMode.element).convert;

String _template(BlogArticle article, Uri avatar) {
  var fontSize = 64;
  var title = _wrapTitle(article.title, fontSize);
  const subtitleSeparator = ' ― ';
  final separator = article.title.indexOf(subtitleSeparator);
  if (separator > 0 && title.length > 1) {
    final main = article.title.substring(0, separator);
    final subtitle = article.title.substring(separator + 1);
    for (var size = fontSize; size >= 52; size -= 4) {
      if (_wrapTitle(main, size).length == 1 &&
          _wrapTitle(subtitle, size).length == 1) {
        fontSize = size;
        title = [main, subtitle];
        break;
      }
    }
  }
  while (title.length > 3 && fontSize > 48) {
    title = _wrapTitle(article.title, fontSize -= 4);
  }
  if (title.length > 3) {
    title = [
      ...title.take(2),
      '${String.fromCharCodes(title[2].runes.take(title[2].runes.length - 1))}…',
    ];
  }
  final lineHeight = fontSize + 22;
  final firstBaseline = 341 - (title.length - 1) * lineHeight / 2;
  return '''
<svg xmlns="http://www.w3.org/2000/svg" width="$ogImageWidth" height="$ogImageHeight" xml:lang="ja">
  <defs>
    <clipPath id="author-avatar"><circle cx="111" cy="550" r="25"/></clipPath>
  </defs>
  <rect width="1200" height="630" fill="#f3f2e9"/>
  <rect x="40" y="40" width="1120" height="550" rx="22" fill="#fffdf6" stroke="#d8ded5" stroke-width="2"/>
  <path d="M86 510H1114" stroke="#d8ded5" stroke-width="2"/>
  <circle cx="102" cy="115" r="13" fill="#15594c"/>
  <image href="$avatar" x="86" y="525" width="50" height="50"
         preserveAspectRatio="xMidYMid slice" clip-path="url(#author-avatar)"/>
  <g font-family="Noto Sans JP" fill="#202c38">
    <text x="129" y="127" font-size="36" font-weight="700">blog.blendthink</text>
    <text x="86" font-size="$fontSize" font-weight="800">
      ${[for (final (index, line) in title.indexed) '<tspan x="86" y="${firstBaseline + index * lineHeight}">${_escape(line)}</tspan>'].join()}
    </text>
    <text x="151" y="560" font-size="27" fill="#425665">おかやまん</text>
    <text x="1114" y="560" text-anchor="end" font-size="27" fill="#425665">${_escape(article.published)}</text>
  </g>
</svg>
''';
}

List<String> _wrapTitle(String title, int fontSize) {
  final maxUnits = 1010 / fontSize;
  final lines = <String>[];
  var line = '';
  var units = 0.0;
  // Keep Latin words together, and allow wrapping between Japanese characters.
  final parts = RegExp(r'[\x21-\x7e]+|\s+|.', unicode: true).allMatches(title);
  for (final match in parts) {
    final part = match[0]!;
    final width = part.runes.fold(0.0, (sum, rune) => sum + _textWidth(rune));
    if (units + width > maxUnits && line.trim().isNotEmpty) {
      lines.add(line.trimRight());
      line = '';
      units = 0;
    }
    if (line.isEmpty && part.trim().isEmpty) continue;
    if (width > maxUnits) {
      for (final rune in part.runes) {
        final charWidth = _textWidth(rune);
        if (units + charWidth > maxUnits) {
          lines.add(line);
          line = '';
          units = 0;
        }
        line += String.fromCharCode(rune);
        units += charWidth;
      }
    } else {
      line += part;
      units += width;
    }
  }
  if (line.trim().isNotEmpty) lines.add(line.trimRight());
  return lines;
}

double _textWidth(int rune) => switch (rune) {
  32 => 0.35,
  77 || 87 => 1,
  >= 33 && <= 126 => 0.68,
  _ => 1,
};
