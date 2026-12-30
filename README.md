# 微軟倉頡三代 for macOS (`WinCangjie3`)

專為習慣 **Microsoft Windows 倉頡第三代** 拆碼同打字手感嘅 macOS 用家而寫嘅原生輸入法應用程式（採用 Apple 原生 `InputMethodKit` + Swift 開發，零第三方依賴）。

---

## 特色功能（貼近微軟 Windows 倉頡三代手感）

1. **純正微軟倉頡第三代拆碼與排序**
   - 採用純正三代拆碼：例如 `作` (`ohs` 人竹尸)、`面` (`mwyl` 一田卜中)、`起` (`goru` 土口山)、`巷` (`tcru` 廿金口山)、`鬼` (`hi` 竹戈)、`為` (`iknf` 戈大弓火)、`與` (`hxyc` 竹難卜金)、`舉` (`hcq` 竹金手)、`說` (`yrcru` 卜口金口山)、`直` (`jbmm` 十月一一)、`真` (`jbmc` 十月一金)。
   - 保留 Windows 經典同碼選字次序（例如 `hi` → 1. 么、2. 鬼；`su` → 1. 己、2. 已、3. 㔾）。
2. **三種字集模式即時切換（選單列）**
   - **繁體 Big5 + 香港常用字（預設）**：包含完整 Big5 經典字集 + HKSCS 香港字（`嘅`、`喺`、`啲`、`咗`、`㗎`、`嘢`、`哋`、`嚟`、`啱`、`攰`、`瞓`、`冚` 等），並確保 Big5 字優先排前。
   - **純微軟 Big5 經典字集**：完全跟足舊版微軟 Big5 單字選字數目（例如 `bu` 直接出 `目`、`ym` 直接出 `上`，唔會彈出選字窗）。
   - **大字集**：涵蓋超過 **74,700 筆** Unicode 擴展漢字三代編碼。
3. **微軟經典操作手感**
   - **空白鍵單字直出**：只有 1 個候選字時按空白鍵即刻出字；多於 1 字時彈出候選視窗，繼續按空白鍵可翻頁（亦可改為直接選取高亮字）。
   - **打下一個字根自動送出第 1 字**：開咗候選視窗後直接打下一個字嘅字根，會自動送出當前高亮字並開始組下一個字。
   - **單按 `Shift` 鍵切換中／英**：跟足 Windows 習慣，輕按一下左或右 `Shift` 即切換中文／英文模式，並喺游標旁顯示半透明提示。
   - **`Caps Lock` 直接打英文**：開啟大寫鎖定時直接輸入英文字母。
   - **Windows `zx` 全形標點碼**：支援 `zxab`（，）、`zxac`（、）、`zxad`（。）、`zxag`（；）、`zxah`（：）、`zxai`（？）、`zxaj`（！）等 74 個微軟 `zx` 標點碼，亦支援全形／半形標點直接切換及 `Ctrl + 標點` 快速全形標點。
   - **萬用字元查詢（`*` 或 `z`）**：唔記得中間字根可以打 `o*s`、`a*a` 或 `ozs`，候選視窗仲會自動顯示完整倉頡字根提示。
4. **原生 macOS 外觀**
   - 支援 **淺色 / 深色模式 (Light / Dark Mode)** 毛玻璃浮動候選視窗。
   - 支援 **橫排（微軟經典）** 及 **直排** 切換，支援滑鼠點擊選字與多螢幕邊界自動防遮擋。

---

## 安裝方法（只需 1 條指令，無需安裝完整版 Xcode）

1. 確認 Mac 已安裝 Apple 指令列工具（如未安裝，喺終端機執行）：
   ```bash
   xcode-select --install
   ```

2. 喺終端機進入本專案目錄並執行編譯與安裝腳本：
   ```bash
   cd WinCangjie3
   chmod +x scripts/build_and_install.sh scripts/uninstall.sh
   ./scripts/build_and_install.sh --install
   ```
   > 如想編譯同時支援 Apple Silicon (M1/M2/M3/M4) 及 Intel Mac 嘅 Universal Binary：
   > ```bash
   > ./scripts/build_and_install.sh --universal --install
   > ```

   如想打包成可以直接雙擊開啟、拖拉／一鍵安裝嘅 **`.dmg` 安裝檔**：
   ```bash
   ./scripts/build_dmg.sh --universal
   ```
   完成後會喺 `build/WinCangjie3-1.0.0.dmg` 產生安裝映像檔（內附 `WinCangjie3.app`、`Input Methods` 捷徑、`一鍵安裝.command`、`解除安裝.command` 同 `使用說明.txt`）。

   另外專案已內建 [build-dmg.yml](.github/workflows/build-dmg.yml)，推上 GitHub 後會自動用雲端 macOS 編譯並提供 **`WinCangjie3-1.0.0.dmg`** 下載。

3. **喺 macOS 啟用輸入法（只需設定一次）**：
   - 打開 **「系統設定」(System Settings)** → **「鍵盤」(Keyboard)** → **「文字輸入」** 旁的 **「編輯...」(Edit)**
   - 按左下角 **`+`**
   - 選擇 **「繁體中文」(Chinese, Traditional)** → 點選 **「微軟倉頡三代」** → 按 **「加入」(Add)**
   - *(如首次安裝後清單未立即出現，請登出 macOS 再重新登入即可。)*

---

## 常用按鍵一覽

| 按鍵 | 功能 |
| :--- | :--- |
| `A`–`Y` | 輸入倉頡字根（最多 5 碼） |
| `Space`（空白鍵） | 單字直出／多字開啟候選視窗／候選視窗內翻頁 |
| `1`–`9` | 選取對應編號之候選字 |
| `Enter` | 確認選取目前高亮候選字 |
| `Backspace` | 刪除最後一個字根（候選視窗開啟時同時關閉視窗） |
| `Esc` | 清除目前組字並關閉候選視窗 |
| `←` `→` `↑` `↓` | 移動候選字選取項目 |
| `PageUp` / `PageDown` / `<` / `>` / `-` / `=` | 候選視窗上／下一頁 |
| 單按左或右 `Shift` | 快速切換 **中文（倉頡三代）** ／ **英文** |
| `zxab` / `zxac` / `zxad` / `zxai` / `zxaj` | 微軟 `zx` 標點碼（`，` `、` `。` `？` `！` 等） |
| `*` 或 `z`（非 `zx`） | 萬用字元反查（例：`o*s`、`t*hc`） |

---

## 解除安裝

```bash
./scripts/uninstall.sh
```
然後喺 **「系統設定 → 鍵盤 → 文字輸入」** 移除「微軟倉頡三代」即可。

---

## 專案結構

```text
WinCangjie3/
├── Sources/
│   ├── WinCangjie3Core/          # 純 Swift 核心引擎（詞庫、拆碼、狀態機、設定）
│   │   ├── KeyMap.swift
│   │   ├── Preferences.swift
│   │   ├── CangjieTable.swift
│   │   └── CangjieEngine.swift
│   └── WinCangjie3Mac/           # macOS InputMethodKit 介面與控制器
│       ├── main.swift
│       ├── AppDelegate.swift
│       ├── WinCangjie3Controller.swift
│       └── CandidateWindow.swift
├── Resources/
│   ├── cangjie3.tsv              # 74,711 筆倉頡三代詞庫（Big5 + HKSCS + Unicode）
│   ├── Info.plist                # macOS InputMethodKit 設定檔
│   ├── LICENSE_DATA.txt          # 詞庫開源授權聲明
│   ├── zh-Hant.lproj/InfoPlist.strings
│   └── en.lproj/InfoPlist.strings
├── Tests/
│   ├── WinCangjie3CoreTests/     # Swift XCTest 單元測試（可於 Mac 執行 `swift test`）
│   └── test_table_and_engine.py  # 詞庫完整性與三代拆碼自動化驗證腳本
├── scripts/
│   ├── build_and_install.sh      # 一鍵編譯與安裝腳本
│   ├── uninstall.sh              # 解除安裝腳本
│   ├── make_icon.swift           # Retina 選單列「倉」圖示產生器
│   └── generate_table.py         # 詞庫建置腳本
└── Package.swift                 # SwiftPM 設定檔
```
