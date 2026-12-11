# 初期ロードの比較検証

同じ短い本文と Flutter のカウンターデモを使い、本文も Flutter で表示する場合と、静的 HTML から同じ Flutter ビルドを `iframe` に遅延起動する場合を比較する。カウンターは本文表示と起動時間を切り分けるための共通の操作で、描画方式そのもののベンチマークは別に行う。

## 起動

リポジトリの README に従って Flutter をセットアップし、リポジトリルートで実行する。

```sh
cd experiments/initial_load
mise exec -- flutter pub get
mise exec -- flutter analyze --no-pub
mise exec -- flutter build web --release --no-pub --base-href /flutter/ --no-web-resources-cdn
site_dir=$(mktemp -d)
mkdir -p "$site_dir/html" "$site_dir/flutter"
cp host/index.html "$site_dir/html/"
cp -R build/web/. "$site_dir/flutter/"
python3 -m http.server 8000 --bind 127.0.0.1 --directory "$site_dir"
```

`http://127.0.0.1:8000/flutter/` は Flutter の本文、`http://127.0.0.1:8000/html/` は静的 HTML の本文。どちらでも「デモを起動」を押し、カウンターを押すと `0` から `1` になることを確認する。静的 HTML ではデモの読み込みがタイムアウトした場合も、本文と再試行ボタンを利用できる。

## 計測

1. 同じブラウザー、画面サイズ、CPU・回線制限で比較する。初回はキャッシュを無効にし、再訪はキャッシュを有効にした同じ条件で別に記録する。各条件を交互に 5 回以上計測する。
2. 起動ボタンを押す前に Network を確認し、転送量を記録する。静的 HTML のページでは、起動操作前に `/flutter/` のリクエストが発生しないことを確認する。フォントなど配信元が異なるリクエストも記録する。
3. 起動してカウンターを操作し、DevTools のトップフレームで下記を実行する。起動による追加転送量は Network で確認する。LCP は Performance パネルに記録し、Flutter の本文の可視化時刻には `article-visible` を使う。

```js
const time = name => performance.getEntriesByName(name, 'mark').at(-1)?.startTime;
console.table({
  articleVisibleMs: time('article-visible'),
  demoStartupMs: time('demo-ready') - time('demo-requested'),
});
```

`article-visible` は本文を配置した後のブラウザーの描画機会を使った近似値。`demo-ready` もデモを描画した後のマークで、カウンターを実際に操作できることは別途確認する。中央値と範囲を端末・キャッシュ条件ごとに記録する。ローカル HTTP の値を基準にし、公開先での圧縮やキャッシュの効果は配信環境で測る。
