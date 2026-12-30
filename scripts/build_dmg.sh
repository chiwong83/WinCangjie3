#!/usr/bin/env bash
set -euo pipefail

# WinCangjie3 (微軟倉頡三代 for macOS) — DMG Installer Builder
# Produces a ready-to-install macOS Disk Image: build/WinCangjie3-<version>.dmg
#
# Usage:
#   ./scripts/build_dmg.sh              # Build DMG for current Mac architecture
#   ./scripts/build_dmg.sh --universal  # Build Universal (Apple Silicon + Intel) DMG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
BUILD_DIR="$ROOT_DIR/build"
VERSION="1.1.0"
APP_NAME="WinCangjie3.app"
VOL_NAME="微軟倉頡三代 WinCangjie3"
DMG_NAME="WinCangjie3-${VERSION}.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
STAGE_DIR="$BUILD_DIR/dmg-staging"

BUILD_UNIVERSAL=false
for arg in "$@"; do
    case "$arg" in
        --universal)
            BUILD_UNIVERSAL=true
            ;;
        -h|--help)
            echo "Usage: $0 [--universal]"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            exit 1
            ;;
    esac
done

if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "錯誤：建立 macOS .dmg 與編譯 InputMethodKit 必須在 macOS 上執行。"
    echo "Error: Building the macOS .dmg requires macOS (hdiutil + Apple InputMethodKit SDK)."
    exit 1
fi

# 1. Build WinCangjie3.app
if [[ "$BUILD_UNIVERSAL" == true ]]; then
    "$SCRIPT_DIR/build_and_install.sh" --universal
else
    "$SCRIPT_DIR/build_and_install.sh"
fi

APP_BUNDLE="$BUILD_DIR/$APP_NAME"
if [[ ! -d "$APP_BUNDLE" ]]; then
    echo "錯誤：找不到編譯完成嘅 $APP_BUNDLE"
    exit 1
fi

# 2. Prepare clean DMG staging layout
echo "==> 正在準備 DMG 安裝內容..."
rm -rf "$STAGE_DIR" "$DMG_PATH"
mkdir -p "$STAGE_DIR"

cp -R "$APP_BUNDLE" "$STAGE_DIR/$APP_NAME"

# Drag-and-drop shortcut to system Input Methods folder
ln -s "/Library/Input Methods" "$STAGE_DIR/Input Methods"

# Double-clickable one-click installer (installs to user ~/Library/Input Methods — no password required!)
cat > "$STAGE_DIR/一鍵安裝.command" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_NAME="WinCangjie3.app"
DEST_DIR="$HOME/Library/Input Methods"

echo "=========================================="
echo "  微軟倉頡三代 (WinCangjie3) 一鍵安裝程式"
echo "=========================================="
echo ""

if [[ ! -d "$DIR/$APP_NAME" ]]; then
    echo "❌ 找不到 $APP_NAME，請確認你已打開 WinCangjie3.dmg。"
    read -r -p "按 Enter 鍵結束..."
    exit 1
fi

echo "==> 正在停止舊版本（如有）..."
killall WinCangjie3 >/dev/null 2>&1 || true

echo "==> 正在安裝至 $DEST_DIR/$APP_NAME ..."
mkdir -p "$DEST_DIR"
rm -rf "$DEST_DIR/$APP_NAME"
cp -R "$DIR/$APP_NAME" "$DEST_DIR/$APP_NAME"

# Remove quarantine flag if downloaded from the internet
xattr -dr com.apple.quarantine "$DEST_DIR/$APP_NAME" >/dev/null 2>&1 || true

echo ""
echo "✅ 安裝成功！"
echo ""
echo "下一步（只需設定一次）："
echo "1. 打開「系統設定」(System Settings) →「鍵盤」(Keyboard) →「文字輸入」旁的「編輯...」"
echo "2. 按左下角「+」→ 選擇「繁體中文」→ 選取「微軟倉頡三代」並按「加入」"
echo "3. 如清單未即時顯示，請登出 macOS 再重新登入即可！"
echo ""
read -r -p "按 Enter 鍵關閉此視窗..."
EOF
chmod +x "$STAGE_DIR/一鍵安裝.command"

# Uninstaller helper
cat > "$STAGE_DIR/解除安裝.command" << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

DEST_PATH="$HOME/Library/Input Methods/WinCangjie3.app"
killall WinCangjie3 >/dev/null 2>&1 || true
if [[ -d "$DEST_PATH" ]]; then
    rm -rf "$DEST_PATH"
    echo "✅ 已移除 $DEST_PATH"
else
    echo "找不到已安裝的 $DEST_PATH"
fi
echo "如曾於「系統設定 → 鍵盤 → 輸入方式」加入，請手動移除該項目。"
read -r -p "按 Enter 鍵關閉此視窗..."
EOF
chmod +x "$STAGE_DIR/解除安裝.command"

# Quick install guide inside the DMG
cat > "$STAGE_DIR/使用說明.txt" << 'EOF'
微軟倉頡三代 (WinCangjie3 for macOS) 安裝說明
============================================

【方法一：一鍵安裝（推薦，免輸入密碼）】
直接雙擊「一鍵安裝.command」，安裝到個人目錄：~/Library/Input Methods/
（如果 macOS 彈出安全性提示，請按右鍵 →「打開」→「打開」即可。）

【方法二：拖拉安裝（系統共用，需管理員密碼）】
直接將「WinCangjie3.app」拖進旁邊的「Input Methods」資料夾。

【啟用輸入法（只需設定一次）】
1. 打開「系統設定」(System Settings) →「鍵盤」(Keyboard) →「文字輸入」旁的「編輯...」
2. 按左下角「+」→ 選擇「繁體中文」(Chinese, Traditional)
3. 選取「微軟倉頡三代」並按「加入」
4. 如清單未即時顯示，請登出 macOS 再重新登入即可。

【常用操作】
• 空白鍵：單字直出／多字開啟候選視窗及翻頁
• 單按 Shift 鍵：切換中／英文模式
• 1–9 數字鍵：選字
• zx 編碼（如 zxab=，、zxac=、、zxad=。）：微軟標點輸入
• * 或 z：萬用字元查詢（例：o*s、a*a）
EOF

# 3. Create compressed macOS DMG using built-in hdiutil
echo "==> 正在封裝 DMG：$DMG_PATH ..."
hdiutil create \
    -volname "$VOL_NAME" \
    -srcfolder "$STAGE_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

rm -rf "$STAGE_DIR"

echo ""
echo "✅ DMG 製作完成：$DMG_PATH"
ls -lh "$DMG_PATH"
