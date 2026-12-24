#!/bin/bash
# Builds Control.app for the simulator into the current folder.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
rm -rf Control.app && mkdir Control.app
xcrun -sdk iphonesimulator clang -fobjc-arc -fmodules -Wall -target arm64-apple-ios15.0-simulator \
  -Wl,-headerpad,0x4000 -framework UIKit -framework Foundation "$HERE/../../patches/main.m" "$HERE/AppDelegate.m" -o Control.app/Control
cat > Control.app/Info.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.fruitgram.control</string>
<key>CFBundleExecutable</key><string>Control</string>
<key>CFBundleName</key><string>Control</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>MinimumOSVersion</key><string>15.0</string>
<key>CFBundleSupportedPlatforms</key><array><string>iPhoneSimulator</string></array>
<key>UIDeviceFamily</key><array><integer>1</integer></array>
<key>UILaunchScreen</key><dict/>
<key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/>
<key>UISceneConfigurations</key><dict><key>UIWindowSceneSessionRoleApplication</key><array><dict>
<key>UISceneConfigurationName</key><string>Default Configuration</string>
<key>UISceneDelegateClassName</key><string>SceneDelegate</string></dict></array></dict></dict>
</dict></plist>
PLIST
codesign -f -s - Control.app 2>/dev/null
echo "control app built"
