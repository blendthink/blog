# blog
おかやまん（blendthink）の記事・つぶやき・日記を掲載するブログです。

[要件定義・技術検証計画](docs/requirements.md)

[アーキテクチャ候補](docs/architecture.md) · [初期ロードの比較検証](experiments/initial_load/README.md)

[無限キャンバスのデモ](demos/infinite_canvas/README.md) · [カードゲームのデモ](demos/card_table/README.md) · [ドキュメントエディターのデモ](demos/document_editor/README.md) · [インタラクティブな地図のデモ](demos/interactive_map/README.md)

## 最初の記事のプレビュー

Jaspr でトップと記事の HTML を生成し、D2 の図を SVG に変換します。Flutter Web のデモも同じ公開ディレクトリにまとめます。[記事を開く](http://127.0.0.1:8000/posts/AaKJtnnQc6yMZ_5rJrh5NQ/)。

```sh
MISE_LOCKED_SCOPES=project mise install --locked d2 resvg
mise exec -- dart pub get --enforce-lockfile
site_dir=$(mise exec -- node scripts/build-site.mjs)
python3 -m http.server 8000 --bind 127.0.0.1 --directory "$site_dir"
```

本文や CSS の編集後は `--stage-only` を指定してデモのリリースビルドを再利用できます。

## OGP 画像

各記事のタイトルと公開日から、`tool/blog_og_image.dart` の共通テンプレートで 1200 × 630 px の PNG を生成します。日本語フォントの Noto Sans JP は固定リビジョンと SHA-256 で検証し、`build/fonts/` にキャッシュします。画像が変わると共有メタデータに設定する URL も変わります。

Cloudflare Workers Builds では、本番ブランチを `main`、Build command を `bash scripts/cloudflare-build.sh build`、Deploy command を `bash scripts/cloudflare-build.sh deploy` に設定します。依存関係はスクリプト内で解決するので、ビルド変数 `SKIP_DEPENDENCY_INSTALL` を `true` に設定します。[Cloudflare のビルド設定](https://developers.cloudflare.com/workers/ci-cd/builds/configuration/)。

## 投稿を書く

| 種類 | Markdown の配置先 | 一覧の URL |
| --- | --- | --- |
| 記事 | `articles/<id>/index.md` | `/articles/` |
| つぶやき | `notes/<id>/index.md` | `/notes/` |
| 日記 | `diary/<id>/index.md` | `/diary/` |

投稿 ID には UUID v7 の16バイトを Base64url でエンコードし、末尾の `==` を除いた22文字を使います。投稿ディレクトリの名前にこの ID を指定し、すべての種類を通じて一意にします。各 Markdown の先頭に `title`、`description`、`published`（YYYY-MM-DD）を書きます。記事では `readingTime` も必須です。必要な投稿だけ `scripts` に同じディレクトリの JS ファイル名を指定します。

トップにはすべての投稿が公開日の新しい順に並びます。各投稿の URL は `/posts/<id>/` です。投稿の種類を変更するときも同じ ID を使います。

本文は `## はじめに {#introduction}` のように共通の目次に載せる見出しに ID を付けます。段落、見出し、強調、リンク、画像、リスト、引用、表、言語付きコードフェンスは pub workspace 内の `packages/blog_markdown` で変換します。表は行の両端をパイプで囲み、列の区切り行には `---` を使います。

リンクカードは `:::link-card URL タイトル` と書き、次の行を `:::` で閉じます。カードにはタイトルとリンク先のドメインが表示され、ドメインの左に DuckDuckGo のアイコンサービスから取得した favicon が付きます。

画像の表示幅に上限を付けるときは、`:::image ファイル名|画像の幅|画像の高さ|代替テキスト|最大幅` と書きます。最大幅はピクセル単位の正の整数です。省略した場合は本文幅に合わせます。キャプションがあれば次の行に書き、`:::` で閉じます。

図は記事ディレクトリの `diagrams/<name>.d2` に作成し、次のように参照します。

```markdown
:::diagram drawing-flow|build、layout、paint の順に処理する
付箋の中身が画面に出るまで
:::
```

折りたたみは `:::details ID|タイトル`、操作デモは `:::demo ID|タイトル` として本文を書き、`:::` で閉じます。比較映像など記事固有の HTML は `components/<name>.html` に置き、`:::component <name>` と閉じ行で呼び出します。

## Flutter SDK

`mise.toml` で Flutter stable を固定しています。同梱の Dart も mise 経由で使用します。`mise.lock` の配布 URL と SHA-256 を使ってインストールします。

```sh
mise trust ./mise.toml
MISE_LOCKED_SCOPES=project mise install --locked flutter
mise exec -- flutter --version
mise exec -- dart --version
```

## Cloudflare CLI

mise で Node.js を用意し、`npm ci` でロックファイルに記録された `cf` と依存パッケージをインストールします。`.npmrc` でインストール時のスクリプト実行を無効にしています。

```sh
mise install node
mise exec -- npm ci
mise exec -- npm audit signatures
mise exec -- ./node_modules/.bin/cf --version
```

## AI スキル

このリポジトリでは公式の AI スキルを `mise.toml` のコミット SHA と `mise.lock` のチェックサムで固定しています。

- Flutter のレスポンシブレイアウトと Widget テスト。`flutter-build-responsive-layout`、`flutter-add-widget-test`。[Flutter 公式スキル](https://github.com/flutter/agent-plugins/tree/ff6d472ee66dbed566c4500edee460c94fde0a02/skills)
- Dart の静的解析と API ドキュメント。`dart-run-static-analysis`、`dart-write-documentation`。[Dart 公式スキル](https://github.com/dart-lang/skills/tree/f8b0bb938461e87c0fd0bd440f9777b7febc6c76/skills)
- Cloudflare CLI のコマンド確認。`cf-cli`。[Cloudflare 公式スキル](https://github.com/cloudflare/skills/tree/47dfc2ce969bf62acf8bc231198ade4bb02712e0/skills/cf-cli)

mise 2026.12.6 以降で設定とロックファイルを確認し、次のコマンドで Codex が参照できるようにします。

```sh
mise trust ./mise.toml
MISE_LOCKED_SCOPES=project mise install --locked
mise skills sync --dir .agents/skills
mise skills ls
```

`MISE_LOCKED_SCOPES=project` はロックの適用をプロジェクト設定に限定します。スキルを更新する際は、配布元の差分を確認してから `mise skills add` に配布元、スキルのパス、`--ref` で完全なコミット SHA を指定します。`mise.toml` と `mise.lock` をコミットし、`.agents/skills` のリンクは各環境で `mise skills sync` を使って生成します。

固定した `cf-cli` にはベータ時点の記述が残っています。コマンドの仕様は [Cloudflare CLI の公式ドキュメント](https://developers.cloudflare.com/cf/) と手元の `--help` で確認し、このリポジトリでは上記の `mise exec` 経由で `cf` を実行します。
