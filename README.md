# blog
Interactive technical blog powered by Flutter and Dart.

## Cloudflare CLI

mise で Node.js を用意し、`npm ci` でロックファイルに記録された `cf` と依存パッケージをインストールします。`.npmrc` でインストール時のスクリプト実行を無効にしています。

```sh
mise install node
mise exec -- npm ci
mise exec -- npm audit signatures
mise exec -- ./node_modules/.bin/cf --version
```

## Cloudflare の AI スキル

[Cloudflare 公式の `cf-cli` スキル](https://github.com/cloudflare/skills/tree/47dfc2ce969bf62acf8bc231198ade4bb02712e0/skills/cf-cli) をこのリポジトリで使います。mise 2026.12.6 以降で `mise.toml` と `mise.lock` を確認し、次のコマンドで Codex が参照できるようにします。

```sh
mise trust ./mise.toml
MISE_LOCKED_SCOPES=project mise install --locked
mise skills sync --dir .agents/skills
mise skills ls
```

`MISE_LOCKED_SCOPES=project` はロックの適用をプロジェクト設定に限定します。スキルを更新する際は、配布元の差分を確認してから `mise skills add github:cloudflare/skills skills/cf-cli --ref <commit-sha>` で更新し、`mise.toml` と `mise.lock` をコミットします。`.agents/skills` に作られるリンクは各作業環境で生成します。

固定したスキルにはベータ時点の記述が残っています。コマンドの仕様は [Cloudflare CLI の公式ドキュメント](https://developers.cloudflare.com/cf/) と手元の `--help` で確認し、このリポジトリでは上記の `mise exec` 経由で `cf` を実行します。
