# 星図カード

手札で待っているカードを画像に切り替えるデモ。カードをクリックまたはタップすると、そのカードが解凍される。選んだカードをプレイエリアへドラッグしてドロップする。**場に出す**でも同じ操作ができる。

- 別の手札を選ぶと、前に選んでいたカードは再凍結される。
- プレイエリアに入らなかったカードは手札に残り、もう一度ドラッグできる。
- **手札に戻す**で場のカードを戻せる。**待機札を凍結**を切り替えると、手札のライブ表示も試せる。

## ローカルで実行

```sh
cd demos/card_table
mise exec -- flutter pub get
mise exec -- flutter run -d chrome
```

リリース版を配信する場合は次のコマンドを実行し、[ローカルプレビュー](http://127.0.0.1:8000/) を開く。

```sh
mise exec -- flutter build web --release --no-web-resources-cdn
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

手札ではカードごとに `FreezeController` を使い、同じ星図を `captureOffscreen` で順に画像化する。選択時に `thaw()` を呼び、そのカードにドラッグ操作を付ける。カードの位置と選択は共通 API の外で管理する。フォントが追加されたときや画面の DPR が変わったときは、待機札の画像を作り直す。 [共通 API の設計](../../docs/architecture.md#デモ共通の凍結解凍)
