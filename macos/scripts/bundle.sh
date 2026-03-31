#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

swift build -c release

APP=".build/Memvo.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp .build/release/MacOS "$APP/Contents/MacOS/Memvo"
cp Sources/MacOS/Resources/Info.plist "$APP/Contents/Info.plist"

codesign --force --deep --sign - "$APP"

echo "Built: $APP"
