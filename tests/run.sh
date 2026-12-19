#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
dir="$(mktemp -d)"
clang -fobjc-arc -fblocks -framework AppKit -framework CoreAudio tests/RouteTests.m -o "$dir/AudioIOTests-$$"
"$dir/AudioIOTests-$$" -AppleLanguages '(en)'
"$dir/AudioIOTests-$$" -AppleLanguages '(ja)'
