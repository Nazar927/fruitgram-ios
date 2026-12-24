#!/bin/bash
# Installs the Metal Toolchain (shader compiler) for the selected Xcode.
set -e
xcodebuild -version
if xcrun metal --version >/dev/null 2>&1; then xcrun metal --version; exit 0; fi
rm -rf /tmp/mt
xcodebuild -downloadComponent MetalToolchain -exportPath /tmp/mt
BUNDLE=$(ls -d /tmp/mt/*.exportedBundle | head -1)
XCODE_BUILD=$(xcodebuild -version | awk '/Build version/ {print $3}')
TOOL_BUILD=$(basename "$BUNDLE" .exportedBundle | sed 's/^MetalToolchain-//')
echo "xcode build $XCODE_BUILD, toolchain build $TOOL_BUILD"
xcodebuild -importComponent metalToolchain -importPath "$BUNDLE" || true
if ! xcrun metal --version >/dev/null 2>&1 && [ "$XCODE_BUILD" != "$TOOL_BUILD" ]; then
  # Known runner issue: the toolchain build differs from Xcode's.
  sed -i '' -e "s/$TOOL_BUILD/$XCODE_BUILD/g" "$BUNDLE/ExportMetadata.plist"
  xcodebuild -importComponent metalToolchain -importPath "$BUNDLE"
fi
xcrun metal --version
