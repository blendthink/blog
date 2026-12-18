# アーキテクチャ候補

## 本文とデモの配信

ブログトップ、種類別一覧、投稿ページは Jaspr でビルド時に静的 HTML へ生成する。記事・つぶやき・日記の本文は pub workspace 内の `blog_markdown` で変換し、公開日と概要は Markdown のメタデータから取得する。トップでは種類を横断して公開日の新しい順に並べる。種類別一覧の URL は `/articles/`、`/notes/`、`/diary/` とし、各投稿と固有の画像やスクリプトは `/posts/<id>/` に配信する。投稿 ID とディレクトリ名には UUID v7 をパディングなしの Base64url で表した22文字を使う。D2 の図はビルド時に SVG へ変換する。

| 候補 | 構成 | 検証すること |
| --- | --- | --- |
| Flutter で本文とデモを表示 | 記事 URL から Flutter を起動し、本文を描画する。デモの Widget はボタン操作で表示する。 | 本文を読めるまでの時間、見出しへのリンク、記事メタデータ、エンジン初期化に失敗したときの本文表示。 |
| 静的 HTML と遅延 `iframe` | 本文は記事 URL ごとの HTML で配信し、読者が起動したときに同一オリジンの Flutter を `iframe` に読み込む。 | 操作前の通信量、デモの起動時間、キーボードフォーカス、デモが 4 つある場合のエンジン数とメモリ。 |
| 静的 HTML と Flutter の埋め込みビュー | HTML 内の要素に Flutter を遅延起動し、必要に応じて同じエンジンに複数ビューを追加する。 | `iframe` との起動時間の差、4 つのビューの状態と破棄、入力・フォーカス・スクロールの統合。 |

最初の比較は Flutter 単独と静的 HTML ＋ `iframe` で行う。Flutter 公式の埋め込み API で複数ビューが 1 つのエンジンを共有できるため、複数デモの運用コストを測る段階で埋め込みビューを試す。初回は両候補で同じ JS ビルドとデモを使い、Wasm や配信方式の比較は測定条件を分ける。 [Flutter Web の埋め込み](https://docs.flutter.dev/platform-integration/web/embedding-flutter-web) · [Flutter Web の初期化](https://docs.flutter.dev/platform-integration/web/initialization)

最初の記事の旧 URL は `site/_redirects` から新しい投稿 URL に転送する。デモは同一オリジンの `iframe` を起動操作で 1 個ずつマウントする。切り替え時に前のフレームを削除する。デモ共通の `/frame-ready.js` が `flutter-first-frame` を受けて親に通知し、記事は通知元のオリジンとフレームを照合して起動状態を更新する。Flutter の描画までの目安として `demo-first-frame`、本文の描画機会の目安として `article-visible` を記録する。 [Web の初回フレーム通知](https://chromium.googlesource.com/external/github.com/flutter/flutter/+/0748e48b3a113497b83f428047d21d29ad4ed994/engine/src/flutter/lib/web_ui/lib/src/engine/platform_dispatcher.dart)

## 描画方式

無限キャンバスの同じ場面で、Widget を表示し続ける場合、`RepaintBoundary` を使う場合、`SnapshotWidget` を使う場合、独立した描画パイプラインで生成した画像へ切り替える場合を比較する。`RepaintBoundary.toImage` は描画済みの境界から画像を取得する方式として別途試す。Raster Cache はエンジンの最適化として観察し、アプリが保持するスナップショット画像とは計測項目を分ける。 [RepaintBoundary](https://api.flutter.dev/flutter/widgets/RepaintBoundary-class.html) · [toImage](https://api.flutter.dev/flutter/rendering/RenderRepaintBoundary/toImage.html) · [SnapshotWidget](https://api.flutter.dev/flutter/widgets/SnapshotWidget-class.html)

### デモ共通の凍結・解凍

`packages/freeze_frame/` の `FreezeController` を、独立して更新する描画領域ごとに持つ。`FreezeView` を同じ論理サイズの枠内に置くと、凍結完了時にライブの子ツリーが画像に切り替わる。パン・ズーム・スクロールなど、凍結した画像にも適用する操作はその外側に置く。編集データ・選択・必要な `FocusNode` は子ツリーより上に保持し、入力を再開するときに解凍する。

画像の生成方法は `freeze(capture)` の呼び出し側で選ぶ。画面内ですでに描画した領域には `capturePaintedBoundary`、表示サイズと描画用の Widget を指定できる領域には `captureOffscreen` を使える。比較では 6,144 タイルで描画済みの境界から生成する時間が短く、96〜1,536 タイルでは独立したツリーから生成する時間が短かった。切り替え後の負荷は近かったため、各デモが表示状態と生成タイミングに合わせて方式を選択する。 [比較結果](../experiments/offscreen_canvas/README.md#パン・ズームの比較)

```dart
final ratio = MediaQuery.devicePixelRatioOf(context);
await controller.freeze(() async {
  await WidgetsBinding.instance.endOfFrame;
  return capturePaintedBoundary(boundaryKey, pixelRatio: ratio);
});
```

`boundaryKey` は `FreezeView` のライブの子に置いた `RepaintBoundary` を指す。独立描画では `captureOffscreen(visual, size: logicalSize, pixelRatio: ratio)` を渡し、`visual` に描画に必要な `Directionality` やテキストスタイルを与える。`capturePaintedBoundary` はペイント済みの領域に使う。

コントローラーは生成中の同時要求をまとめ、成功した画像を所有する。内容・論理サイズ・ピクセル比を変える前に `thaw()` を呼ぶと、既存の画像を破棄し、進行中の生成結果が古い表示に戻すのを防げる。中断した `freeze` は `false` を返し、生成が失敗した場合はライブ表示のままエラーを返す。領域を削除するときはコントローラーを破棄する。

| デモ | 凍結の単位 | 解凍するタイミング |
| --- | --- | --- |
| 無限キャンバス | 固定の論理サイズを持つ付箋ごとの 1× 画像 | 選択中の付箋は Widget として表示する。編集した付箋は、選択が外れた時点で画像を作り直す |
| カードゲーム | 待機中のカード | ドラッグやカードの内容・状態の更新を始めるとき |
| ドキュメントエディター | 編集していないページ | 編集対象を切り替えるとき。ライブのページが描画された後にフォーカスを戻す |
| インタラクティブな地図 | 背景とマーカーを別レイヤーとして保持 | 選択したマーカーを解凍する。倍率が 100% 以上なら全マーカーをライブ表示する |

## ディレクトリ構成

| パス | 用途 |
| --- | --- |
| `docs/` | 要件と設計の判断、計測結果 |
| `experiments/initial_load/` | 本文の表示とデモ起動を比較する試作 |
| `experiments/offscreen_canvas/` | 独立した描画パイプラインと画像切り替えの試作 |
| `experiments/` | 描画方式など、採用前の技術検証 |
| `articles/` | 記事本文、メタデータ、図版、デモの起動処理 |
| `notes/` | つぶやきの本文とメタデータ |
| `diary/` | 日記の本文とメタデータ |
| `site/` | サイト共通の CSS、JavaScript、画像 |
| `demos/infinite_canvas/` | タイルの編集と凍結を試せる無限キャンバス |
| `demos/card_table/` | 待機札の凍結と、解凍した札のドラッグを試せるカードテーブル |
| `demos/document_editor/` | ページの凍結と、カーソル位置を保った編集再開を試せるエディター |
| `demos/interactive_map/` | 凍結した地図のパン・ズームとマーカーの解凍を試せる案内図 |
| `packages/freeze_frame/` | デモ領域を画像に切り替える共通 API |

公開候補はビルド成果物を Cloudflare Workers Static Assets に渡す構成。GitHub Actions ではローカルと同じビルドを実行し、成果物だけを公開対象とする。採用前に記事 URL の直接アクセス、再読み込み、未知のパスの 404、Wasm の MIME タイプ、圧縮・キャッシュ、デモの起動を確認する。 [Cloudflare CLI のビルドとデプロイ](https://developers.cloudflare.com/cf/projects/) · [Workers Static Assets](https://developers.cloudflare.com/workers/static-assets/)
