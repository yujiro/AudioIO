# AudioIO Camera • 0.7.3 preview

This branch adds an optional virtual camera for macOS 13+. Video delivery to meeting clients still needs hardware testing. The stable audio release remains separate.

1. Quit the older AudioIO. Keep it as a backup outside Applications. Install this signed app in Applications and open it.
2. Open **AudioIO Settings** for links to Login Items, Camera and Sound. Select **Enable virtual camera** in the AudioIO menu and approve the camera extension in System Settings. Restart the meeting client if needed.
3. Choose a camera, select **Start video** and grant camera access. In the meeting client, choose **AudioIO Camera**. Switch the source in AudioIO. Pinning prevents changes until unpinned.
4. **Stop video** after the call. Closing a meeting does not stop capture. Other apps with camera access may also use the virtual feed. AudioIO processes video locally without recording or networking. A disconnected camera requires a manual restart of video.
5. Stop video and choose **Remove virtual camera** before uninstalling.

For a signed build in a clean checkout set AUDIOIO_PROFILE to the host Developer ID provisioning profile path and AUDIOIO_SIGN_ID to the matching identity, then run ./build.command --no-open. The default ad hoc build is for compile tests only. Keep signing material outside Git.

## 日本語

macOS 13以降向けの試験版です。会議アプリへの映像出力は実機未確認です。

旧版を終了して別の場所に保管し、署名済みの試験版をアプリケーションに入れて起動します。「AudioIO の設定…」から機能拡張・カメラ・サウンドの各設定を開けます。メニューの「仮想カメラを有効にする」を選び、システム設定で承認します。「カメラの許可を申請…」でアクセスを許可し、2項目に「✓ 完了」が表示されたらカメラを選んで「映像を開始」を押します。会議アプリで一度「AudioIO Camera」を選び、以後はメニューバーで切り替えます。固定中は解除するまで変更できません。切断後は手動で映像を再開してください。

会議終了後も撮影が続き、カメラへのアクセスを許可した他のアプリも映像を利用できます。必ず「映像を停止」を選んでください。AudioIOは映像を端末内で処理し、保存や通信はしません。アンインストール前に映像を停止し「仮想カメラを削除」を選びます。

## Sound effects / サウンドエフェクト

In AudioIO Settings → Sound, enable **Play sound effects through the selected output** to match the current output immediately and follow changes while AudioIO runs. This is off by default. Turning it off leaves the current effects device in place. Devices that cannot play system sounds are skipped with a warning.

「AudioIO の設定…」→「サウンド」で「サウンドエフェクトの再生装置を出力装置と同じにする」をオンにすると、すぐに現在の出力装置に合わせ、AudioIO の起動中は出力変更に追従します。初期状態はオフです。オフに戻すと、その時点の効果音の再生装置を維持します。非対応の機器では警告を表示します。
