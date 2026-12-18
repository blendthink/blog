import 'dart:convert';
import 'dart:io';

import 'package:blog_markdown/blog_markdown.dart';
import 'package:yaml/yaml.dart';

// A Base64url encoding of 16 bytes has four zero padding bits at the end.
final _postIdPattern = RegExp(r'^[A-Za-z0-9_-]{21}[AQgw]$');
final _slugPattern = RegExp(r'^[a-z][a-z0-9-]*$');
const authorAvatarFile = 'blendthink-avatar.png';

bool isPostId(String id) {
  if (!_postIdPattern.hasMatch(id)) return false;
  final bytes = base64Url.decode('$id==');
  return bytes[6] >> 4 == 7 && bytes[8] >> 6 == 2;
}

String postHref(String id) => '/posts/$id/';

enum PostKind {
  article('articles', '記事'),
  note('notes', 'つぶやき'),
  diary('diary', '日記');

  const PostKind(this.directory, this.label);

  final String directory;
  final String label;

  String get href => '/$directory/';
}

class BlogPost {
  BlogPost({
    required this.kind,
    required this.id,
    required this.title,
    required this.description,
    required this.published,
    required this.readingTime,
    required this.scripts,
    required this.body,
  });

  final PostKind kind;
  final String id;
  final String title;
  final String description;
  final String published;
  final String? readingTime;
  final List<String> scripts;
  final MarkdownPage body;

  String get href => postHref(id);
  String get year => published.substring(0, 4);
  String get monthDay =>
      '${int.parse(published.substring(5, 7))}月${int.parse(published.substring(8))}日';
}

Future<BlogPost> stagePost(
  PostKind kind,
  String id,
  Directory source,
  Directory output,
) async {
  await output.create(recursive: true);
  final components = <String, String>{};
  final diagrams = <String, ({int width, int height})>{};

  await for (final entry in source.list(followLinks: false)) {
    if (entry is File &&
        RegExp(r'\.(js|jpg|jpeg|png|svg|webp|mp4)$').hasMatch(entry.path)) {
      await entry.copy('${output.path}/${entry.uri.pathSegments.last}');
    }
  }
  final snippets = Directory('${source.path}/components');
  if (await snippets.exists()) {
    await for (final entry in snippets.list(followLinks: false)) {
      if (entry is File && entry.path.endsWith('.html')) {
        final name = entry.uri.pathSegments.last.replaceFirst(
          RegExp(r'\.html$'),
          '',
        );
        components[name] = await entry.readAsString();
      }
    }
  }
  final definitions = Directory('${source.path}/diagrams');
  if (await definitions.exists()) {
    final destination = await Directory('${output.path}/diagrams').create();
    await for (final entry in definitions.list(followLinks: false)) {
      if (entry is! File || !entry.path.endsWith('.d2')) continue;
      final name = entry.uri.pathSegments.last.replaceFirst(
        RegExp(r'\.d2$'),
        '',
      );
      if (!_slugPattern.hasMatch(name)) {
        throw FormatException('Invalid diagram: $name');
      }
      final svg = File('${destination.path}/$name.svg');
      final result = await Process.run('d2', [
        '--layout=elk',
        '--elk-nodeNodeBetweenLayers=24',
        '--pad=4',
        '--scale=1',
        entry.path,
        svg.path,
      ]);
      if (result.exitCode != 0) {
        throw StateError('D2 failed for ${entry.path}\n${result.stderr}');
      }
      final size = RegExp(
        r'viewBox="0 0 (\d+) (\d+)"',
      ).firstMatch(await svg.readAsString());
      if (size == null) throw FormatException('Missing SVG size: $name');
      diagrams[name] = (
        width: int.parse(size[1]!),
        height: int.parse(size[2]!),
      );
    }
  }

  final markdown = await File('${source.path}/index.md').readAsString();
  final frontMatter = RegExp(
    r'^---\r?\n([\s\S]+?)\r?\n---\r?\n',
  ).firstMatch(markdown);
  if (frontMatter == null) {
    throw FormatException('Missing metadata: ${source.path}');
  }
  final yaml = loadYaml(frontMatter[1]!) as YamlMap;
  String field(String name) {
    final value = yaml[name];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing $name: ${source.path}');
    }
    return value;
  }

  final published = field('published');
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(published) ||
      DateTime.tryParse(published)?.toIso8601String().split('T').first !=
          published) {
    throw FormatException('Invalid publication date: $published');
  }
  final scripts =
      (yaml['scripts'] as YamlList?)?.cast<String>().toList() ?? <String>[];
  for (final script in scripts) {
    if (!RegExp(r'^[a-z][a-z0-9-]*\.js$').hasMatch(script) ||
        !File('${output.path}/$script').existsSync()) {
      throw FormatException('Invalid post script: $script');
    }
  }

  final escape = escapeHtml.convert;
  final body = BlogMarkdown(
    blocks: {
      'notice': (_, body) => '<div class="advent-calendar">$body</div>',
      'references': (_, body) => '<div class="references">$body</div>',
      'comparison': (_, body) => '<div class="comparison-list">$body</div>',
      'link-card': (argument, body) {
        final card = RegExp(r'^(\S+) (.+)$').firstMatch(argument);
        final url = card?[1] ?? '';
        final title = card?[2]?.trim() ?? '';
        final uri = Uri.tryParse(url);
        if (uri == null ||
            !const {'http', 'https'}.contains(uri.scheme) ||
            uri.host.isEmpty ||
            title.isEmpty ||
            body.isNotEmpty) {
          throw FormatException('Invalid link card: $argument');
        }
        final favicon = Uri(
          scheme: 'https',
          host: 'icons.duckduckgo.com',
          pathSegments: ['ip3', '${uri.host}.ico'],
        );
        return '<a class="link-card" href="${escape(url)}">'
            '<span class="link-card-title">${escape(title)}</span>'
            '<span class="link-card-domain">'
            '<img src="${escape(favicon.toString())}" alt="" width="16" height="16"'
            ' loading="lazy" decoding="async" referrerpolicy="no-referrer">'
            '${escape(uri.host)}</span></a>';
      },
      'component': (name, body) {
        final snippet = components[name];
        if (snippet == null || body.isNotEmpty) {
          throw FormatException('Invalid component: $name');
        }
        return snippet.replaceAllMapped(
          RegExp(r'data-diagram="([a-z][a-z0-9-]*)"'),
          (match) => _diagramAttributes(match[1]!, diagrams),
        );
      },
      'image': (argument, body) {
        final fields = argument.split('|');
        if (fields.length < 4 || fields.length > 5) {
          throw FormatException('Invalid image: $argument');
        }
        final [file, width, height, alt, ...optional] = fields;
        final maxWidth = optional.singleOrNull;
        if (!RegExp(r'^[a-z0-9-]+\.(jpg|jpeg|png|webp|svg)$').hasMatch(file) ||
            !File('${output.path}/$file').existsSync() ||
            !_dimensions.hasMatch(width) ||
            !_dimensions.hasMatch(height) ||
            (maxWidth != null && !_dimensions.hasMatch(maxWidth))) {
          throw FormatException('Invalid image: $argument');
        }
        final size = maxWidth == null
            ? ''
            : ' style="--photo-max-width: ${maxWidth}px"';
        return '<figure class="article-photo"$size><img src="./$file" width="$width" height="$height"'
            ' decoding="async" alt="${escape(alt)}"><figcaption>$body</figcaption></figure>';
      },
      'diagram': (argument, body) {
        final [name, alt] = _arguments(argument, 2);
        final caption = body.isEmpty ? '' : '<figcaption>$body</figcaption>';
        return '<figure class="article-diagram">$caption'
            '<img class="article-flow" ${_diagramAttributes(name, diagrams)}'
            ' alt="${escape(alt)}"></figure>';
      },
      'details': (argument, body) {
        final [id, title] = _arguments(argument, 2);
        if (id.isNotEmpty && !_slugPattern.hasMatch(id)) {
          throw FormatException('Invalid ID: $id');
        }
        final anchor = id.isEmpty ? '' : ' id="$id"';
        return '<details class="measurement-details"$anchor>'
            '<summary>${escape(title)}</summary>$body</details>';
      },
      'demo': (argument, body) {
        final [id, title] = _arguments(argument, 2);
        if (!_slugPattern.hasMatch(id)) {
          throw FormatException('Invalid demo: $id');
        }
        final label = escape(title);
        final content = body.isEmpty ? '' : '<h3>$label</h3>$body';
        return '<section class="demo" data-demo="$id" aria-label="$label">$content'
            '<div class="demo-actions"><button class="demo-button" type="button" hidden>デモを起動</button>'
            '<a class="demo-direct" href="/demos/$id/" target="_blank" rel="noopener">別タブで開く ↗</a></div>'
            '<p class="demo-status" role="status"></p><div class="demo-mount"></div></section>';
      },
    },
  ).render(markdown.substring(frontMatter.end));
  return BlogPost(
    kind: kind,
    id: id,
    title: field('title'),
    description: field('description'),
    published: published,
    readingTime: kind == PostKind.article || yaml.containsKey('readingTime')
        ? field('readingTime')
        : null,
    scripts: scripts,
    body: body,
  );
}

final _dimensions = RegExp(r'^[1-9]\d*$');

List<String> _arguments(String argument, int count) {
  final fields = argument.split('|');
  if (fields.length != count) {
    throw FormatException('Invalid arguments: $argument');
  }
  return fields;
}

String _diagramAttributes(
  String name,
  Map<String, ({int width, int height})> diagrams,
) {
  final size = diagrams[name];
  if (size == null) throw FormatException('Unknown diagram: $name');
  return 'src="./diagrams/$name.svg" width="${size.width}" height="${size.height}" decoding="async"';
}
