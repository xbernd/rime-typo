#!/bin/bash
# 编译并打包配置 App（通用二进制，Intel + Apple Silicon 都能跑）
# 用法：./build.sh
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Rime 配置面板"
OUT="dist/$APP_NAME.app"
SRCS=(main.swift TryCatch.m RimeColor.swift RimeConfig.swift \
      CandidatePreviewView.swift NumberStepper.swift UpdateChecker.swift UpdateInstaller.swift \
      ConfigWindowController.swift)

echo "→ 编译 arm64…"
swiftc -O -target arm64-apple-macos13.0 -import-objc-header Bridging-Header.h \
  "${SRCS[@]}" -o RimePanelBar-arm64

echo "→ 编译 x86_64…"
if swiftc -O -target x86_64-apple-macos13.0 -import-objc-header Bridging-Header.h \
     "${SRCS[@]}" -o RimePanelBar-x86_64 2>/dev/null; then
    echo "→ 合成通用二进制…"
    lipo -create RimePanelBar-arm64 RimePanelBar-x86_64 -output RimePanelBar
    rm -f RimePanelBar-arm64 RimePanelBar-x86_64
else
    echo "  ! x86_64 编译失败（可能缺交叉编译支持），退化为 arm64 单架构"
    mv RimePanelBar-arm64 RimePanelBar
fi

echo "→ 打包…"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp RimePanelBar "$OUT/Contents/MacOS/"
[ -f Resources/RimePanel.icns ] && cp Resources/RimePanel.icns "$OUT/Contents/Resources/"

cat > "$OUT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>RimePanelBar</string>
  <key>CFBundleIdentifier</key><string>local.rime.panelbar</string>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIconFile</key><string>RimePanel</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

echo "→ 签名…"
codesign --force --deep --sign - "$OUT" 2>/dev/null || true
codesign -v "$OUT" && echo "  ✓ 签名有效"

echo
echo "→ 产物：$OUT"
lipo -info "$OUT/Contents/MacOS/RimePanelBar" 2>/dev/null | sed 's/^/  /'
du -sh "$OUT" | sed 's/^/  /'
echo
echo "装到 ~/Applications："
echo "  cp -R \"$OUT\" ~/Applications/"
