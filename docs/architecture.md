# アーキテクチャ候補

## 本文とデモの配信

| 候補 | 構成 | 検証すること |
| --- | --- | --- |
| Flutter で本文とデモを表示 | 記事 URL から Flutter を起動し、本文を描画する。デモの Widget はボタン操作で表示する。 | 本文を読めるまでの時間、見出しへのリンク、記事メタデータ、エンジン初期化に失敗したときの本文表示。 |
| 静的 HTML と遅延 `iframe` | 本文は記事 URL ごとの HTML で配信し、読者が起動したときに同一オリジンの Flutter を `iframe` に読み込む。 | 操作前の通信量、デモの起動時間、キーボードフォーカス、デモが 4 つある場合のエンジン数とメモリ。 |
| 静的 HTML と Flutter の埋め込みビュー | HTML 内の要素に Flutter を遅延起動し、必要に応じて同じエンジンに複数ビューを追加する。 | `iframe` との起動時間の差、4 つのビューの状態と破棄、入力・フォーカス・スクロールの統合。 |

最初の比較は Flutter 単独と静的 HTML ＋ `iframe` で行う。Flutter 公式の埋め込み API で複数ビューが 1 つのエンジンを共有できるため、複数デモの運用コストを測る段階で埋め込みビューを試す。初回は両候補で同じ JS ビルドとデモを使い、Wasm や配信方式の比較は測定条件を分ける。 [Flutter Web の埋め込み](https://docs.flutter.dev/platform-integration/web/embedding-flutter-web) · [Flutter Web の初期化](https://docs.flutter.dev/platform-integration/web/initialization)

## 描画方式

無限キャンバスの同じ場面で、Widget を表示し続ける場合、`RepaintBoundary` を使う場合、`SnapshotWidget` を使う場合、独立した描画パイプラインで生成した画像へ切り替える場合を比較する。`RepaintBoundary.toImage` は描画済みの境界から画像を取得する方式として別途試す。Raster Cache はエンジンの最適化として観察し、アプリが保持するスナップショット画像とは計測項目を分ける。 [RepaintBoundary](https://api.flutter.dev/flutter/widgets/RepaintBoundary-class.html) · [toImage](https://api.flutter.dev/flutter/rendering/RenderRepaintBoundary/toImage.html) · [SnapshotWidget](https://api.flutter.dev/flutter/widgets/SnapshotWidget-class.html)

デモの編集内容や選択は表示方式から独立させる。画像には生成時の内容・サイズ・ピクセル比を対応づけ、変更時の再生成、不要になった画像の破棄、解凍時の入力とフォーカスの復元を試作で確かめる。独立パイプラインが対象ブラウザーで動くことを確認してから、共通の API を設計する。

## ディレクトリ構成

| パス | 用途 |
| --- | --- |
| `docs/` | 要件と設計の判断、計測結果 |
| `experiments/initial_load/` | 本文の表示とデモ起動を比較する試作 |
| `experiments/offscreen_canvas/` | 独立した描画パイプラインと画像切り替えの試作 |
| `experiments/` | 描画方式など、採用前の技術検証 |
| `articles/`（候補） | 記事本文、メタデータ、図版 |
| `demos/`（候補） | 記事内の Flutter デモ |
| `packages/`（候補） | 複数デモで共有できると確認した描画コード |

公開候補はビルド成果物を Cloudflare Workers Static Assets に渡す構成。GitHub Actions ではローカルと同じビルドを実行し、成果物だけを公開対象とする。採用前に記事 URL の直接アクセス、再読み込み、未知のパスの 404、Wasm の MIME タイプ、圧縮・キャッシュ、デモの起動を確認する。 [Cloudflare CLI のビルドとデプロイ](https://developers.cloudflare.com/cf/projects/) · [Workers Static Assets](https://developers.cloudflare.com/workers/static-assets/)
