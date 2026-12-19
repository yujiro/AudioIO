# AudioIO

macOSのメニューバーから、既定の出力先とマイクを切り替える小さなアプリです。AppKitとCore Audioを使用します。

**🔊 ヘッドホン　🎤 内蔵マイク**

## Macにインストール

**[AudioIO.dmg をダウンロード](https://raw.githubusercontent.com/yujiro/AudioIO/main/dist/AudioIO.dmg)**

macOS 11以降のAppleシリコン搭載MacとIntel Macに対応。インストールに開発ツールは不要です。

1. ダウンロードした **AudioIO.dmg** を開きます。
2. **AudioIO.app** を隣の **Applications** フォルダにドラッグします。
3. 「アプリケーション」から **AudioIO** を開きます。画面上部の 🔊 と 🎤 が目印です。

旧版を使っている場合は先にメニューの「終了」を選んでください。配布版は ANYTOOLS, K.K. のDeveloper IDで署名し、Appleの公証を受けています。

## ソースからビルドする場合

macOS 11以降と、最新のXcodeまたはCommand Line Toolsが必要です。

```sh
git clone https://github.com/yujiro/AudioIO.git
cd AudioIO
./build.command
```

同じフォルダに AudioIO.app を作成して起動します。既存のアプリは上書きしません。次回からはFinderでアプリを開いてください。Dockには表示されません。

## 使い方

- メニューバーの機器名をクリックし、出力または入力を選びます。✓ は現在の機器です。
- 「現在の出力を固定」「現在のマイクを固定」で個別に固定できます。🔒 が付いた機器を変更するときは先に固定を解除します。
- 起動中に既定の機器が変わると、固定先への復帰を試みます。固定先が外れている間は別の機器から音が出ることがあります。⚠️ の詳細はメニューで確認できます。
- 固定設定は次回起動時にも引き継ぎます。アプリ独自の音声設定は対象外です。

録音、通信、自動起動、音量変更は行いません。

## ライセンス

[MIT License](LICENSE) © 2026 ANYTOOLS, K.K.

商用利用、改変、再配布が可能です。ソフトウェアのコピーまたは重要な部分を配布する際は、著作権表示と許諾文を含む [LICENSE](LICENSE) を同梱してください。
