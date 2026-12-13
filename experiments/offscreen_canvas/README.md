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

上のリリースビルドを配信した状態で計測する。Node.js と Chrome が必要。以下の Chrome のパスは macOS の例。スクリプトは各試行の結果を JSON Lines で出力する。

```sh
node benchmark.mjs "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" http://127.0.0.1:8000/
```

Apple M2、macOS 27.2.1、Flutter 3.50.3、JS リリース版（CanvasKit、`--no-web-resources-cdn`）、ヘッドレス Chrome 159.0.8154.58、1,000 × 720、ブラウザー DPR 1。ローカル HTTP 配信で各試行を新規ブラウザーコンテキストから開始した。576 × 384 論理ピクセルのキャンバスに、同じタイル数・配置で同じパンと 0.75〜1.25 倍のズームを適用した。各条件 3 回。画像を使う方式は計測前に画像を生成した。

- Widget は、タイルを通常の Widget ツリーとして描画する基準。
- `RepaintBoundary` は、ズーム・パンの変換より内側でタイルのまとまり全体を 1 つの再描画境界で包む。描画コマンドの再利用やエンジンのキャッシュ判断に任せる。 [RepaintBoundary](https://api.flutter.dev/flutter/widgets/RepaintBoundary-class.html)
- `SnapshotWidget` は、同じ位置で `SnapshotController.allowSnapshotting` を有効にし、子ツリーを保持したまま画像を描画する。画像生成に使うピクセル比は、そのサブツリーの `MediaQuery` に設定した。 [SnapshotWidget](https://api.flutter.dev/flutter/widgets/SnapshotWidget-class.html) · [SnapshotPainter](https://api.flutter.dev/flutter/widgets/SnapshotPainter/paintSnapshot.html)
- 独立凍結は、別ツリーから生成した画像で表示中のタイルの Widget ツリーを置き換える。

フレーム間隔はウォームアップ 1 秒後の約 2 秒間、`requestAnimationFrame` の間隔を 3 回分まとめて集計した。値は描画の間隔をみる目安。 [requestAnimationFrame](https://developer.mozilla.org/en-US/docs/Web/API/Window/requestAnimationFrame)

メインスレッドの処理時間はアニメーション全体の Chrome DevTools Protocol の `TaskDuration` の増分を観測フレーム数で割った値。GC 後の JS ヒープには同プロトコルの `JSHeapUsedSize` を使った。両方とも 3 回の中央値を掲載した。 [Performance](https://chromedevtools.github.io/devtools-protocol/tot/Performance/) · [HeapProfiler](https://chromedevtools.github.io/devtools-protocol/tot/HeapProfiler/)

画像を使う 2 方式の非圧縮 RGBA 1 枚の理論容量は、1× で 0.84 MiB、2× で 3.38 MiB、3× で 7.59 MiB。実際の GPU 使用量、CanvasKit の Wasm メモリ、生成時のピークは今回の計測対象外。表の画像生成時間は独立凍結でページごとに最初の画像を作る時間の中央値。

| タイル数 | 表示 | フレーム間隔 p50 / p95 (ms) | 25 ms 超 | メインスレッド (ms/フレーム) | JS ヒープ (MiB) | 画像生成 (ms) |
| ---: | --- | ---: | ---: | ---: | ---: | ---: |
| 96 | Widget | 16.7 / 16.7 | 0/358 | 2.62 | 9.12 | — |
| 96 | RepaintBoundary | 16.7 / 16.7 | 0/358 | 2.28 | 9.21 | — |
| 96 | SnapshotWidget 1× | 16.7 / 16.8 | 0/360 | 1.86 | 9.18 | — |
| 96 | SnapshotWidget 2× | 16.7 / 16.7 | 0/358 | 2.31 | 9.19 | — |
| 96 | SnapshotWidget 3× | 16.7 / 16.7 | 0/359 | 2.20 | 9.18 | — |
| 96 | 独立凍結 1× | 16.7 / 16.8 | 0/359 | 2.12 | 9.11 | 31.6 |
| 96 | 独立凍結 2× | 16.7 / 16.8 | 0/358 | 2.15 | 9.13 | 40.1 |
| 96 | 独立凍結 3× | 16.7 / 16.8 | 0/358 | 2.07 | 9.13 | 55.1 |
| 384 | Widget | 16.7 / 16.7 | 0/359 | 3.49 | 9.51 | — |
| 384 | RepaintBoundary | 16.7 / 16.8 | 0/358 | 2.33 | 9.62 | — |
| 384 | SnapshotWidget 1× | 16.7 / 16.7 | 0/360 | 2.33 | 9.55 | — |
| 384 | SnapshotWidget 2× | 16.7 / 16.8 | 0/359 | 2.18 | 9.58 | — |
| 384 | SnapshotWidget 3× | 16.7 / 16.7 | 0/358 | 2.21 | 9.58 | — |
| 384 | 独立凍結 1× | 16.7 / 16.8 | 0/359 | 2.18 | 9.22 | 35.9 |
| 384 | 独立凍結 2× | 16.7 / 16.8 | 0/358 | 2.10 | 9.24 | 45.3 |
| 384 | 独立凍結 3× | 16.7 / 16.7 | 0/357 | 2.35 | 9.24 | 58.3 |
| 1,536 | Widget | 16.7 / 16.7 | 0/358 | 5.45 | 11.10 | — |
| 1,536 | RepaintBoundary | 16.7 / 16.7 | 0/359 | 3.34 | 11.20 | — |
| 1,536 | SnapshotWidget 1× | 16.7 / 16.7 | 0/360 | 1.93 | 11.13 | — |
| 1,536 | SnapshotWidget 2× | 16.7 / 16.8 | 0/359 | 2.17 | 11.15 | — |
| 1,536 | SnapshotWidget 3× | 16.7 / 16.7 | 0/357 | 2.48 | 11.15 | — |
| 1,536 | 独立凍結 1× | 16.7 / 16.7 | 0/359 | 1.46 | 9.24 | 39.8 |
| 1,536 | 独立凍結 2× | 16.7 / 16.8 | 0/359 | 2.30 | 9.25 | 43.9 |
| 1,536 | 独立凍結 3× | 16.7 / 16.8 | 0/360 | 2.29 | 9.26 | 50.5 |
| 6,144 | Widget | 16.7 / 16.8 | 0/359 | 13.43 | 17.40 | — |
| 6,144 | RepaintBoundary | 16.7 / 16.7 | 0/357 | 5.67 | 17.47 | — |
| 6,144 | SnapshotWidget 1× | 16.7 / 16.7 | 0/359 | 1.82 | 17.44 | — |
| 6,144 | SnapshotWidget 2× | 16.7 / 16.7 | 0/358 | 2.16 | 17.45 | — |
| 6,144 | SnapshotWidget 3× | 16.7 / 16.8 | 0/358 | 2.16 | 17.46 | — |
| 6,144 | 独立凍結 1× | 16.7 / 16.8 | 0/359 | 1.95 | 9.25 | 65.8 |
| 6,144 | 独立凍結 2× | 16.7 / 16.8 | 0/359 | 2.52 | 9.26 | 69.9 |
| 6,144 | 独立凍結 3× | 16.7 / 16.7 | 0/358 | 2.30 | 9.27 | 78.2 |

約 60 Hz の計測環境で、全条件のフレーム間隔の p95 は 16.7〜16.8 ms だった。6,144 タイルではメインスレッドの処理が Widget の 13.43 ms/フレームから RepaintBoundary で 5.67 ms/フレーム、SnapshotWidget と独立凍結では 1.82〜2.52 ms/フレームに減った。SnapshotWidget の JS ヒープは Widget に近い 17.44〜17.46 MiB で、独立凍結では 9.25〜9.27 MiB まで減った。

## GPU と CanvasKit の Wasm メモリの計測

上と同じ Chrome・ビルド・DPR・パンとズームで、96・384・1,536・6,144 タイルのそれぞれで、Widget、RepaintBoundary、SnapshotWidget 1×・2×・3×、独立凍結 1×・2×・3×を各 3 回計測する。GPU プロセスを試行間で共有しないように、各試行で Chrome とプロファイルを新規に起動する。

```sh
node benchmark.mjs "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" http://127.0.0.1:8000/ --memory
```

- **GPU** は Chrome DevTools Protocol の詳細メモリダンプから、GPU プロセスの `gpu` の `size` を取る。1,000 × 720 の同じタブの空ページを基準に、パン・ズームと GC が終わった直後の値との差を集計する。Apple M2 の ANGLE Metal バックエンドで取得した。値には Chrome の合成用サーフェスや共有リソースなども含まれる。 [Chrome の GPU メモリトレース](https://chromium.googlesource.com/chromium/src/+/main/docs/memory-infra/probe-gpu.md) · [Tracing API](https://chromedevtools.github.io/devtools-protocol/tot/Tracing/)
- **Wasm** は計測ページの `flutterCanvasKit.HEAPU8.buffer.byteLength` から、シーン準備後とパン・ズーム後の線形メモリ容量を取る。CanvasKit のアロケーター内で使用中のバイト数や OS 上の常駐量との区別が必要。 [Emscripten の HEAPU8](https://emscripten.org/docs/api_reference/preamble.js.html) · [WebAssembly.Memory.buffer](https://developer.mozilla.org/en-US/docs/WebAssembly/Reference/JavaScript_interface/Memory/buffer)

| タイル数 | 描画方式 | GPU プロセスの計測値の中央値 (MiB) | 空ページとの差 (MiB、中央値［範囲］) | Wasm 容量 準備後 → 操作後 (MiB) |
| ---: | --- | ---: | ---: | ---: |
| 96 | Widget | 75.0 | 22.0 ［21.8〜27.6］ | 32 → 32 |
| 96 | RepaintBoundary | 80.7 | 27.4 ［23.9〜29.1］ | 32 → 32 |
| 96 | SnapshotWidget 1× | 86.8 | 35.7 ［31.6〜35.7］ | 32 → 32 |
| 96 | SnapshotWidget 2× | 107.9 | 57.1 ［54.8〜60.6］ | 32 → 32 |
| 96 | SnapshotWidget 3× | 149.5 | 96.3 ［90.9〜96.4］ | 32 → 32 |
| 96 | 独立凍結 1× | 83.2 | 30.2 ［30.1〜35.6］ | 32 → 32 |
| 96 | 独立凍結 2× | 107.9 | 54.8 ［53.3〜60.5］ | 32 → 32 |
| 96 | 独立凍結 3× | 149.4 | 97.7 ［90.9〜98.2］ | 32 → 32 |
| 384 | Widget | 80.4 | 27.5 ［20.0〜29.7］ | 32 → 32 |
| 384 | RepaintBoundary | 80.5 | 27.6 ［21.9〜27.6］ | 32 → 32 |
| 384 | SnapshotWidget 1× | 88.9 | 35.9 ［32.5〜37.3］ | 32 → 32 |
| 384 | SnapshotWidget 2× | 107.9 | 54.8 ［54.8〜60.5］ | 32 → 32 |
| 384 | SnapshotWidget 3× | 145.9 | 93.2 ［90.9〜96.6］ | 32 → 32 |
| 384 | 独立凍結 1× | 83.2 | 30.6 ［30.2〜38.0］ | 32 → 32 |
| 384 | 独立凍結 2× | 113.3 | 61.9 ［56.3〜62.7］ | 32 → 32 |
| 384 | 独立凍結 3× | 148.9 | 96.3 ［91.0〜97.9］ | 32 → 32 |
| 1,536 | Widget | 80.9 | 28.1 ［27.8〜29.8］ | 32 → 32 |
| 1,536 | RepaintBoundary | 82.4 | 29.5 ［23.9〜31.9］ | 32 → 32 |
| 1,536 | SnapshotWidget 1× | 84.6 | 33.7 ［30.2〜36.0］ | 32 → 32 |
| 1,536 | SnapshotWidget 2× | 113.5 | 60.5 ［55.2〜63.9］ | 32 → 32 |
| 1,536 | SnapshotWidget 3× | 149.6 | 96.3 ［94.8〜96.6］ | 32 → 32 |
| 1,536 | 独立凍結 1× | 89.0 | 36.0 ［30.3〜36.0］ | 32 → 32 |
| 1,536 | 独立凍結 2× | 109.4 | 58.8 ［54.9〜60.4］ | 32 → 32 |
| 1,536 | 独立凍結 3× | 149.7 | 96.7 ［91.0〜98.1］ | 32 → 32 |
| 6,144 | Widget | 82.1 | 29.0 ［29.0〜30.3］ | 32 → 32 |
| 6,144 | RepaintBoundary | 82.1 | 29.1 ［28.8〜31.4］ | 32 → 32 |
| 6,144 | SnapshotWidget 1× | 89.4 | 36.8 ［36.2〜37.7］ | 32 → 32 |
| 6,144 | SnapshotWidget 2× | 109.7 | 56.6 ［55.1〜64.1］ | 32 → 32 |
| 6,144 | SnapshotWidget 3× | 150.0 | 94.8 ［92.8〜96.8］ | 32 → 32 |
| 6,144 | 独立凍結 1× | 89.5 | 36.3 ［36.3〜37.9］ | 32 → 32 |
| 6,144 | 独立凍結 2× | 113.6 | 60.7 ［54.9〜60.8］ | 32 → 32 |
| 6,144 | 独立凍結 3× | 146.0 | 93.0 ［91.3〜98.6］ | 32 → 32 |

96 試行のすべてで、CanvasKit の Wasm 線形メモリ容量はシーン準備後・操作後ともに 32 MiB だった。

空ページとの差の中央値は、Widget で 22.0〜29.0 MiB、RepaintBoundary で 27.4〜29.5 MiB。SnapshotWidget と独立凍結では、タイル数と描画方式をまたいで 1× が 30.2〜36.8 MiB、2× が 54.8〜61.9 MiB、3× が 93.0〜97.7 MiB だった。キャンバスの論理サイズを固定した今回の計測では、タイル数より画像のピクセル比による差が大きかった。

対照実験として、別の試行で 16 MiB 相当の WebGL テクスチャを追加すると、Chrome の GPU プロセスの計測値は 27.8 MiB 増えた。また、CanvasKit の `Malloc` で線形メモリ容量が 32 MiB から 64 MiB に拡張され、`Free` の後も 64 MiB だった。前者は Chrome 全体のリソースの変化を含み、後者はアロケーターの空き領域も含む。
