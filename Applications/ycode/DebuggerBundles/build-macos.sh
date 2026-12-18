#!/bin/sh
# Build Foundation-only debugger bundles for Xcode.
set -eu
source_root=${SRCROOT:?}
set --
for architecture in ${ARCHS:-}; do
  set -- "$@" -arch "$architecture"
done
if [ -n "${SDKROOT:-}" ]; then
  set -- "$@" -isysroot "$SDKROOT"
fi
for name in GDB LLDB; do
  sources="$source_root/DebuggerBundles/$name"
  bundle_root=${TARGET_BUILD_DIR:?}/${UNLOCALIZED_RESOURCES_FOLDER_PATH:?}/Debuggers/$name.bundle
  mkdir -p "$bundle_root/Contents/MacOS" "$bundle_root/Contents/Resources"
  xcrun --sdk macosx clang -bundle -fno-objc-arc "$@" \
    -I"$source_root" -framework Foundation "$sources"/*.m \
    -o "$bundle_root/Contents/MacOS/$name"
  cp "$sources/Debugger.plist" "$bundle_root/Contents/Resources/"
  cp "$sources/Info.plist" "$bundle_root/Contents/Info.plist"
  if [ "${CODE_SIGNING_ALLOWED:-NO}" = YES ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
    codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" "$bundle_root"
  fi
done
