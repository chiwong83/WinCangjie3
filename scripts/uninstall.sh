#!/usr/bin/env bash
set -euo pipefail

INSTALL_PATH="$HOME/Library/Input Methods/WinCangjie3.app"

echo "==> 正在停止 WinCangjie3..."
killall WinCangjie3 >/dev/null 2>&1 || true

if [[ -d "$INSTALL_PATH" ]]; then
    echo "==> 正在移除 $INSTALL_PATH"
    rm -rf "$INSTALL_PATH"
    echo "✅ 已移除微軟倉頡三代 (WinCangjie3)。請於「系統設定 → 鍵盤 → 輸入方式」移除該項目。"
else
    echo "找不到已安裝的 $INSTALL_PATH。"
fi
