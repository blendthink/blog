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

Chrome で `http://127.0.0.1:8000/` を開く。表示中の描画境界を画像化する方式は `http://127.0.0.1:8000/?mode=boundary-image` で試せる。表示される時間は各方式の画像生成処理を測った値。

## 描画の仕組み

表示用と画像生成用で同じ `TileScene` と選択データを使う。画像生成時は独自の `BuildOwner` と `PipelineOwner` に Widget をマウントして、固定サイズでレイアウト、合成情報の更新、ペイントを実行する。描画した `RenderRepaintBoundary` を `toImage` で画像化し、生成用ツリーを破棄する。独立したツリーに必要な `Directionality` は呼び出し側から渡す。 [PipelineOwner](https://api.flutter.dev/flutter/rendering/PipelineOwner-class.html) · [RenderRepaintBoundary.toImage](https://api.flutter.dev/flutter/rendering/RenderRepaintBoundary/toImage.html)

共通の `FreezeView` を `InteractiveViewer` の内側に置き、画像と Widget を切り替える。タイルの選択はキャンバスの状態に保持し、画像は `FreezeController` が所有して解凍時に破棄する。 [共通 API の設計](../../docs/architecture.md#デモ共通の凍結解凍)

## 検証結果

Flutter 3.50.3、Apple M2、macOS 27.2.1、ヘッドレス Chrome 159.0.8154.58、1,000 × 720、DPR 1。ローカル HTTP でデバッグ版と JS リリース版を配信し、起動後に同じページで凍結と解凍を繰り返した。どちらのビルドでも、選択済みタイルを含む画面領域の画素が凍結前・凍結中・解凍後で一致した。凍結中のタイル選択は無効で、パンとズームは動作した。解凍後は選択を再操作できた。

リリース版の 576 × 384 px の画像生成は 5 回の中央値が 5.7 ms（4.3–12.6 ms）。画像生成の間隔はブラウザーの `performance.mark` で計測した。

## パン・ズームの比較

以下の数値は共通 API へ移行する前の比較で得たもの。

上のリリースビルドを配信した状態で実行する。スクリプトは各試行のフレームとメモリの計測結果を JSON Lines で出力する。以下の Chrome のパスは macOS の例。

```sh
node benchmark.mjs "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" http://127.0.0.1:8000/ --memory
```

Apple M2、macOS 27.2.1、Flutter 3.50.3、JS リリース版（CanvasKit、`--no-web-resources-cdn`）、ヘッドレス Chrome 159.0.8154.58、ANGLE Metal、1,000 × 720、ブラウザー DPR 1。ローカル HTTP で配信し、試行ごとに新しい Chrome とプロファイルを起動した。576 × 384 論理ピクセルのキャンバスで同じパンと 0.75〜1.25 倍のズームを実行した。96・384・1,536・6,144 タイルの各条件を 3 回計測した。画像を使う方式では操作の計測前に画像を生成した。

- Widget はタイルを通常の Widget ツリーとして描画する基準。
- `RepaintBoundary` は、同じタイル全体を 1 つの再描画境界で包む。再描画の範囲とキャッシュは Flutter に任せる。 [RepaintBoundary](https://api.flutter.dev/flutter/widgets/RepaintBoundary-class.html)
- `SnapshotWidget` は子ツリーを保持したまま画像を描画する。画像のピクセル比はその内部の `MediaQuery` で設定する。 [SnapshotWidget](https://api.flutter.dev/flutter/widgets/SnapshotWidget-class.html)
- `RepaintBoundary.toImage` はペイント済みのタイルを画像にし、表示中の Widget ツリーを `RawImage` に置き換える。描画境界はパン・ズームの変換より内側に置く。 [RenderRepaintBoundary.toImage](https://api.flutter.dev/flutter/rendering/RenderRepaintBoundary/toImage.html)
- 独立凍結は別ツリーで描画した画像を使い、同じ `RawImage` に切り替える。

画像のピクセル比は各方式で 1×・2×・3×を使った。非圧縮 RGBA 1 枚の理論容量は順に 0.84 MiB、3.38 MiB、7.59 MiB。

- **フレーム間隔**はウォームアップ 1 秒後の約 2 秒間の `requestAnimationFrame` を集計した。ブラウザーの描画周期の目安。 [requestAnimationFrame](https://developer.mozilla.org/en-US/docs/Web/API/Window/requestAnimationFrame)
- **メインスレッド**はアニメーション全体の `TaskDuration` の増分を観測フレーム数で割った。**JS ヒープ**は操作後に GC を行った時点の `JSHeapUsedSize`。 [Performance](https://chromedevtools.github.io/devtools-protocol/tot/Performance/) · [HeapProfiler](https://chromedevtools.github.io/devtools-protocol/tot/HeapProfiler/)
- **GPU** は Chrome の GPU プロセスが報告する割り当て量の、操作後と同じタブの空ページとの差。Chrome の合成や共有リソースも含む。 [Chrome の GPU メモリトレース](https://chromium.googlesource.com/chromium/src/+/main/docs/memory-infra/probe-gpu.md)
- **Wasm** はシーン準備後と操作後の `flutterCanvasKit.HEAPU8.buffer.byteLength`。CanvasKit の線形メモリ容量で、アロケーター内の空き領域も含む。 [WebAssembly.Memory.buffer](https://developer.mozilla.org/en-US/docs/WebAssembly/Reference/JavaScript_interface/Memory/buffer)
- **画像生成**は `toImage` と独立凍結の初回の実行時間。`toImage` の計測は、表示ツリーのペイントを待った後に開始した。

全 44 条件の結果。フレーム間隔と 25 ms 超の回数は 3 試行分をまとめた。メインスレッド、JS ヒープ、GPU の差、画像生成は各試行の値の中央値。GPU の角括弧内は 3 試行の範囲。

| タイル数 | 描画方式 | フレーム間隔 p50 / p95 (ms) | 25 ms 超 | メインスレッド (ms/フレーム) | JS ヒープ (MiB) | GPU 空ページとの差 (MiB) | 画像生成 (ms) |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 96 | Widget | 16.7 / 16.7 | 0/359 | 2.27 | 9.13 | 22.1 [20.1–29.2] | — |
| 96 | RepaintBoundary | 16.7 / 16.8 | 0/358 | 1.95 | 9.22 | 22.0 [21.9–23.7] | — |
| 96 | SnapshotWidget 1× | 16.7 / 16.7 | 0/358 | 2.11 | 9.17 | 30.3 [30.0–31.7] | — |
| 96 | SnapshotWidget 2× | 16.7 / 16.8 | 0/359 | 2.13 | 9.19 | 56.3 [56.3–57.0] | — |
| 96 | SnapshotWidget 3× | 16.7 / 16.7 | 0/359 | 2.08 | 9.18 | 90.9 [90.9–98.3] | — |
| 96 | toImage 1× | 16.7 / 16.8 | 0/357 | 1.91 | 9.14 | 31.6 [30.2–35.7] | 41.4 |
| 96 | toImage 2× | 16.7 / 16.8 | 0/359 | 2.00 | 9.16 | 54.8 [54.8–61.9] | 49.4 |
| 96 | toImage 3× | 16.7 / 16.7 | 0/359 | 2.10 | 9.15 | 91.0 [90.9–92.0] | 63.5 |
| 96 | 独立凍結 1× | 16.7 / 16.7 | 0/360 | 2.09 | 9.12 | 31.8 [30.2–35.9] | 32.9 |
| 96 | 独立凍結 2× | 16.7 / 16.7 | 0/359 | 2.12 | 9.13 | 56.5 [56.4–60.4] | 41.2 |
| 96 | 独立凍結 3× | 16.7 / 16.7 | 0/358 | 2.11 | 9.13 | 91.4 [89.3–96.4] | 56.1 |
| 384 | Widget | 16.7 / 16.8 | 0/359 | 2.94 | 9.53 | 27.6 [22.0–47.0] | — |
| 384 | RepaintBoundary | 16.7 / 16.7 | 0/358 | 2.27 | 9.62 | 28.9 [23.5–29.1] | — |
| 384 | SnapshotWidget 1× | 16.7 / 16.8 | 0/360 | 1.87 | 9.56 | 32.0 [28.1–32.2] | — |
| 384 | SnapshotWidget 2× | 16.7 / 16.7 | 0/359 | 2.13 | 9.57 | 57.0 [54.7–60.3] | — |
| 384 | SnapshotWidget 3× | 16.7 / 16.7 | 0/358 | 2.10 | 9.58 | 96.4 [94.7–96.6] | — |
| 384 | toImage 1× | 16.7 / 16.8 | 0/357 | 2.13 | 9.17 | 30.2 [30.1–37.4] | 41.1 |
| 384 | toImage 2× | 16.7 / 16.7 | 0/358 | 2.06 | 9.19 | 56.2 [54.8–56.3] | 49.7 |
| 384 | toImage 3× | 16.7 / 16.8 | 0/359 | 2.20 | 9.18 | 90.9 [90.8–90.9] | 65.3 |
| 384 | 独立凍結 1× | 16.7 / 16.7 | 0/359 | 2.12 | 9.22 | 35.9 [34.0–37.3] | 36.6 |
| 384 | 独立凍結 2× | 16.7 / 16.8 | 0/358 | 2.00 | 9.25 | 57.2 [56.4–60.4] | 45.5 |
| 384 | 独立凍結 3× | 16.7 / 16.7 | 0/359 | 2.11 | 9.24 | 96.5 [92.3–98.0] | 59.7 |
| 1,536 | Widget | 16.7 / 16.8 | 0/359 | 5.28 | 11.10 | 27.9 [22.4–28.0] | — |
| 1,536 | RepaintBoundary | 16.7 / 16.8 | 0/360 | 3.15 | 11.20 | 22.4 [22.3–28.0] | — |
| 1,536 | SnapshotWidget 1× | 16.7 / 16.7 | 0/360 | 1.94 | 11.15 | 31.7 [30.1–36.0] | — |
| 1,536 | SnapshotWidget 2× | 16.7 / 16.8 | 0/358 | 2.33 | 11.15 | 55.4 [54.9–57.1] | — |
| 1,536 | SnapshotWidget 3× | 16.7 / 16.8 | 0/358 | 1.91 | 11.16 | 92.5 [91.0–96.7] | — |
| 1,536 | toImage 1× | 16.7 / 16.7 | 0/359 | 1.99 | 9.26 | 30.4 [30.4–30.5] | 42.7 |
| 1,536 | toImage 2× | 16.7 / 16.7 | 0/358 | 2.06 | 9.27 | 55.1 [55.0–60.8] | 47.8 |
| 1,536 | toImage 3× | 16.7 / 16.7 | 0/359 | 1.99 | 9.26 | 96.7 [91.0–98.2] | 54.6 |
| 1,536 | 独立凍結 1× | 16.7 / 16.7 | 0/360 | 2.14 | 9.24 | 30.3 [30.3–35.9] | 40.2 |
| 1,536 | 独立凍結 2× | 16.7 / 16.7 | 0/359 | 1.85 | 9.26 | 56.4 [54.9–60.9] | 44.9 |
| 1,536 | 独立凍結 3× | 16.7 / 16.8 | 0/359 | 2.21 | 9.26 | 93.1 [89.3–96.7] | 51.7 |
| 6,144 | Widget | 16.7 / 16.7 | 0/359 | 13.49 | 17.39 | 29.1 [29.1–31.4] | — |
| 6,144 | RepaintBoundary | 16.7 / 16.8 | 0/357 | 5.27 | 17.47 | 26.9 [25.5–30.5] | — |
| 6,144 | SnapshotWidget 1× | 16.7 / 16.8 | 0/358 | 2.10 | 17.43 | 30.7 [30.7–36.3] | — |
| 6,144 | SnapshotWidget 2× | 16.7 / 16.7 | 0/358 | 2.13 | 17.44 | 60.6 [60.6–62.1] | — |
| 6,144 | SnapshotWidget 3× | 16.7 / 16.8 | 0/358 | 2.02 | 17.44 | 97.3 [91.3–100.6] | — |
| 6,144 | toImage 1× | 16.7 / 16.8 | 0/359 | 1.93 | 9.27 | 36.7 [31.1–38.3] | 49.9 |
| 6,144 | toImage 2× | 16.7 / 16.8 | 0/359 | 2.02 | 9.28 | 61.1 [59.7–61.4] | 53.3 |
| 6,144 | toImage 3× | 16.7 / 16.7 | 0/358 | 2.03 | 9.28 | 97.5 [94.1–101.3] | 62.3 |
| 6,144 | 独立凍結 1× | 16.7 / 16.7 | 0/358 | 2.00 | 9.26 | 32.2 [30.8–32.3] | 66.0 |
| 6,144 | 独立凍結 2× | 16.7 / 16.7 | 0/358 | 2.14 | 9.26 | 55.1 [54.9–62.9] | 69.2 |
| 6,144 | 独立凍結 3× | 16.7 / 16.7 | 0/358 | 2.14 | 9.27 | 91.4 [91.3–98.5] | 77.4 |

全条件でフレーム間隔の p95 は 16.7〜16.8 ms。CanvasKit の Wasm 線形メモリ容量は全 132 試行で準備後・操作後ともに 32 MiB だった。

6,144 タイルでは `toImage` の画像生成が 49.9〜62.3 ms、独立凍結が 66.0〜77.4 ms だった。同じピクセル比で比べると、`toImage` は約 15〜16 ms 短かった。96〜1,536 タイルでは独立凍結の画像生成の方が短かった。6,144 タイルの切り替え後のメインスレッド処理と JS ヒープは両方式で近く、GPU プロセスの空ページとの差の中央値は同じピクセル比で `toImage` の方が 4.5〜6.1 MiB 大きかった。

## 記事の無限キャンバスの比較映像

記事冒頭の 192 枚版を、Apple M2 の MacBook Air（macOS 27.2.1）、ヘッドレス Chrome 159.0.8154.58、1,000 × 570、DPR 1 で収録した。Flutter 3.50.3 の JS / CanvasKit リリース版を使用した。ビルド指定は `--release --no-pub --no-web-resources-cdn --pwa-strategy=none --dart-define=CANVAS_RECORDING=true`。圧縮なしの HTTP で localhost から配信した。新規 Chrome プロファイルで起動し、同一ページで各方式をウォームアップしてから順に収録した。

Chrome DevTools Protocol の screencast を、Flutter の計測区間の開始時刻に合わせて切り出し、元の再生時間を保って左右に配置した。印は、同じカメラ区間で Flutter のフレームコールバック間隔が 33.5 ms と 16.7 ms だった箇所を指す。これは画面にピクセルが表示された時刻の測定ではなく、収録中の 1 回分の観測値。映像は 60 fps で、収録時刻に対応する画像を選んでいる。

### 無限キャンバスの工程別計測

同じカメラ経路を Flutter 3.50.3 の JS / CanvasKit プロファイル版で再生し、Chrome の Performance Observer で Flutter のタイムラインを収集した。ビルド指定は `--profile --no-pub --no-web-resources-cdn --pwa-strategy=none --dart-define=CANVAS_RECORDING=true`。MacBook Air（Apple M2、macOS 27.2.1）で、新規プロファイルのヘッドレス Chrome 159.0.8154.58、1,000 × 570、DPR 1 を使用し、localhost から HTTP で配信した。

各方式をウォームアップし、19〜70 地点目の 51 フレームを 5 試行ずつ集計した。`layout` の中で実行された `build` は重複計上を避けるため `layout` から除外した。下表は各方式 255 フレームの中央値（ms）。画像生成は再生前に行い、GPU の描画完了時間は測っていない。

| 方式 | build | layout | paint | Flutter のフレーム処理全体 |
| --- | ---: | ---: | ---: | ---: |
| すべて Widget | 9.4 | 0.2 | 7.4 | 17.7 |
| 一枚以外は画像 | 5.4 | 0.2 | 5.5 | 11.6 |

## Raster Cache と描画の再利用

Flutter 3.50.3 の JS / CanvasKit ビルド（エンジン `95122026668d749d712dbdb069255e7385e5029f`）で確認した。Flutter の Raster Cache はレイヤーや描画リストをラスタライズした結果を保持する仕組み。CanvasKit 版にあった `raster_cache.dart` は Web 描画フロントエンドの統合で削除されている。検証した版の Web エンジンでは、`LayerTree.preroll` が境界を処理し、`PaintVisitor.visitPicture` がピクチャーを描画する。この経路には Raster Cache の登録・検索・ヒット時の画像描画がない。 [Flutter 3.38 のリリースノート](https://docs.flutter.dev/release/release-notes/release-notes-3.38.0) · [Web の LayerTree](https://flutter.googlesource.com/mirrors/flutter/+/refs/heads/flutter-3.42-candidate.0/engine/src/flutter/lib/web_ui/lib/src/engine/layer/layer_tree.dart)

同じリリースビルドとパン・ズームで全 44 条件を各 1 回確認した。Chrome DevTools Protocol から CanvasKit の `Canvas` に観測用のラッパーを入れ、四角形の記録、同一 `SkPicture` の再描画、画像の描画とその寸法を数えた。フレーム時間と GPU メモリの比較には、観測用ラッパーを入れずに実行した上の 3 試行の結果を使った。

```sh
node benchmark.mjs "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" http://127.0.0.1:8000/ --trace-draws
```

全タイル数で、Widget は操作中もタイルの四角形を記録した。RepaintBoundary はタイルの記録を繰り返さず、同一の `SkPicture` を再描画した。SnapshotWidget、toImage、独立凍結では、生成した画像と一致する寸法のビットマップが描画された。各方式の 1×・2×・3× で、それぞれ 576 × 384、1,152 × 768、1,728 × 1,152 px を確認した。今回の全方式で Flutter の Raster Cache の比較対象となるヒットはなかった。

### 6,144 タイル、画像は 1×

操作の描画トレースはウォームアップも含む約 3 秒。下表のフレーム時間と GPU は前節と同じ値で、描画トレースとは別の試行。

| 方式 | 観測した操作中の描画 | フレーム間隔 p95 (ms) | メインスレッド (ms/フレーム) | GPU 空ページとの差 (MiB) |
| --- | --- | ---: | ---: | ---: |
| Widget | 四角形の記録 1,118,754 回 | 16.7 | 13.49 | 29.1 [29.1–31.4] |
| RepaintBoundary | 四角形 362 回、同一ピクチャーの再描画 182 回 | 16.8 | 5.27 | 26.9 [25.5–30.5] |
| SnapshotWidget | 576 × 384 px の画像を描画 181 回 | 16.8 | 2.10 | 30.7 [30.7–36.3] |
| toImage | 576 × 384 px の画像を描画 181 回 | 16.8 | 1.93 | 36.7 [31.1–38.3] |
| 独立凍結 | 576 × 384 px の画像を描画 181 回 | 16.7 | 2.00 | 32.2 [30.8–32.3] |

RepaintBoundary のメインスレッド処理時間は Widget より約 61% 小さく、GPU 増加量の観測範囲は重なった。画像を描く 3 方式では 3× の GPU 増加量の中央値が 91.4〜97.5 MiB だった。このビルドでは Flutter の Raster Cache のオン／オフ差を測ることはできない。上の値は各描画方式の実測値で、Skia 内部のリソースキャッシュや Chrome の合成も GPU プロセスの計測範囲に含まれる。
