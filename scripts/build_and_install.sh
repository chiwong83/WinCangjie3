#!/usr/bin/env bash
set -euo pipefail

# WinCangjie3 (微軟倉頡三代 for macOS) — One-Command Build & Install Script
# Requirements on macOS: Xcode Command Line Tools (`xcode-select --install`)
#
# Usage:
#   ./scripts/build_and_install.sh             # Build WinCangjie3.app into ./build/
#   ./scripts/build_and_install.sh --install   # Build and install into ~/Library/Input Methods/
#   ./scripts/build_and_install.sh --universal --install  # Build Apple Silicon + Intel Universal Binary

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
APP_NAME="WinCangjie3.app"
APP_BUNDLE="$BUILD_DIR/$APP_NAME"
INSTALL_DIR="$HOME/Library/Input Methods"

DO_INSTALL=false
BUILD_UNIVERSAL=false

for arg in "$@"; do
    case "$arg" in
        --install)
            DO_INSTALL=true
            ;;
        --universal)
            BUILD_UNIVERSAL=true
            ;;
        -h|--help)
            echo "Usage: $0 [--universal] [--install]"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            exit 1
            ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "錯誤：此編譯腳本必須在 macOS 上執行（需要 Apple InputMethodKit SDK）。"
    echo "Error: This build script must be run on macOS."
    exit 1
fi

if ! command -v swiftc >/dev/null 2>&1; then
    echo "錯誤：找不到 swiftc。請先在終端機執行：xcode-select --install"
    exit 1
fi

SDK_PATH="$(xcrun --show-sdk-path --sdk macosx)"
SWIFT_FILES=(
    "$ROOT_DIR/Sources/WinCangjie3Core/KeyMap.swift"
    "$ROOT_DIR/Sources/WinCangjie3Core/Preferences.swift"
    "$ROOT_DIR/Sources/WinCangjie3Core/UserFrequencyStore.swift"
    "$ROOT_DIR/Sources/WinCangjie3Core/PhraseTable.swift"
    "$ROOT_DIR/Sources/WinCangjie3Core/CangjieTable.swift"
    "$ROOT_DIR/Sources/WinCangjie3Core/CangjieEngine.swift"
    "$ROOT_DIR/Sources/WinCangjie3Mac/AppDelegate.swift"
    "$ROOT_DIR/Sources/WinCangjie3Mac/CandidateWindow.swift"
    "$ROOT_DIR/Sources/WinCangjie3Mac/WinCangjie3Controller.swift"
    "$ROOT_DIR/Sources/WinCangjie3Mac/main.swift"
)

echo "==> 正在準備組建目錄：$APP_BUNDLE"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources/zh-Hant.lproj"
mkdir -p "$APP_BUNDLE/Contents/Resources/en.lproj"

compile_arch() {
    local arch="$1"
    local out_bin="$2"
    echo "==> 正在編譯 Swift 程式碼 ($arch)..."
    swiftc \
        -O \
        -sdk "$SDK_PATH" \
        -target "${arch}-apple-macos13.0" \
        -framework Cocoa \
        -framework InputMethodKit \
        -framework Carbon \
        "${SWIFT_FILES[@]}" \
        -o "$out_bin"
}

if [[ "$BUILD_UNIVERSAL" == true ]]; then
    compile_arch "arm64" "$BUILD_DIR/WinCangjie3-arm64"
    echo "==> 嘗試編譯 Intel (x86_64) 版本以建立 Universal Binary..."
    if compile_arch "x86_64" "$BUILD_DIR/WinCangjie3-x86_64" 2>/dev/null; then
        echo "==> 正在合併為 Universal Binary (Apple Silicon + Intel)..."
        lipo -create "$BUILD_DIR/WinCangjie3-arm64" "$BUILD_DIR/WinCangjie3-x86_64" \
            -output "$APP_BUNDLE/Contents/MacOS/WinCangjie3"
        rm -f "$BUILD_DIR/WinCangjie3-arm64" "$BUILD_DIR/WinCangjie3-x86_64"
    else
        echo "⚠️  目前 macOS Command Line Tools 僅支援 Apple Silicon (arm64)，已自動改用原生 arm64 繼續封裝。"
        mv "$BUILD_DIR/WinCangjie3-arm64" "$APP_BUNDLE/Contents/MacOS/WinCangjie3"
        rm -f "$BUILD_DIR/WinCangjie3-x86_64"
    fi
else
    HOST_ARCH="$(uname -m)"
    compile_arch "$HOST_ARCH" "$APP_BUNDLE/Contents/MacOS/WinCangjie3"
fi

echo "==> 正在複製 Info.plist、詞庫與資源檔..."
cp "$ROOT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT_DIR/Resources/cangjie3.tsv" "$APP_BUNDLE/Contents/Resources/cangjie3.tsv"
cp "$ROOT_DIR/Resources/phrases.tsv" "$APP_BUNDLE/Contents/Resources/phrases.tsv"
cp "$ROOT_DIR/Resources/LICENSE_DATA.txt" "$APP_BUNDLE/Contents/Resources/LICENSE_DATA.txt"
cp "$ROOT_DIR/Resources/zh-Hant.lproj/InfoPlist.strings" "$APP_BUNDLE/Contents/Resources/zh-Hant.lproj/InfoPlist.strings"
cp "$ROOT_DIR/Resources/en.lproj/InfoPlist.strings" "$APP_BUNDLE/Contents/Resources/en.lproj/InfoPlist.strings"

echo "==> 正在產生選單列圖示 (icon.tiff)..."
swift "$ROOT_DIR/scripts/make_icon.swift" "$APP_BUNDLE/Contents/Resources/icon.tiff"

echo "==> 正在進行本機簽署 (ad-hoc codesign)..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> 編譯完成：$APP_BUNDLE"

if [[ "$DO_INSTALL" == true ]]; then
    echo "==> 正在安裝至：$INSTALL_DIR/$APP_NAME"
    mkdir -p "$INSTALL_DIR"
    killall WinCangjie3 >/dev/null 2>&1 || true
    rm -rf "$INSTALL_DIR/$APP_NAME"
    cp -R "$APP_BUNDLE" "$INSTALL_DIR/$APP_NAME"
    echo ""
    echo "✅ 安裝成功！"
    echo ""
    echo "下一步（只需設定一次）："
    echo "1. 打開「系統設定」(System Settings) →「鍵盤」(Keyboard) →「文字輸入」旁的「編輯...」(Edit)"
    echo "2. 按左下角「+」→ 選擇「繁體中文」(Chinese, Traditional) → 選取「微軟倉頡三代」並按「加入」"
    echo "3. 如果列表未即時顯示「微軟倉頡三代」，請先登出再重新登入 macOS（或重開機）即可！"
fi
