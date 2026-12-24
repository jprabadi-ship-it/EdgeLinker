# EdgeLinker

ディスプレイの配置では隣り合っていない辺どうしを結び、ポインタを行き来させる macOS のメニューバーアプリ。
辺までポインタを動かし、そのまま外へ押すと、結んだ先の辺の対応する位置へ移る。

- 図の辺を2つクリック（またはドラッグ）して結ぶ。行き来・片道・位置の逆さを選べる
- 辺の一部だけ隣の画面に接しているときは、空いている部分だけが働く
- 全体が接している辺は、行き先にだけ使える
- 「配置」では画面をドラッグして並べ替え、「適用」で macOS のディスプレイ配置に反映する。主ディスプレイも選べる。直前の配置に戻せる
- マウスの動きは見るだけで、止めたり書き換えたりしない
- 画面は UUID で覚え、変わったときは同じ名前の画面を探す

製品ページ: https://edgelinker.gigowat.com/ ・ ダウンロード: [Releases](https://github.com/jprabadi-ship-it/EdgeLinker/releases/latest)

macOS 14 以降。許可（アクセシビリティなど）は要りません。通信は、起動時の新しい版の確認だけです（メニューでオフにできます）。

## 作り方

    ./build.sh          テストして /tmp/edgelinker-stage に作る
    ./build.sh install  /Applications に入れて起動する

`Tests/main.swift` は計算の試験、`Tests/ui/main.swift` は設定画面と実際のポインタ移動の試験（使い方はファイルの先頭）。
移動の記録: `/usr/bin/log show --last 10m --predicate 'subsystem == "com.gigowat.edgelinker"'`

## ライセンス

MIT
