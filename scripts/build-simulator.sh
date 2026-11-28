#!/bin/bash
# Run on a Mac with full Xcode, XcodeGen and rustup's stable toolchain.
set -euo pipefail
cd "$(dirname "$0")/.."
arch="$(uname -m)"
case "$arch" in arm64|x86_64) ;; *) echo "Unsupported Mac architecture: $arch" >&2; exit 1 ;; esac
xcodegen generate --spec project.yml
xcodebuild -project Aurora.xcodeproj -scheme Aurora -configuration Release \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$PWD/build/DerivedData" ARCHS="$arch" ONLY_ACTIVE_ARCH=NO build
app="$PWD/build/DerivedData/Build/Products/Release-iphonesimulator/Aurora.app"
test -x "$app/Aurora"
xcrun lipo "$app/Aurora" -verify_arch "$arch"
/usr/bin/ditto -c -k --keepParent "$app" "$PWD/build/Aurora-simulator.zip"
printf 'Simulator bundle: %s\nArchive: %s\n' "$app" "$PWD/build/Aurora-simulator.zip"
