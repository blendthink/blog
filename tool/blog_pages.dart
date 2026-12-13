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

Component _header([BlogArticle? article]) {
  final wordmark = _link('/', 'blog.blendthink', classes: 'wordmark');
  return _node('header', [
    _node('div', [
      if (article == null)
        _node('h1', [wordmark], classes: 'home-title')
      else
        wordmark,
      if (article != null)
        _node('details', [
          _text('summary', '目次'),
          _node(
            'nav',
            [
              _link('#page-top', '↑ ページトップへ', classes: 'toc-top'),
              _toc(article.body.headings),
            ],
            classes: 'mobile-toc-panel',
            attributes: {'aria-label': '記事の目次'},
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

Component homePage(List<BlogArticle> articles) {
  final years = <String, List<BlogArticle>>{};
  for (final article in articles) {
    years.putIfAbsent(article.year, () => []).add(article);
  }
  return _document(
    title: 'blog.blendthink',
    description: 'おかやまん（blendthink）のブログ。$_bio',
    body: [
      _header(),
      _node('main', [
        _node(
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
        ),
        _node(
          'section',
          [
            _text('h2', '記事一覧', attributes: {'id': 'article-list-title'}),
            for (final MapEntry(key: year, value: entries) in years.entries)
              _node(
                'section',
                [
                  _text('h3', '$year年', attributes: {'id': 'year-$year'}),
                  _node('ol', [
                    for (final article in entries)
                      _node('li', [
                        _node('article', [
                          _text(
                            'time',
                            article.monthDay,
                            attributes: {'datetime': article.published},
                          ),
                          _node('h4', [_link(article.href, article.title)]),
                          _text('p', article.description),
                        ], classes: 'article-card'),
                      ]),
                  ], classes: 'article-timeline'),
                ],
                classes: 'timeline-year',
                attributes: {'aria-labelledby': 'year-$year'},
              ),
          ],
          classes: 'article-list',
          attributes: {
            'id': 'articles',
            'aria-labelledby': 'article-list-title',
          },
        ),
      ], classes: 'shell home'),
      _footer(articles.first.year),
    ],
  );
}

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

Component articlePage(
  BlogArticle article,
  String currentYear,
  String imagePath,
) {
  final canonical = '$_origin${article.href}';
  final image = '$_origin$imagePath';
  return _document(
    title: '${article.title} | blendthink',
    description: article.description,
    head: [
      _node(
        'meta',
        [],
        attributes: {'name': 'theme-color', 'content': '#f6f5ed'},
      ),
      for (final entry in {
        'og:type': 'article',
        'og:title': article.title,
        'og:description': article.description,
        'og:url': canonical,
        'og:image': image,
        'og:image:type': 'image/png',
        'og:image:width': '$ogImageWidth',
        'og:image:height': '$ogImageHeight',
        'og:image:alt': article.title,
        'article:published_time': article.published,
      }.entries)
        _node(
          'meta',
          [],
          attributes: {'property': entry.key, 'content': entry.value},
        ),
      for (final entry in {
        'twitter:card': 'summary_large_image',
        'twitter:title': article.title,
        'twitter:description': article.description,
        'twitter:image': image,
        'twitter:image:alt': article.title,
      }.entries)
        _node(
          'meta',
          [],
          attributes: {'name': entry.key, 'content': entry.value},
        ),
      _node('link', [], attributes: {'rel': 'canonical', 'href': canonical}),
      for (final script in [...article.scripts, '/article-navigation.js'])
        _node('script', [], attributes: {'type': 'module', 'src': script}),
    ],
    body: [
      const Document.body(
        attributes: {'id': 'page-top', 'class': 'article-page'},
      ),
      _header(article),
      _node(
        'main',
        [
          _node('article', [
            _node('header', [
              _text('h1', article.title),
              _node('p', [
                _node('span', [
                  const Component.text('公開日 '),
                  _text(
                    'time',
                    '${article.year}年${article.monthDay}',
                    attributes: {'datetime': article.published},
                  ),
                ]),
                _text('span', '読了目安 ${article.readingTime}'),
              ], classes: 'article-meta'),
            ], classes: 'shell hero'),
            _node('div', [
              _node(
                'nav',
                [_text('p', '目次'), _toc(article.body.headings)],
                classes: 'contents',
                attributes: {'aria-label': '記事の目次'},
              ),
              _node('div', [
                RawText(article.body.html),
                _share(canonical),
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

Component _share(String canonical) => _node(
  'section',
  [
    _node('div', [
      _text('h2', 'この記事をシェア', attributes: {'id': 'share-title'}),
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
          const Component.text('記事の URL'),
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
        const Component.text(' 記事一覧へ'),
      ],
      classes: 'action-link article-back',
      attributes: {'href': '/#articles'},
    ),
  ],
  classes: 'article-end',
  attributes: {'aria-labelledby': 'share-title'},
);
