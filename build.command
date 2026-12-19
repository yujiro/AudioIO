#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
  echo 'このファイルはmacOSで実行してください。' >&2
  exit 1
fi
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find clang >/dev/null 2>&1; then
  echo 'AppleのCommand Line Toolsが必要です。ターミナルで xcode-select --install を実行し、インストール後にやり直してください。' >&2
  exit 1
fi
destination="$PWD/AudioIO.app"
if [[ -e "$destination" || -L "$destination" ]]; then
  echo '同じフォルダにAudioIO.appが既にあります。ビルドし直すときは先に別の場所へ移動してください。' >&2
  exit 1
fi
stage="$(mktemp -d "${TMPDIR:-/tmp}/audioio.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
bundle="$stage/AudioIO.app"
mkdir -p "$bundle/Contents/MacOS"
mkdir -p "$bundle/Contents/Resources"
cp Resources/AudioIO.icns LICENSE "$bundle/Contents/Resources/"
cp Info.plist "$bundle/Contents/Info.plist"
plutil -lint "$bundle/Contents/Info.plist"
xcrun --sdk macosx clang -arch arm64 -arch x86_64 -fobjc-arc -fblocks -O2 -mmacosx-version-min=11.0 \
  -framework AppKit -framework CoreAudio AudioIO.m -o "$bundle/Contents/MacOS/AudioIO"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
mv -n "$bundle" "$destination"
if [[ -d "$bundle" ]]; then
  echo '同じ名前のアプリが存在するため、上書きしませんでした。' >&2
  exit 1
fi
echo "作成しました: $destination"
if [[ "${1:-}" != "--no-open" ]]; then open "$destination"; fi
