#!/bin/bash
# Rebuilds the app's shaders for the simulator: libraries made for a phone do
# not load there. Usage: sim_shaders.sh Some.app
set -e
APP=$(cd "$1" && pwd)
REF="${TELEGRAM_REF:-14a2ebfc4632055855d49926e31f2b0c6d6e8edc}"
SRC=/tmp/tg-shaders
if [ ! -d "$SRC/submodules" ]; then
  git init -q "$SRC"
  git -C "$SRC" remote add origin https://github.com/TelegramMessenger/Telegram-iOS.git
  git -C "$SRC" config core.sparseCheckout true
  printf '%s\n' '*.metal' '/submodules/**/MetalResources/*.h' > "$SRC/.git/info/sparse-checkout"
  git -C "$SRC" fetch -q --depth 1 --filter=blob:none origin "$REF"
  git -C "$SRC" checkout -q FETCH_HEAD
fi
UI=submodules/TelegramUI/Components
while read -r BUNDLE DIR; do
  TARGET=$(find "$APP" -type d -name "$BUNDLE.bundle" | head -1)
  [ -n "$TARGET" ] || { echo "no $BUNDLE in the app"; continue; }
  WORK=$(mktemp -d)
  for f in "$SRC/$DIR"/*.metal; do
    xcrun -sdk iphonesimulator metal -target air64-apple-ios15.0-simulator -w -I "$SRC/$DIR" \
      -c "$f" -o "$WORK/$(basename "$f").air"
  done
  xcrun -sdk iphonesimulator metallib "$WORK"/*.air -o "$TARGET/default.metallib"
  echo "$BUNDLE: $(ls "$SRC/$DIR"/*.metal | wc -l | tr -d ' ') file(s)"
done <<LIST
AnimationCompressionBundle submodules/AnimationCompression/Resources
CallScreenMetalSourcesBundle $UI/Calls/CallScreen/Metal
CameraBundle submodules/Camera/MetalResources
CameraNeoBundle submodules/Camera/CameraNeo/MetalResources
CameraScreenBundle $UI/CameraScreen/MetalResources
DrawingUIBundle submodules/DrawingUI/MetalResources
DustEffectMetalSourcesBundle $UI/DustEffect/Metal
LiquidGlassShapesMetalSourcesBundle $UI/LiquidGlassShapes/Metal
MediaEditorBundle $UI/MediaEditor/MetalResources
MetalEngineMetalSourcesBundle submodules/MetalEngine/Sources
PremiumDiamondComponentBundle $UI/Premium/PremiumDiamondComponent/MetalResources
PremiumUIBundle submodules/PremiumUI/MetalResources
StoryPeerListBundle $UI/Stories/StoryPeerListComponent/MetalResources
TelegramCallsUIBundle submodules/TelegramCallsUI/Resources
WalletCardComponentMetalSourcesBundle $UI/Wallet/WalletCardComponent/Resources
WalletSendAmountMetalSourcesBundle $UI/Wallet/WalletSendScreen/Resources
WallpaperBackgroundNodeBundle submodules/WallpaperBackgroundNode/Resources
LIST
