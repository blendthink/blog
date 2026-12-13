import 'dart:io';

import 'package:jaspr/server.dart';

import 'blog_content.dart';
import 'blog_pages.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    throw ArgumentError(
      'Usage: dart run tool/build_blog.dart <output directory>',
    );
  }
  final destination = arguments.single;
  final articles = <BlogArticle>[];
  await for (final entry in Directory('articles').list(followLinks: false)) {
    if (entry is! Directory || !File('${entry.path}/index.md').existsSync()) {
      continue;
    }
    final slug = entry.uri.pathSegments.where((part) => part.isNotEmpty).last;
    articles.add(
      await stageArticle(entry, Directory('$destination/articles/$slug')),
    );
  }
  if (articles.isEmpty) throw StateError('No Markdown articles found.');
  articles.sort((a, b) {
    final date = b.published.compareTo(a.published);
    return date != 0 ? date : a.slug.compareTo(b.slug);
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
    await File('$destination${route}index.html').writeAsBytes(response.body);
  }

  await writePage('/', homePage(articles));
  for (final article in articles) {
    await writePage(article.href, articlePage(article, articles.first.year));
  }
}
