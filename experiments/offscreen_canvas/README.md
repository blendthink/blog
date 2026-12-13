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

リリース版の 576 × 384 px の画像生成は 5 回の中央値が 5.7 ms（4.3–12.6 ms）。画像生成の間隔はブラウザーの `performance.mark` で計測した。対象数やピクセル比を変えたときの性能、表示し続けた場合と比較したフレーム時間・メモリは未計測。
