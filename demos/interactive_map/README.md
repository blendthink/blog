# 水辺の案内図

架空の水辺を舞台に、地図の背景と待機中のマーカーを画像に切り替えるデモ。

- 地図をドラッグして移動し、ホイールやピンチで拡大・縮小する。画面左下のボタンでズームと全体表示も操作できる。
- マーカーをクリックまたはタップするか、地点一覧から選ぶ。そのマーカーが解凍され、詳細が開く。地図の位置と倍率は選択前のまま保たれる。
- 別の地点を選ぶ、または選択を解除すると、前のマーカーは再凍結される。**地図を凍結**を切ると、すべてのレイヤーをライブ表示で試せる。

## ローカルで実行

```sh
cd demos/interactive_map
mise exec -- flutter pub get
mise exec -- flutter run -d chrome
```

リリース版を配信する場合は次のコマンドを実行し、[ローカルプレビュー](http://127.0.0.1:8000/) を開く。

```sh
mise exec -- flutter build web --release --no-web-resources-cdn
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/web
```

背景と各マーカーを個別の `FreezeController` で管理する。パン・ズームとタップ判定は各 `FreezeView` の外に置く。選択中の位置や表示内容を管理するのは地図側で、待機画像はフォントや画面のピクセル比が変わったときに作り直す。 [共通 API の設計](../../docs/architecture.md#デモ共通の凍結解凍)
