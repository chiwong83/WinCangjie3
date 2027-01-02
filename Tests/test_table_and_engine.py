#!/usr/bin/env python3
"""
Automated verification suite for WinCangjie3:
1. Validates Resources/cangjie3.tsv integrity (4 columns, no PUA, valid 1-5 ASCII codes, clean HKSCS Tier 1).
2. Verifies classic Microsoft Windows Cangjie 3rd Generation distinguishing codes & CJ5 isolation.
3. Verifies Windows 11 common-character-first frequency ordering vs Classic Big5 fixed ordering.
4. Verifies Hong Kong HKSCS Cantonese characters and Windows `zx` punctuation codes.
5. Validates Resources/Info.plist XML syntax, shell scripts, and Swift IMK consistency.
"""

import os
import plistlib
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TSV_PATH = os.path.join(ROOT, "Resources", "cangjie3.tsv")
PLIST_PATH = os.path.join(ROOT, "Resources", "Info.plist")

def load_table():
    table = {}
    tier_counts = {0: 0, 1: 0, 2: 0}
    total = 0
    with open(TSV_PATH, "r", encoding="utf-8") as f:
        for line_no, raw in enumerate(f, 1):
            line = raw.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            assert len(parts) == 4, f"Line {line_no}: expected 4 columns, got {len(parts)}"
            code, ch, tier_str, freq_str = parts
            assert 1 <= len(code) <= 5 and code.isascii() and code.isalpha() and code.islower(), \
                f"Line {line_no}: invalid code {code!r}"
            assert ch, f"Line {line_no}: empty char"
            for c in ch:
                cp = ord(c)
                assert not (0xE000 <= cp <= 0xF8FF), f"Line {line_no}: PUA char U+{cp:04X}"
                assert not (0xF0000 <= cp <= 0x10FFFF), f"Line {line_no}: Supp PUA char U+{cp:04X}"
            tier = int(tier_str)
            freq = int(freq_str)
            assert tier in (0, 1, 2), f"Line {line_no}: invalid tier {tier}"
            assert freq >= 0, f"Line {line_no}: negative freq {freq}"
            table.setdefault(code, []).append((ch, tier, freq))
            tier_counts[tier] += 1
            total += 1
    return table, tier_counts, total

def lookup_classic(table, code, max_tier=1):
    return [ch for ch, t, _ in table.get(code, []) if t <= max_tier]

def lookup_win11(table, code, max_tier=1):
    entries = [(idx, ch, t, f) for idx, (ch, t, f) in enumerate(table.get(code, [])) if t <= max_tier]
    entries.sort(key=lambda x: (x[2], -x[3], x[0]))
    return [x[1] for x in entries]

def test_cangjie3_table():
    table, tier_counts, total = load_table()
    print(f"[OK] Loaded cangjie3.tsv: total={total}, tier0={tier_counts[0]}, tier1={tier_counts[1]}, tier2={tier_counts[2]}")
    assert tier_counts[0] >= 13000, "Tier 0 Big5 count unexpectedly small"
    assert tier_counts[1] >= 3800, "Tier 1 HKSCS count unexpectedly small"
    assert tier_counts[2] >= 50000, "Tier 2 Extended count unexpectedly small"

    # 1. Classic Microsoft Windows Cangjie 3 distinguishing codes (CJ3 vs CJ5)
    cj3_exact = {
        "ohs": "作",
        "mwyl": "面",
        "goru": "起",
        "tcru": "巷",
        "iknf": "為",
        "hxyc": "與",
        "hcq": "舉",
        "yrcru": "說",
        "jbmm": "直",
        "jbmc": "真",
        "qmb": "青",
        "bgr": "周",
        "hgr": "告",
        "jaf": "煮",
        "jchwk": "窗",
        "hapi": "的",
        "ohvf": "係",
        "rmmr": "唔",
    }
    for code, expected in cj3_exact.items():
        cands = lookup_win11(table, code, max_tier=0)
        assert expected in cands and cands[0] == expected, f"Expected {expected} as #1 for {code}, got {cands}"

    # Ensure CJ5-only alternate codes do NOT pollute classic CJ3!
    assert "作" not in lookup_win11(table, "oos", max_tier=2), "CJ5 code oos should not map to 作"
    assert "面" not in lookup_win11(table, "mwsl", max_tier=2), "CJ5 code mwsl should not map to 面"
    assert "起" not in lookup_win11(table, "gosu", max_tier=2), "CJ5 code gosu should not map to 起"
    print("[OK] Classic Microsoft Windows Cangjie 3 codes & CJ5 isolation verified")

    # 2. Windows 11 common-character-first frequency ordering
    win11_top1 = {
        "okr": "知",    # vs 佑
        "wd": "果",     # vs 困
        "vid": "樂",    # vs 槳
        "tvid": "藥",   # vs 孳
        "rji": "戰",    # vs 戢
        "irp": "感",    # vs 怠
        "ipp": "態",    # vs 庇
        "ifp": "憑",    # vs 慼
        "giks": "勢",   # vs 劫
        "anau": "晚",   # vs 冕
        "afmbc": "顯",  # vs 顥
        "hi": "鬼",     # vs 么
        "tmd": "某",    # vs 芋
        "mrno": "歌",   # vs 砍
        "nl": "引",     # vs 弔
        "mgok": "致",   # vs 玫
        "dtmc": "橫",   # vs 棋
        "hmnl": "郵",   # vs 邸
        "grtr": "喜",   # vs 嘉
        "a": "日",      # vs 曰
    }
    for code, expected in win11_top1.items():
        cands = lookup_win11(table, code, max_tier=0)
        assert cands[0] == expected, f"Win 11 ordering: expected {expected} as #1 for {code}, got {cands}"
    print("[OK] Windows 11 common-character-first ordering verified (20/20 key collisions)")

    # 3. Classic Big5 deterministic ordering still preserved!
    assert lookup_classic(table, "hi", max_tier=0) == ["么", "鬼"]
    assert lookup_classic(table, "okr", max_tier=0) == ["佑", "知"]
    assert lookup_classic(table, "su", max_tier=0) == ["己", "已"]
    assert lookup_classic(table, "bu", max_tier=0) == ["目"]
    assert lookup_classic(table, "bu", max_tier=1) == ["目", "冚"]
    # Verify leaked CJK radical symbols are NO LONGER in Tier 1!
    assert lookup_win11(table, "bbb", max_tier=1) == ["骨"], "⻣ should not pollute 骨 in Tier 1"
    assert lookup_win11(table, "sm", max_tier=1) == ["刁"], "⺕ should not pollute 刁 in Tier 1"
    print("[OK] Classic Big5 order preserved & Tier 1 radical leaks removed")

    # 4. Hong Kong Cantonese HKSCS characters (tier 1)
    hk_tests = {
        "raiu": "嘅",
        "rhpu": "嘅",
        "rohf": "喺",
        "rhai": "啲",
        "rkm": "咗",
        "rkrd": "㗎",
        "rwgn": "嘢",
        "rgpd": "哋",
        "rhhe": "嚟",
        "rumr": "啱",
        "jeks": "攰",
        "buyrl": "瞓",
        "tqbu": "着",
    }
    for code, expected in hk_tests.items():
        cands = lookup_win11(table, code, max_tier=1)
        assert expected in cands, f"Expected HK char {expected} for {code}, got {cands}"
    print("[OK] Hong Kong HKSCS Cantonese characters verified")

    # 5. Microsoft Windows zx full-width punctuation codes
    zx_tests = {
        "zxaa": "\u3000",
        "zxab": "，",
        "zxac": "、",
        "zxad": "。",
        "zxag": "；",
        "zxah": "：",
        "zxai": "？",
        "zxaj": "！",
    }
    for code, expected in zx_tests.items():
        cands = lookup_win11(table, code, max_tier=0)
        assert cands == [expected], f"Expected [{expected!r}] for {code}, got {cands}"
    print("[OK] Microsoft Windows zx full-width punctuation codes verified")

def test_phrases_table():
    phrases_path = os.path.join(ROOT, "Resources", "phrases.tsv")
    assert os.path.exists(phrases_path), "Resources/phrases.tsv missing"
    table = {}
    total_phrases = 0
    with open(phrases_path, "r", encoding="utf-8") as f:
        for line_no, raw in enumerate(f, 1):
            line = raw.rstrip("\n")
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            assert len(parts) == 2, f"phrases.tsv line {line_no}: expected 2 columns"
            prefix, rest = parts
            assert len(prefix) == 1, f"phrases.tsv line {line_no}: prefix must be single char"
            suffixes = [s for s in rest.split(",") if s]
            assert suffixes, f"phrases.tsv line {line_no}: empty suffix list"
            for s in suffixes:
                for c in s:
                    cp = ord(c)
                    assert not (0xE000 <= cp <= 0xF8FF), f"PUA char U+{cp:04X} in phrases.tsv"
            table[prefix] = suffixes
            total_phrases += len(suffixes)
    assert len(table) >= 5000 and total_phrases >= 50000
    assert "港" in table["香"]
    assert "係" in table["唔"]
    assert "邊度" in table["喺"]
    assert "唔住" in table["對"]
    assert "話" in table["電"]
    print(f"[OK] Loaded phrases.tsv: prefixes={len(table)}, total_phrases={total_phrases}")

def test_info_plist():
    with open(PLIST_PATH, "rb") as f:
        plist = plistlib.load(f)
    assert plist["CFBundleIdentifier"] == "com.wincangjie3.inputmethod.WinCangjie3"
    assert plist["CFBundleShortVersionString"] == "1.2.0"
    assert plist["InputMethodConnectionName"] == "WinCangjie3_1_Connection"
    assert plist["InputMethodServerControllerClass"] == "WinCangjie3Controller"
    assert plist["LSBackgroundOnly"] is True
    assert plist["tsInputMethodCharacterRepertoireKey"] == ["Hant"]
    modes = plist["ComponentInputModeDict"]["tsInputModeListKey"]
    assert "com.wincangjie3.inputmethod.WinCangjie3.CJ3" in modes
    print("[OK] Resources/Info.plist validated with plistlib")

def test_scripts_and_swift_consistency():
    for rel in ["scripts/build_and_install.sh", "scripts/build_dmg.sh", "scripts/uninstall.sh"]:
        path = os.path.join(ROOT, rel)
        subprocess.run(["bash", "-n", path], check=True)
    print("[OK] Shell scripts syntax validated with bash -n")

    # Verify all Core/Mac Swift files and resources are listed in build_and_install.sh
    with open(os.path.join(ROOT, "scripts", "build_and_install.sh"), encoding="utf-8") as f:
        build_sh = f.read()
    assert "phrases.tsv" in build_sh, "phrases.tsv missing from scripts/build_and_install.sh!"
    for folder in ["Sources/WinCangjie3Core", "Sources/WinCangjie3Mac"]:
        for fn in os.listdir(os.path.join(ROOT, folder)):
            if fn.endswith(".swift"):
                assert fn in build_sh, f"{fn} missing from scripts/build_and_install.sh SWIFT_FILES!"

    ctrl_path = os.path.join(ROOT, "Sources", "WinCangjie3Mac", "WinCangjie3Controller.swift")
    app_del_path = os.path.join(ROOT, "Sources", "WinCangjie3Mac", "AppDelegate.swift")
    with open(ctrl_path, encoding="utf-8") as f:
        ctrl_src = f.read()
    with open(app_del_path, encoding="utf-8") as f:
        del_src = f.read()

    assert "@objc(WinCangjie3Controller)" in ctrl_src
    assert 'static let connectionName = "WinCangjie3_1_Connection"' in del_src
    # Regression guard: IMKInputController passes NSDictionary as sender, NEVER NSMenuItem!
    assert "_ sender: NSMenuItem)" not in ctrl_src, "IMK menu handlers must take Any?, not NSMenuItem!"
    assert ".submenu =" not in ctrl_src, "Avoid nested IMK submenus due to macOS TextInputMenuAgent bug!"

    for dirpath, _, filenames in os.walk(ROOT):
        for fn in filenames:
            if fn.endswith(".swift"):
                p = os.path.join(dirpath, fn)
                with open(p, encoding="utf-8") as f:
                    src = f.read()
                cleaned = re.sub(r'//.*', '', src)
                assert cleaned.count("{") == cleaned.count("}"), f"Unbalanced braces in {p}"
    print("[OK] Swift files structural consistency, build list & IMK bindings verified")

if __name__ == "__main__":
    test_cangjie3_table()
    test_phrases_table()
    test_info_plist()
    test_scripts_and_swift_consistency()
    print("\nALL VERIFICATION CHECKS PASSED!")
