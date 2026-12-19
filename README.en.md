# AudioIO for Mac

English · [日本語](README.md)　|　[Download AudioIO.dmg](https://github.com/yujiro/AudioIO/releases/latest/download/AudioIO.dmg) · [Watch the 15-second demo](https://github.com/yujiro/AudioIO/raw/main/docs/assets/demo-en.mp4)

![AudioIO menu with AirPods for output and the Mac mic pinned](docs/assets/og-en.png)

**Which mic is on?** Check your Mac’s default input and output in the menu bar. Click to switch either device, or pin one or both. The images and silent demo show the app with simulated devices.

Free · MIT · English and Japanese · Targets macOS 11+ · Universal for Apple silicon and Intel · [Test coverage](TESTING.md)

## Install

1. Open [AudioIO.dmg](https://github.com/yujiro/AudioIO/releases/latest/download/AudioIO.dmg). No developer tools or account required.
2. Drag AudioIO to the Applications folder next to it.
3. Open AudioIO from Applications. Look for 🔊 and 🎤 in the menu bar. There is no Dock icon.

The builds published by yujiro/AudioIO are signed by ANYTOOLS, K.K. and notarized by Apple. [Releases and SHA-256](https://github.com/yujiro/AudioIO/releases/latest) · [Homebrew tap](https://github.com/yujiro/homebrew-audioio)

## Keep the Mac microphone while listening on AirPods

| Pick your mic | Pin the input | Switch the output |
|---|---|---|
| ![Mac microphone selected](docs/assets/en-1.png) | ![Microphone pinned](docs/assets/en-2.png) | ![Output changed to speakers](docs/assets/en-3.png) |
| Under Input, select your built-in microphone. ✓ shows the current device. | Click Pin current microphone. Look for 🔒. | Pick any output. You can also pin just the output. |

While running, AudioIO tries to restore pinned macOS defaults when they change. **⚠️ means the active device differs from the pin. Sound may play elsewhere while disconnected or during recovery.** Check the menu for details. Unpin if another app keeps changing the device.

## FAQ

**Why is my call using another mic?** Apps can override the system default. Select the system default in your meeting app if available.

**Short on space?** Choose Show icons only and hover for device names. Open AudioIO again from Finder to see the guide.

**What stays on my Mac?** AudioIO saves pinned device names and identifiers and your display preferences locally. No recording, networking, tracking, volume changes or automatic launch at login.

**How do I undo a change?** Unpin and choose the previous device. Quitting stops enforcement but does not revert the selected devices. Pins persist across launches. Choose devices again on a new Mac.

**Update or remove?** Quit from the menu. Replace the app from the new DMG or move it to Trash. Preferences remain. For a Homebrew installation, follow the [tap instructions](https://github.com/yujiro/homebrew-audioio).

## Development

With recent Apple Command Line Tools or Xcode, clone the repository and run `./build.command`. Existing apps are never overwritten.

[Feedback](https://github.com/yujiro/AudioIO/issues/new/choose) · [Contributing](CONTRIBUTING.md) · [Changes](CHANGELOG.md) · [Security](SECURITY.md) · [Media](docs/assets)

[MIT License](LICENSE) © 2026 ANYTOOLS, K.K.
