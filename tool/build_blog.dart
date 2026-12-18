import 'dart:io';

import 'package:jaspr/server.dart';

import 'blog_content.dart';
import 'blog_og_image.dart';
import 'blog_pages.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 2) {
    throw ArgumentError(
      'Usage: dart run tool/build_blog.dart <output directory> <OGP font file>',
    );
  }
  final [destination, fontPath] = arguments;
  final font = File(fontPath);
  if (!await font.exists()) {
    throw ArgumentError('OGP font is missing: $fontPath');
  }
  final avatar = Uri.dataFromBytes(
    await File('site/$authorAvatarFile').readAsBytes(),
    mimeType: 'image/png',
  );
  final posts = <BlogPost>[];
  final ids = <String>{};
  for (final kind in PostKind.values) {
    final source = Directory(kind.directory);
    if (!await source.exists()) continue;
    await for (final entry in source.list(followLinks: false)) {
      if (entry is Directory && await File('${entry.path}/index.md').exists()) {
        final id = entry.uri.pathSegments.where((part) => part.isNotEmpty).last;
        if (!isPostId(id)) {
          throw FormatException(
            'Post directory must be a 22-character Base64url UUID v7: ${entry.path}',
          );
        }
        if (!ids.add(id)) {
          throw FormatException('Duplicate post ID $id: ${entry.path}');
        }
        posts.add(
          await stagePost(
            kind,
            id,
            entry,
            Directory('$destination${postHref(id)}'),
          ),
        );
      }
    }
  }
  if (posts.isEmpty) throw StateError('No Markdown posts found.');
  posts.sort((a, b) {
    final date = b.published.compareTo(a.published);
    return date != 0 ? date : a.href.compareTo(b.href);
  });

  Jaspr.initializeApp();
  Future<void> writePage(String route, Component component) async {
    final response = await renderComponent(
      component,
      request: Request('GET', Uri.parse('https://blog.blendthink.dev$route')),
    );
    if (response.statusCode != 200) {
      throw StateError('Rendering failed for $route.');
    }
    final file = File('$destination${route}index.html');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(response.body);
  }

  final currentYear = posts.first.year;
  await writePage('/', postListPage(posts, currentYear));
  for (final kind in PostKind.values) {
    await writePage(kind.href, postListPage(posts, currentYear, kind: kind));
  }
  for (final post in posts) {
    final image = await writeOgImage(
      post,
      Directory('$destination${post.href}'),
      font,
      avatar,
    );
    await writePage(post.href, postPage(post, currentYear, image));
  }
}
