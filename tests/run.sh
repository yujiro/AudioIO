#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
dir="$(mktemp -d)"
clang -fobjc-arc -fblocks -framework AppKit -framework CoreAudio -framework CoreMediaIO -framework AVFoundation -framework CoreMedia -framework CoreVideo -framework CoreImage -framework SystemExtensions -framework CoreGraphics tests/RouteTests.m -o "$dir/AudioIOTests-$$"
"$dir/AudioIOTests-$$" -AppleLanguages '(en)'
"$dir/AudioIOTests-$$" -AppleLanguages '(ja)'
clang -fobjc-arc -framework Foundation tests/CameraTests.m -o "$dir/CameraTests-$$"
"$dir/CameraTests-$$"
