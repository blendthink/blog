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

1. 同じブラウザー、画面サイズ、CPU・回線制限で比較する。初回の直前にブラウザーの HTTP キャッシュを消去し、デモ操作後に同じ URL を開いて再訪を測る。構成を交互に切り替え、各条件を 5 回以上計測する。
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

## 計測結果（2026-12-11）

Apple M2、macOS 27.2.1、ヘッドレス Chrome 159.0.8154.58、1,280 × 800、DPR 1。Flutter 3.50.3 の上記 JS リリースビルドをループバック HTTP で配信した。同一オリジンのレスポンスは圧縮なし、`Cache-Control: public, max-age=600`。CPU と回線の制限は設定していない。1 つのブラウザープロセスで構成ごとの試行順を交互にし、初回と再訪を各 5 回測った。転送量は Chrome DevTools Protocol の `Network.loadingFinished.encodedDataLength` の合計。起動前のリクエストが落ち着いた時点で区切った。

表は中央値。時間は最小–最大を括弧内に記載した。MB は 1,000,000 バイト。

| 構成 | HTTP キャッシュ | 本文表示の近似値 | 起動からデモ描画まで | 起動前の転送 | 起動後の追加転送 |
| --- | --- | ---: | ---: | ---: | ---: |
| Flutter で本文も表示 | 初回 | 169 ms（165–203） | 36 ms（35–41） | 7.39 MB | 0 B |
| 静的 HTML と遅延 `iframe` | 初回 | 20 ms（14–32） | 179 ms（171–183） | 2,323 B | 7.30 MB |
| Flutter で本文も表示 | 再訪 | 172 ms（171–177） | 37 ms（35–39） | 0 B | 0 B |
| 静的 HTML と遅延 `iframe` | 再訪 | 34 ms（24–42） | 188 ms（179–190） | 0 B | 0 B |

静的 HTML は全試行で起動前の Flutter リクエストが 0 件だった。LCP の中央値は初回・再訪ともに 36 ms。Flutter 版では LCP エントリを取得できなかった。両構成ともすべての試行でカウンターをクリックし、更新後の `demo-interaction` マークを確認した。Flutter の起動時には `fonts.gstatic.com` へのリクエストも観測した。

この条件では、静的 HTML が本文を早く表示し、約 7.3 MB の転送を起動操作まで繰り延べた。再訪時も `iframe` 側のデモ描画まで約 0.19 秒かかった。初期ロードの計測は PC を対象とする。採用の判断には、回線を制限した条件、配信環境での圧縮・キャッシュ、複数デモでのエンジン共有を含める。

## 圧縮配信と回線制限での計測（2026-12-11）

上と同じ PC、Chrome、リリースビルドで、ローカルの HTML・JS・Wasm などを Brotli（品質 5）で事前圧縮して配信した。Chrome DevTools Protocol で下り 5 Mbps、上り 1 Mbps、応答遅延 100 ms を設定し、初回アクセスと再訪を各構成で 5 回ずつ測った。初回のローカルリクエストに圧縮と回線制限が適用されたことを確認した。 [Chrome DevTools Protocol の Network リファレンス](https://chromedevtools.github.io/devtools-protocol/tot/Network/#method-emulateNetworkConditionsByRule)

| 構成 | HTTP キャッシュ | 本文表示の近似値 | 起動からデモ描画まで | 起動から操作確認まで | 起動前の転送 | 起動後の追加転送 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Flutter で本文も表示 | 初回 | 4,321 ms（4,304–4,346） | 28 ms（17–45） | 79 ms（67–106） | 2.51 MB | 0 B |
| 静的 HTML と遅延 `iframe` | 初回 | 124 ms（123–127） | 4,328 ms（4,317–4,335） | 4,395 ms（4,394–4,408） | 1,169 B | 2.42 MB |
| Flutter で本文も表示 | 再訪 | 165 ms（148–201） | 39 ms（21–47） | 97 ms（70–108） | 0 B | 0 B |
| 静的 HTML と遅延 `iframe` | 再訪 | 29 ms（18–35） | 186 ms（157–199） | 256 ms（234–271） | 0 B | 0 B |

表は中央値と最小–最大。操作確認は、デモ描画のマークが出た直後に計測スクリプトがカウンターをクリックし、更新後の `demo-interaction` が記録されるまでの時間。自動クリックにかかる時間を含む。静的 HTML 版の初回 LCP は中央値 140 ms で、起動前の Flutter リクエストは全試行で 0 件だった。外部フォントへのリクエストは今回も発生した。

静的 HTML 版は本文を約 0.12 秒で表示した。デモを初めて操作するまでには起動ボタンから約 4.4 秒かかった。キャッシュ済みの再訪では約 0.26 秒だった。Flutter 版は本文が表示されるまで約 4.3 秒かかり、表示後のデモは約 0.08 秒で操作を確認できた。この差を基準に、Cloudflare の検証環境で実際の転送量とキャッシュの効果を確認する。

## Cloudflare Workers Static Assets での検証

上記のリリースビルドを作成し、このディレクトリで実行する。ステージング先には `/html/` の本文と `/flutter/` の Flutter Web ビルドを置く。

```sh
asset_dir=$(mise exec -- node stage-static-assets.mjs)
mise exec -- ../../node_modules/.bin/cf deploy "$asset_dir" --dry-run --no-provision
```

### Cloudflare 実配信の計測（2026-12-13）

静的レスポンスは `Content-Encoding: gzip`（curl で観測）、`Cache-Control: public, max-age=0, must-revalidate`。Wasm には `ETag` が付いた。

同じ PC のヘッドレス Chrome 159.0.8154.58（1,280 × 800、DPR 1）で、下り 5 Mbps、上り 1 Mbps、応答遅延 100 ms の条件を適用した。Flutter 3.50.3 の自己配信 JS リリースビルドを使い、各構成の初回と再訪を 5 回ずつ計測した。以下は中央値で、括弧内は最小–最大。操作確認までの時間にはデモ描画後の自動クリックを含む。

| 構成 | HTTP キャッシュ | 本文表示の近似値 | 起動からデモ描画まで | 起動から操作確認まで | 起動前の転送 | 起動後の追加転送 |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Flutter で本文も表示 | 初回 | 4,806 ms（4,779–6,242） | 34 ms（31–47） | 84 ms（81–96） | 2.82 MB | 0 B |
| 静的 HTML と遅延 `iframe` | 初回 | 125 ms（122–479） | 4,806 ms（4,802–4,865） | 4,877 ms（4,871–4,940） | 1,835 B | 2.73 MB |
| Flutter で本文も表示 | 再訪 | 751 ms（735–795） | 34 ms（20–48） | 85 ms（82–98） | 4,073 B | 0 B |
| 静的 HTML と遅延 `iframe` | 再訪 | 127 ms（124–133） | 750 ms（704–798） | 821 ms（779–870） | 1,541 B | 4,052 B |

全 20 試行でカウンターの更新を確認した。静的 HTML 版では全試行で起動前の Flutter リクエストが 0 件で、初回の LCP は中央値 136 ms だった。Flutter 版の LCP エントリは取得できなかった。
