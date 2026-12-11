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
