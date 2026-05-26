#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_DIR="$ROOT_DIR/Vendor/libtailscale"
BUILD_DIR="$ROOT_DIR/Vendor/CTailscaleBuild"
HEADERS_DIR="$BUILD_DIR/include"
XCFRAMEWORK="$ROOT_DIR/Vendor/CTailscale.xcframework"

mkdir -p "$ROOT_DIR/Vendor"

if [[ ! -d "$UPSTREAM_DIR/.git" ]]; then
  git clone --depth 1 https://github.com/tailscale/libtailscale "$UPSTREAM_DIR"
else
  git -C "$UPSTREAM_DIR" pull --ff-only
fi

make -C "$UPSTREAM_DIR" c-archive-ios-sim
make -C "$UPSTREAM_DIR" c-archive

rm -rf "$BUILD_DIR" "$XCFRAMEWORK"
mkdir -p "$BUILD_DIR/arm64-sim" "$BUILD_DIR/x86_64-sim" "$BUILD_DIR/macos" "$HEADERS_DIR"

cp "$UPSTREAM_DIR/tailscale.h" "$HEADERS_DIR/tailscale.h"
cat > "$HEADERS_DIR/module.modulemap" <<'MODULEMAP'
module CTailscale {
  header "tailscale.h"
  export *
}
MODULEMAP

build_sim_slice() {
  local arch="$1"
  local target="$2"
  local out_dir="$BUILD_DIR/$arch-sim"

  lipo "$UPSTREAM_DIR/libtailscale_ios_sim.a" -thin "$arch" -output "$out_dir/libtailscale.a"
  xcrun clang \
    -target "$target" \
    -isysroot "$(xcrun --sdk iphonesimulator --show-sdk-path)" \
    -mios-simulator-version-min=15.0 \
    -I "$UPSTREAM_DIR" \
    -c "$UPSTREAM_DIR/tailscale.c" \
    -o "$out_dir/tailscale.o"
  xcrun libtool -static -o "$out_dir/libCTailscale.a" "$out_dir/libtailscale.a" "$out_dir/tailscale.o"
}

build_sim_slice arm64 arm64-apple-ios15.0-simulator
build_sim_slice x86_64 x86_64-apple-ios15.0-simulator

xcrun clang \
  -target arm64-apple-macos15.0 \
  -isysroot "$(xcrun --sdk macosx --show-sdk-path)" \
  -mmacosx-version-min=15.0 \
  -I "$UPSTREAM_DIR" \
  -c "$UPSTREAM_DIR/tailscale.c" \
  -o "$BUILD_DIR/macos/tailscale.o"
xcrun libtool -static \
  -o "$BUILD_DIR/macos/libCTailscale.a" \
  "$UPSTREAM_DIR/libtailscale.a" \
  "$BUILD_DIR/macos/tailscale.o"

lipo -create \
  -output "$BUILD_DIR/libCTailscale_ios_sim.a" \
  "$BUILD_DIR/arm64-sim/libCTailscale.a" \
  "$BUILD_DIR/x86_64-sim/libCTailscale.a"

xcodebuild -create-xcframework \
  -library "$BUILD_DIR/libCTailscale_ios_sim.a" \
  -headers "$HEADERS_DIR" \
  -library "$BUILD_DIR/macos/libCTailscale.a" \
  -headers "$HEADERS_DIR" \
  -output "$XCFRAMEWORK"

echo "Built $XCFRAMEWORK"
