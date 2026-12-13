# blog
Interactive technical blog powered by Flutter and Dart.

[要件定義・技術検証計画](docs/requirements.md)

[アーキテクチャ候補](docs/architecture.md) · [初期ロードの比較検証](experiments/initial_load/README.md)

[無限キャンバスのデモ](demos/infinite_canvas/README.md) · [カードゲームのデモ](demos/card_table/README.md) · [ドキュメントエディターのデモ](demos/document_editor/README.md) · [インタラクティブな地図のデモ](demos/interactive_map/README.md)

## 最初の記事のプレビュー

本文と4つのデモをビルドし、[記事を開く](http://127.0.0.1:8000/articles/flutter-widget-freeze/)。

```sh
site_dir=$(mise exec -- node scripts/build-site.mjs)
python3 -m http.server 8000 --bind 127.0.0.1 --directory "$site_dir"
```

本文や CSS の編集後は `--stage-only` を指定してデモのリリースビルドを再利用できます。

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
