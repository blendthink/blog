# キャンバスの凍結と解凍

96 枚のタイルを並べた小さなキャンバスで、Flutter の Widget を画像に切り替える。タイルを選んで **凍結** を押すと画像を表示する。凍結中もキャンバスを移動・ズームできる。**解凍** すると、選択を保ったままタイルを再操作できる。

## 実行

```sh
cd experiments/offscreen_canvas
mise exec -- flutter pub get
mise exec -- flutter analyze --no-pub
mise exec -- flutter build web --release --no-pub --no-web-resources-cdn
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

Chrome で `http://127.0.0.1:8000/` を開く。表示される処理時間は、別ツリーの構築から `toImage` の完了と後片付けまで。ボタンを押してから画像が画面に現れるまでの時間や、フレーム時間とは区別する。

## 描画の仕組み

表示用と画像生成用で同じ `TileScene` と選択データを使う。画像生成時は独自の `BuildOwner` と `PipelineOwner` に Widget をマウントして、固定サイズでレイアウト、合成情報の更新、ペイントを実行する。描画した `RenderRepaintBoundary` を `toImage` で画像化し、生成用ツリーを破棄する。独立したツリーに必要な `Directionality` は呼び出し側から渡す。 [PipelineOwner](https://api.flutter.dev/flutter/rendering/PipelineOwner-class.html) · [RenderRepaintBoundary.toImage](https://api.flutter.dev/flutter/rendering/RenderRepaintBoundary/toImage.html)

画像の表示と Widget の表示を `InteractiveViewer` の内側で切り替える。タイルの選択はキャンバスの状態に保持し、解凍時に画像を破棄する。

## 検証結果

Flutter 3.50.3、Apple M2、macOS 27.2.1、ヘッドレス Chrome 159.0.8154.58、1,000 × 720、DPR 1。ローカル HTTP でデバッグ版と JS リリース版を配信し、起動後に同じページで凍結と解凍を繰り返した。どちらのビルドでも、選択済みタイルを含む画面領域の画素が凍結前・凍結中・解凍後で一致した。凍結中のタイル選択は無効で、パンとズームは動作した。解凍後は選択を再操作できた。

リリース版の 576 × 384 px の画像生成は 5 回の中央値が 5.7 ms（4.3–12.6 ms）。画像生成の間隔はブラウザーの `performance.mark` で計測した。

## パン・ズームの比較

上のリリースビルドを配信した状態で計測する。Node.js と Chrome が必要。以下の Chrome のパスは macOS の例。

```sh
node benchmark.mjs "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" http://127.0.0.1:8000/
```

Apple M2、macOS 27.2.1、Flutter 3.50.3、JS リリース版（CanvasKit、`--no-web-resources-cdn`）、ヘッドレス Chrome 159.0.8154.58、1,000 × 720、ブラウザー DPR 1。ローカル HTTP 配信で各試行を新規ブラウザーコンテキストから開始した。576 × 384 論理ピクセルのキャンバスに、同じタイル数・配置で同じパンと 0.75〜1.25 倍のズームを適用した。各条件 3 回。凍結条件では計測開始前に画像を作成した。

- フレーム間隔はウォームアップ 1 秒後の約 2 秒間、`requestAnimationFrame` の間隔を集計した。値は描画の間隔をみる目安。 [requestAnimationFrame](https://developer.mozilla.org/en-US/docs/Web/API/Window/requestAnimationFrame)
- メインスレッドの処理時間はアニメーション全体の Chrome DevTools Protocol の `TaskDuration` の増分を観測フレーム数で割った値。GC 後の JS ヒープには同プロトコルの `JSHeapUsedSize` を使った。 [Performance](https://chromedevtools.github.io/devtools-protocol/tot/Performance/) · [HeapProfiler](https://chromedevtools.github.io/devtools-protocol/tot/HeapProfiler/)
- 凍結画像の非圧縮 RGBA 1 枚の理論容量は、1× で 0.84 MiB、2× で 3.38 MiB、3× で 7.59 MiB。実際の GPU 使用量、CanvasKit の Wasm メモリ、生成時のピークは今回の計測対象外。

フレーム間隔は 3 回分をまとめて集計した。メインスレッドの処理時間、JS ヒープ、ページごとに最初の画像を生成する時間は、各試行の値の中央値。

| タイル数 | 表示 | フレーム間隔 p50 / p95 (ms) | 25 ms 超 | メインスレッド (ms/フレーム) | JS ヒープ (MiB) | 画像生成 (ms) |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 96 | Widget | 16.7 / 16.7 | 0/358 | 2.76 | 9.10 | — |
| 96 | 凍結 1× | 16.7 / 16.8 | 0/359 | 2.31 | 9.09 | 31.9 |
| 96 | 凍結 2× | 16.7 / 16.8 | 0/357 | 1.90 | 9.11 | 41.1 |
| 96 | 凍結 3× | 16.7 / 16.8 | 0/358 | 1.94 | 9.11 | 55.3 |
| 384 | Widget | 16.7 / 16.8 | 0/358 | 3.38 | 9.50 | — |
| 384 | 凍結 1× | 16.7 / 16.8 | 0/359 | 1.98 | 9.21 | 36.0 |
| 384 | 凍結 2× | 16.7 / 16.7 | 0/359 | 2.13 | 9.22 | 45.9 |
| 384 | 凍結 3× | 16.7 / 16.8 | 0/359 | 2.11 | 9.22 | 59.0 |
| 1,536 | Widget | 16.7 / 16.7 | 0/358 | 5.53 | 11.07 | — |
| 1,536 | 凍結 1× | 16.7 / 16.7 | 0/360 | 2.08 | 9.22 | 39.9 |
| 1,536 | 凍結 2× | 16.7 / 16.7 | 0/358 | 2.10 | 9.24 | 44.4 |
| 1,536 | 凍結 3× | 16.7 / 16.7 | 0/359 | 2.11 | 9.23 | 51.1 |
| 6,144 | Widget | 16.7 / 16.7 | 0/358 | 13.53 | 17.38 | — |
| 6,144 | 凍結 1× | 16.7 / 16.8 | 0/359 | 1.75 | 9.22 | 66.6 |
| 6,144 | 凍結 2× | 16.7 / 16.7 | 0/358 | 2.03 | 9.24 | 69.3 |
| 6,144 | 凍結 3× | 16.7 / 16.8 | 0/359 | 2.03 | 9.25 | 77.3 |

今回の 60 Hz 相当の環境では、どの条件もフレーム間隔の p95 は 16.7〜16.8 ms だった。6,144 タイルでは、凍結でメインスレッドの処理が 13.53 ms/フレームから 1.75〜2.03 ms/フレームに、JS ヒープが 17.38 MiB から 9.22〜9.25 MiB に減った。1× から 3× に上げると画像の理論容量は 9 倍になり、最初の画像生成は 66.6 ms から 77.3 ms に増えた。
