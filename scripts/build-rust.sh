#!/bin/bash
# Called by the Aurora target, not from a standalone shell.
set -euo pipefail
case "${PLATFORM_NAME:?Xcode must supply PLATFORM_NAME}" in
  iphoneos|iphonesimulator) ;;
  *) echo "Unsupported Xcode platform: $PLATFORM_NAME" >&2; exit 1 ;;
esac
export PATH="${CARGO_HOME:-$HOME/.cargo}/bin:$PATH"
# Prefer the exact SDK selected by Xcode; resolve a path if called with an SDK name.
if [[ ! -d "${SDKROOT:-}" ]]; then
  SDKROOT="$(xcrun --sdk "$PLATFORM_NAME" --show-sdk-path)"
fi
export SDKROOT
export IPHONEOS_DEPLOYMENT_TARGET
export CARGO_TARGET_DIR="$SRCROOT/build/cargo"
manifest="$SRCROOT/core/Cargo.toml"
out="$DERIVED_FILE_DIR/aurora-rust"
mkdir -p "$out"
profile=debug
cargo_flags=()
if [[ "$CONFIGURATION" == Release ]]; then profile=release; cargo_flags+=(--release); fi
archives=()
for arch in ${ARCHS:?Xcode must supply ARCHS}; do
  case "$PLATFORM_NAME:$arch" in
    iphoneos:arm64) triple=aarch64-apple-ios ;;
    iphonesimulator:arm64) triple=aarch64-apple-ios-sim ;;
    iphonesimulator:x86_64) triple=x86_64-apple-ios ;;
    *) echo "Unsupported Rust build for $PLATFORM_NAME architecture $arch" >&2; exit 1 ;;
  esac
  rustup target add "$triple"
  # The + expansion handles an empty array on macOS Bash 3 with nounset.
  cargo build --lib --manifest-path "$manifest" --target "$triple" ${cargo_flags[@]+"${cargo_flags[@]}"}
  archives+=("$CARGO_TARGET_DIR/$triple/$profile/libaurora_core.a")
done
if [[ ${#archives[@]} == 1 ]]; then
  cp "${archives[0]}" "$out/libaurora_core.a"
else
  xcrun lipo -create "${archives[@]}" -output "$out/libaurora_core.a"
fi
