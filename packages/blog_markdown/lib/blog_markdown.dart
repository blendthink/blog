import 'dart:convert';

typedef Heading = ({String id, String text});
typedef MarkdownPage = ({String html, List<Heading> headings});
typedef BlockRenderer = String Function(String argument, String bodyHtml);

const escapeHtml = HtmlEscape(HtmlEscapeMode.attribute);

class BlogMarkdown {
  BlogMarkdown({this.blocks = const {}});

  final Map<String, BlockRenderer> blocks;

  MarkdownPage render(String markdown) {
    final headings = <Heading>[];
    final html = _renderLines(const LineSplitter().convert(markdown), headings);
    return (html: html, headings: List.unmodifiable(headings));
  }

  String _renderLines(List<String> lines, List<Heading>? headings) {
    final buffer = StringBuffer();
    var index = 0;
    var sectionOpen = false;
    while (index < lines.length) {
      final line = lines[index++].trim();
      if (line.isEmpty) continue;
      final heading = _heading.firstMatch(line);
      final fence = _fence.firstMatch(line);
      final directive = _directive.firstMatch(line);
      final list = _listItem.firstMatch(line);
      if (heading != null) {
        final level = heading[1]!.length;
        final title = heading[2]!;
        final id = heading[3];
        if (level == 2 && headings != null) {
          if (id == null || headings.any((heading) => heading.id == id)) {
            throw FormatException(
              'A level-two heading needs a unique ID: $line',
            );
          }
          if (sectionOpen) buffer.writeln('</section>');
          headings.add((id: id, text: title));
          buffer.writeln('<section id="$id">');
          sectionOpen = true;
        }
        final attribute = id != null && (level != 2 || headings == null)
            ? ' id="$id"'
            : '';
        buffer.writeln('<h$level$attribute>${inline(title)}</h$level>');
      } else if (fence != null || directive != null) {
        final closing = fence?[1] ?? ':::';
        final start = index;
        while (index < lines.length && lines[index].trim() != closing) {
          index++;
        }
        if (index == lines.length) {
          throw FormatException('Unclosed block: $line');
        }
        final content = lines.sublist(start, index++);
        if (fence != null) {
          final language = fence[2]!;
          final className = language.isEmpty
              ? ''
              : ' class="language-$language"';
          final code = escapeHtml
              .convert(content.join('\n'))
              .replaceAll('\n', '&#10;');
          buffer.writeln('<pre><code$className>$code</code></pre>');
        } else {
          final name = directive![1]!;
          final renderer = blocks[name];
          if (renderer == null) throw FormatException('Unknown block: $name');
          buffer.writeln(
            renderer(directive[2] ?? '', _renderLines(content, null)),
          );
        }
      } else if (list != null) {
        final ordered = list[1] != '-';
        final tag = ordered ? 'ol' : 'ul';
        buffer.writeln('<$tag>');
        var item = list;
        while (true) {
          buffer.writeln('<li>${inline(item[2]!)}</li>');
          final next = index < lines.length
              ? _listItem.firstMatch(lines[index])
              : null;
          if (next == null || (next[1] != '-') != ordered) break;
          item = next;
          index++;
        }
        buffer.writeln('</$tag>');
      } else if (line.startsWith('|') &&
          index < lines.length &&
          _tableSeparator.hasMatch(lines[index].trim())) {
        final headers = _cells(line);
        if (_cells(lines[index++]).length != headers.length) {
          throw const FormatException(
            'Table header and divider must have the same number of columns.',
          );
        }
        buffer.writeln(
          '<div class="markdown-table" role="region" aria-label="表" tabindex="0"><table>',
        );
        buffer.writeln('<thead><tr>');
        for (final heading in headers) {
          buffer.writeln('<th scope="col">${inline(heading)}</th>');
        }
        buffer.writeln('</tr></thead><tbody>');
        while (index < lines.length &&
            lines[index].trimLeft().startsWith('|')) {
          final cells = _cells(lines[index++]);
          if (cells.length != headers.length) {
            throw const FormatException(
              'Table rows must have the same number of columns as the header.',
            );
          }
          buffer.writeln('<tr>');
          for (final cell in cells) {
            buffer.writeln('<td>${inline(cell)}</td>');
          }
          buffer.writeln('</tr>');
        }
        buffer.writeln('</tbody></table></div>');
      } else if (line.startsWith('> ')) {
        final quote = [line.substring(2)];
        while (index < lines.length && lines[index].startsWith('> ')) {
          quote.add(lines[index++].substring(2));
        }
        buffer.writeln('<blockquote>${_renderLines(quote, null)}</blockquote>');
      } else if (line == '---') {
        buffer.writeln('<hr>');
      } else {
        final paragraph = [line];
        while (index < lines.length && !_startsBlock(lines[index])) {
          paragraph.add(lines[index++].trim());
        }
        buffer.writeln('<p>${inline(paragraph.join(' '))}</p>');
      }
    }
    if (sectionOpen) buffer.writeln('</section>');
    return buffer.toString();
  }

  static bool _startsBlock(String line) =>
      line.trim().isEmpty ||
      line.trim() == '---' ||
      line.startsWith('> ') ||
      [
        _heading,
        _fence,
        _directive,
        _listItem,
      ].any((rule) => rule.hasMatch(line));

  static final _heading = RegExp(
    r'^(#{2,4}) (.+?)(?: \{#([a-z][a-z0-9-]*)\})?$',
  );
  static final _fence = RegExp(r'^(`{3,})([a-zA-Z0-9_-]*)$');
  static final _directive = RegExp(r'^:::([a-z][a-z-]*)(?: (.*))?$');
  static final _tableSeparator = RegExp(r'^\|(?:\s*-{3,}\s*\|)+$');

  static List<String> _cells(String line) {
    final row = line.trim();
    final end = row.endsWith('|') ? row.length - 1 : row.length;
    return row.substring(1, end).split('|').map((cell) => cell.trim()).toList();
  }

  static final _listItem = RegExp(r'^(-|\d+\.) (.+)$');

  static final _inline = RegExp(
    r'(!?)\[([^\]\n]+)\]\(([^\s)]+)\)|`([^`]+)`|\*\*([^*]+)\*\*|\*([^*]+)\*',
  );

  static String inline(String text) {
    return text.splitMapJoin(
      _inline,
      onNonMatch: escapeHtml.convert,
      onMatch: (match) {
        final destination = match[3];
        if (destination != null) {
          final uri = Uri.tryParse(destination);
          if (uri == null ||
              (uri.hasScheme && !{'https', 'http'}.contains(uri.scheme)) ||
              (!uri.hasScheme && uri.hasAuthority)) {
            throw FormatException('Unsupported link: $destination');
          }
          final url = escapeHtml.convert(destination);
          final label = match[2]!;
          return match[1] == '!'
              ? '<img src="$url" alt="${escapeHtml.convert(label)}">'
              : '<a href="$url">${inline(label)}</a>';
        }
        if (match[4] case final code?) {
          return '<code>${escapeHtml.convert(code)}</code>';
        }
        if (match[5] case final bold?) {
          return '<strong>${inline(bold)}</strong>';
        }
        return '<em>${inline(match[6]!)}</em>';
      },
    );
  }
}
