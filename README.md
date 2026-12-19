# AudioIO for Mac

[English](README.en.md) · 日本語　｜　[最新版のDMGをダウンロード](https://github.com/yujiro/AudioIO/releases/latest/download/AudioIO.dmg)　[15秒で見る](https://github.com/yujiro/AudioIO/raw/main/docs/assets/demo-ja.mp4)

![AirPodsで聞きながらMacの内蔵マイクを固定するAudioIOのメニュー](docs/assets/og-ja.png)

**今、どのマイク？**　画面上部を見るだけで、Macの既定の出力先と入力元が分かります。クリックで切り替え、片方だけでも両方でも固定できます。画像と無音デモは、模擬機器を使ったアプリの表示例です。

無料・MIT ｜ 日本語・English ｜ macOS 11以降が対象 ｜ Appleシリコン・Intel用Universal ｜ [検証範囲](TESTING.md)

## インストール

1. **[AudioIO.dmg](https://github.com/yujiro/AudioIO/releases/latest/download/AudioIO.dmg)** を開きます。開発ツールや登録は不要です。
2. AudioIO.appを隣のApplicationsフォルダにドラッグします。
3. 「アプリケーション」からAudioIOを開き、画面上部の 🔊 と 🎤 をクリックします。Dockには表示されません。

公開先はyujiro/AudioIO、配布版の署名者はANYTOOLS, K.K.です。Apple公証済みです。[配布ファイルとSHA-256](https://github.com/yujiro/AudioIO/releases/latest) · [Homebrewでの導入](https://github.com/yujiro/homebrew-audioio)

## AirPodsで聞き、Macのマイクで話す

| 1. マイクを選ぶ | 2. 入力を固定する | 3. 出力だけ変える |
|---|---|---|
| ![入力のチェックはMacBook Proのマイク](docs/assets/ja-1.png) | ![入力側の固定マーク](docs/assets/ja-2.png) | ![スピーカーに変更後もマイクは固定](docs/assets/ja-3.png) |
|「入力」でMacのマイクを選びます。✓ が現在の機器です。|「現在のマイクを固定」をクリック。🔒 が目印です。|「出力」で切り替えます。出力だけの固定もできます。|

固定は、起動中にmacOSの既定の機器が変わったときに、指定の機器へ戻す機能です。**⚠️ は固定先と実際の機器が違う状態です。切断中や復帰までの間に別の機器から音が出ることがあります。** メニューで状態を確認し、競合が続く場合は固定を解除してください。

## よくある質問

**会議アプリのマイクが変わりません。** アプリ内で個別に指定している機器は対象外です。システムの既定に従う設定があれば選んでください。

**表示が長い、または見当たりません。** メニューの「アイコンのみ表示」で短くできます。アイコンにポインタを重ねると機器名が分かります。Finderからもう一度開くと使い方を確認できます。

**マイクの音声を扱いますか？** 録音・通信・利用追跡は行いません。固定先の名前・識別子と表示設定はMacに保存します。音量調整や自動起動は行いません。

**元に戻すには？** 「固定を解除」してから元の機器を選びます。終了するだけでは元の機器に戻りません。固定設定は再起動後も残ります。新しいMacでは改めて選択してください。

**更新と削除は？** メニューから終了し、新しいDMGからアプリを入れ替えます。削除時は終了後にアプリをゴミ箱へ。設定は残ります。Homebrew経由の場合は[こちらの手順](https://github.com/yujiro/homebrew-audioio)をご覧ください。

## 開発・サポート

macOSと新しいXcodeまたはCommand Line Toolsでビルドできます。既存のアプリは上書きしません。

```sh
git clone https://github.com/yujiro/AudioIO.git
cd AudioIO
./build.command
```

[不具合・要望](https://github.com/yujiro/AudioIO/issues/new/choose) · [開発への参加](CONTRIBUTING.md) · [変更履歴](CHANGELOG.md) · [脆弱性の連絡](SECURITY.md) · [紹介用素材](docs/assets)

[MIT License](LICENSE) © 2026 ANYTOOLS, K.K.　商用利用・改変・再配布が可能です。コピーや重要な部分の配布時は著作権表示と許諾文を含めてください。
