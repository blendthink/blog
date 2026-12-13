# 無限キャンバス

タイルを選び、タイトルや色を変更する。**タイルを凍結**すると、そのタイルを画像に切り替えた状態でパン・ズームできる。**解凍して編集**を押すと、編集内容を保持したままタイトル欄にフォーカスが戻る。

ドラッグで移動し、ホイールまたはピンチで拡大縮小する。ズームボタンと原点に戻るボタンも使える。タイルはビューポートと交差する範囲から生成する。編集内容と凍結画像は座標ごとに保持するため、画面の外に出て戻ってきても状態が続く。ページを再読み込みするとセッションを初期化する。

## ローカルで実行

```sh
cd demos/infinite_canvas
mise exec -- flutter pub get
mise exec -- flutter run -d chrome
```

リリース版を配信する場合は以下を実行し、[ローカルプレビュー](http://127.0.0.1:8000/) を開く。

```sh
mise exec -- flutter build web --release --no-web-resources-cdn
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

タイルを画面の外でも画像化できるよう、共通 API の `captureOffscreen` を使う。パンとズームは画像生成より外側のビューポートで処理する。凍結時の画像は、その後のズームでも再利用する。 [共通 API の設計](../../docs/architecture.md#デモ共通の凍結解凍)
