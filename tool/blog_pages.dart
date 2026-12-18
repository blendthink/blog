import 'package:blog_markdown/blog_markdown.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

import 'blog_content.dart';
import 'blog_og_image.dart';

const _origin = 'https://blog.blendthink.dev';
const _bio =
    'People have different ways of feeling and thinking. All of those are right.';

Component _node(
  String tag,
  List<Component> children, {
  String? classes,
  Map<String, String> attributes = const {},
}) => Component.element(
  tag: tag,
  classes: classes,
  attributes: attributes,
  children: children,
);

Component _text(
  String tag,
  String text, {
  String? classes,
  Map<String, String> attributes = const {},
}) => _node(
  tag,
  [Component.text(text)],
  classes: classes,
  attributes: attributes,
);

Component _link(String href, String text, {String? classes}) =>
    _text('a', text, classes: classes, attributes: {'href': href});

Component _header([BlogPost? article]) {
  final wordmark = _link('/', 'blog.blendthink', classes: 'wordmark');
  return _node('header', [
    _node('div', [
      if (article == null)
        _node('h1', [wordmark], classes: 'home-title')
      else
        wordmark,
      if (article != null && article.body.headings.isNotEmpty)
        _node('details', [
          _text('summary', '目次'),
          _node(
            'nav',
            [
              _link('#page-top', '↑ ページトップへ', classes: 'toc-top'),
              _toc(article.body.headings),
            ],
            classes: 'mobile-toc-panel',
            attributes: {'aria-label': '${article.kind.label}の目次'},
          ),
        ], classes: 'mobile-toc'),
    ], classes: 'shell site-nav'),
  ], classes: article == null ? 'site-header' : 'site-header article-header');
}

Component _footer(String year) => _node('footer', [
  _text('small', '© $year blendthink'),
], classes: 'shell site-footer');

Component _document({
  required String title,
  required String description,
  required List<Component> body,
  List<Component> head = const [],
}) => Document(
  lang: 'ja',
  base: null,
  title: title,
  meta: {'description': description},
  head: [
    _node(
      'link',
      [],
      attributes: {'rel': 'stylesheet', 'href': '/article.css'},
    ),
    ...head,
  ],
  body: Component.fragment(body),
);

Component postListPage(
  List<BlogPost> posts,
  String currentYear, {
  PostKind? kind,
}) {
  final years = <String, List<BlogPost>>{};
  for (final post in posts) {
    if (kind == null || post.kind == kind) {
      years.putIfAbsent(post.year, () => []).add(post);
    }
  }
  final title = kind == null ? '投稿一覧' : '${kind.label}一覧';
  return _document(
    title: kind == null ? 'blog.blendthink' : '$title | blog.blendthink',
    description: kind == null
        ? 'おかやまん（blendthink）の記事・つぶやき・日記。'
        : 'おかやまん（blendthink）の$title。',
    body: [
      _header(),
      _node('main', [
        if (kind == null) _authorProfile(),
        _node(
          'section',
          [
            _text('h2', title, attributes: {'id': 'post-list-title'}),
            _node(
              'nav',
              [
                for (final filter in <PostKind?>[null, ...PostKind.values])
                  _text(
                    'a',
                    filter?.label ?? 'すべて',
                    classes: 'action-link',
                    attributes: {
                      'href': filter?.href ?? '/',
                      if (filter == kind) 'aria-current': 'page',
                    },
                  ),
              ],
              classes: 'post-filters',
              attributes: {'aria-label': '投稿の種類'},
            ),
            if (years.isEmpty)
              _text('p', 'まだ投稿はありません。', classes: 'post-list-empty'),
            for (final MapEntry(key: year, value: entries) in years.entries)
              _node(
                'section',
                [
                  _text('h3', '$year年', attributes: {'id': 'year-$year'}),
                  _node('ol', [
                    for (final post in entries)
                      _node('li', [
                        _node('article', [
                          _node('p', [
                            _text(
                              'time',
                              post.monthDay,
                              attributes: {'datetime': post.published},
                            ),
                            if (kind == null) _text('span', post.kind.label),
                          ], classes: 'post-card-meta'),
                          _node('h4', [_link(post.href, post.title)]),
                          _text('p', post.description),
                        ], classes: 'article-card'),
                      ]),
                  ], classes: 'article-timeline'),
                ],
                classes: 'timeline-year',
                attributes: {'aria-labelledby': 'year-$year'},
              ),
          ],
          classes: 'article-list',
          attributes: {'id': 'articles', 'aria-labelledby': 'post-list-title'},
        ),
      ], classes: kind == null ? 'shell home' : 'shell home post-archive'),
      _footer(currentYear),
    ],
  );
}

Component _authorProfile() => _node(
  'section',
  [
    _text('h2', '執筆者', attributes: {'id': 'author-profile-title'}),
    _node('div', [
      _node(
        'img',
        [],
        classes: 'author-avatar',
        attributes: {
          'src': '/$authorAvatarFile',
          'width': '192',
          'height': '192',
          'alt': '',
        },
      ),
      _node('h3', [
        const Component.text('おかやまん '),
        _text('span', '@blendthink'),
      ], classes: 'author-name'),
    ], classes: 'author-identity'),
    _text('p', _bio, classes: 'author-bio', attributes: {'lang': 'en'}),
    _node(
      'nav',
      [
        _profileLink(
          'https://github.com/blendthink',
          'GitHub',
          'github.svg',
          22,
        ),
        _profileLink('https://x.com/blendthink', 'X', 'x.svg', 19),
      ],
      classes: 'profile-links',
      attributes: {'aria-label': 'おかやまんのプロフィール'},
    ),
  ],
  classes: 'author-profile',
  attributes: {'aria-labelledby': 'author-profile-title'},
);

Component _profileLink(String url, String label, String icon, int size) =>
    _node(
      'a',
      [
        _node(
          'img',
          [],
          attributes: {
            'src': '/icons/$icon',
            'alt': '',
            'width': '$size',
            'height': '$size',
          },
        ),
      ],
      attributes: {'href': url, 'rel': 'me', 'aria-label': '$label のプロフィール'},
    );

Component _toc(List<Heading> headings) => _node(
  'ol',
  [
    for (final heading in headings)
      _node('li', [_link('#${heading.id}', heading.text)]),
  ],
  classes: 'toc-links',
  attributes: {'data-toc-links': ''},
);

Component postPage(BlogPost post, String currentYear, String imagePath) {
  final canonical = '$_origin${post.href}';
  final hasToc = post.body.headings.isNotEmpty;
  final image = '$_origin$imagePath';
  return _document(
    title: '${post.title} | blendthink',
    description: post.description,
    head: [
      _node(
        'meta',
        [],
        attributes: {'name': 'theme-color', 'content': '#f6f5ed'},
      ),
      for (final entry in {
        'og:type': 'article',
        'og:title': post.title,
        'og:description': post.description,
        'og:url': canonical,
        'og:image': image,
        'og:image:type': 'image/png',
        'og:image:width': '$ogImageWidth',
        'og:image:height': '$ogImageHeight',
        'og:image:alt': post.title,
        'article:published_time': post.published,
      }.entries)
        _node(
          'meta',
          [],
          attributes: {'property': entry.key, 'content': entry.value},
        ),
      for (final entry in {
        'twitter:card': 'summary_large_image',
        'twitter:title': post.title,
        'twitter:description': post.description,
        'twitter:image': image,
        'twitter:image:alt': post.title,
      }.entries)
        _node(
          'meta',
          [],
          attributes: {'name': entry.key, 'content': entry.value},
        ),
      _node('link', [], attributes: {'rel': 'canonical', 'href': canonical}),
      for (final script in [...post.scripts, '/article-navigation.js'])
        _node('script', [], attributes: {'type': 'module', 'src': script}),
    ],
    body: [
      Document.body(
        attributes: {
          'id': 'page-top',
          'class': hasToc ? 'article-page' : 'article-page post-without-toc',
        },
      ),
      _header(post),
      _node(
        'main',
        [
          _node('article', [
            _node('header', [
              _text('h1', post.title),
              _node('p', [
                _node('span', [
                  const Component.text('公開日 '),
                  _text(
                    'time',
                    '${post.year}年${post.monthDay}',
                    attributes: {'datetime': post.published},
                  ),
                ]),
                if (post.readingTime case final readingTime?)
                  _text('span', '読了目安 $readingTime'),
              ], classes: 'article-meta'),
            ], classes: 'shell hero'),
            _node('div', [
              if (hasToc)
                _node(
                  'nav',
                  [_text('p', '目次'), _toc(post.body.headings)],
                  classes: 'contents',
                  attributes: {'aria-label': '${post.kind.label}の目次'},
                ),
              _node('div', [
                RawText(post.body.html),
                _share(canonical, post.kind),
              ], classes: 'article-body'),
            ], classes: 'shell article-grid'),
          ]),
        ],
        attributes: {'id': 'article'},
      ),
      _footer(currentYear),
    ],
  );
}

Component _share(String canonical, PostKind kind) => _node(
  'section',
  [
    _node('div', [
      _text('h2', 'この${kind.label}をシェア', attributes: {'id': 'share-title'}),
      _node('div', [
        _text(
          'a',
          'X でポスト',
          classes: 'action-link',
          attributes: {
            'href':
                'https://twitter.com/intent/tweet?url=${Uri.encodeComponent(canonical)}',
            'target': '_blank',
            'rel': 'noopener noreferrer',
            'data-share-x': '',
          },
        ),
        _text(
          'button',
          'URL をコピー',
          classes: 'action-link',
          attributes: {'type': 'button', 'data-copy-url': '', 'hidden': ''},
        ),
      ], classes: 'share-actions'),
      _node(
        'p',
        [],
        classes: 'share-status',
        attributes: {'role': 'status', 'data-share-status': ''},
      ),
      _node(
        'label',
        [
          Component.text('${kind.label}の URL'),
          _node(
            'input',
            [],
            attributes: {'readonly': '', 'type': 'url', 'data-share-url': ''},
          ),
        ],
        classes: 'share-url',
        attributes: {'hidden': ''},
      ),
    ], classes: 'article-share'),
    _node(
      'a',
      [
        _text('span', '←', attributes: {'aria-hidden': 'true'}),
        Component.text(' ${kind.label}一覧へ'),
      ],
      classes: 'action-link article-back',
      attributes: {'href': kind.href},
    ),
  ],
  classes: 'article-end',
  attributes: {'aria-labelledby': 'share-title'},
);
