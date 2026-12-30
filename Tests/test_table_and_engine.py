#!/usr/bin/env python3
"""
Automated verification suite for WinCangjie3:
1. Validates Resources/cangjie3.tsv integrity (no PUA, valid 1-5 ASCII codes, tier structure).
2. Verifies classic Microsoft Windows Cangjie 3rd Generation distinguishing codes & ordering.
3. Verifies Hong Kong HKSCS Cantonese characters and Windows `zx` punctuation codes.
4. Validates Resources/Info.plist XML syntax and required InputMethodKit keys.
5. Checks shell scripts and Swift files for structural soundness.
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
            assert len(parts) == 3, f"Line {line_no}: expected 3 columns, got {len(parts)}"
            code, ch, tier_str = parts
            assert 1 <= len(code) <= 5 and code.isascii() and code.isalpha() and code.islower(), \
                f"Line {line_no}: invalid code {code!r}"
            assert ch, f"Line {line_no}: empty char"
            for c in ch:
                cp = ord(c)
                assert not (0xE000 <= cp <= 0xF8FF), f"Line {line_no}: PUA char U+{cp:04X}"
                assert not (0xF0000 <= cp <= 0x10FFFF), f"Line {line_no}: Supp PUA char U+{cp:04X}"
            tier = int(tier_str)
            assert tier in (0, 1, 2), f"Line {line_no}: invalid tier {tier}"
            table.setdefault(code, []).append((ch, tier))
            tier_counts[tier] += 1
            total += 1
    return table, tier_counts, total

def lookup(table, code, max_tier=1):
    return [ch for ch, t in table.get(code, []) if t <= max_tier]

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
        cands = lookup(table, code, max_tier=0)
        assert expected in cands, f"Expected {expected} for CJ3 code {code}, got {cands}"
        assert cands[0] == expected, f"Expected {expected} as #1 candidate for {code}, got {cands}"

    # Ensure CJ5-only alternate codes do NOT pollute classic CJ3!
    assert "作" not in lookup(table, "oos", max_tier=2), "CJ5 code oos should not map to 作"
    assert "面" not in lookup(table, "mwsl", max_tier=2), "CJ5 code mwsl should not map to 面"
    assert "起" not in lookup(table, "gosu", max_tier=2), "CJ5 code gosu should not map to 起"
    print("[OK] Classic Microsoft Windows Cangjie 3 codes & CJ5 isolation verified")

    # 2. Classic Windows Big5 deterministic multi-candidate order
    assert lookup(table, "a", max_tier=0) == ["日", "曰"]
    assert lookup(table, "hi", max_tier=0) == ["么", "鬼"]
    assert lookup(table, "su", max_tier=0) == ["己", "已"]
    assert lookup(table, "su", max_tier=1) == ["己", "已", "㔾"]
    assert lookup(table, "bu", max_tier=0) == ["目"]          # Classic Big5: single candidate!
    assert lookup(table, "bu", max_tier=1) == ["目", "冚"]    # Big5 + HKSCS: includes 冚!
    print("[OK] Deterministic Windows Big5 ordering & tier separation verified")

    # 3. Hong Kong Cantonese HKSCS characters (tier 1)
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
        cands = lookup(table, code, max_tier=1)
        assert expected in cands, f"Expected HK char {expected} for {code}, got {cands}"
    print("[OK] Hong Kong HKSCS Cantonese characters verified")

    # 4. Microsoft Windows zx full-width punctuation codes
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
        cands = lookup(table, code, max_tier=0)
        assert cands == [expected], f"Expected [{expected!r}] for {code}, got {cands}"
    print("[OK] Microsoft Windows zx full-width punctuation codes verified")

def test_info_plist():
    with open(PLIST_PATH, "rb") as f:
        plist = plistlib.load(f)
    assert plist["CFBundleIdentifier"] == "com.wincangjie3.inputmethod.WinCangjie3"
    assert plist["InputMethodConnectionName"] == "WinCangjie3_1_Connection"
    assert plist["InputMethodServerControllerClass"] == "WinCangjie3Controller"
    assert plist["LSBackgroundOnly"] is True
    assert plist["tsInputMethodCharacterRepertoireKey"] == ["Hant"]
    modes = plist["ComponentInputModeDict"]["tsInputModeListKey"]
    assert "com.wincangjie3.inputmethod.WinCangjie3.CJ3" in modes
    print("[OK] Resources/Info.plist validated with plistlib")

def test_scripts_and_swift_consistency():
    for rel in ["scripts/build_and_install.sh", "scripts/uninstall.sh"]:
        path = os.path.join(ROOT, rel)
        subprocess.run(["bash", "-n", path], check=True)
    print("[OK] Shell scripts syntax validated with bash -n")

    # Verify @objc(WinCangjie3Controller) matches Info.plist controller class
    ctrl_path = os.path.join(ROOT, "Sources", "WinCangjie3Mac", "WinCangjie3Controller.swift")
    app_del_path = os.path.join(ROOT, "Sources", "WinCangjie3Mac", "AppDelegate.swift")
    with open(ctrl_path, encoding="utf-8") as f:
        ctrl_src = f.read()
    with open(app_del_path, encoding="utf-8") as f:
        del_src = f.read()

    assert "@objc(WinCangjie3Controller)" in ctrl_src
    assert 'static let connectionName = "WinCangjie3_1_Connection"' in del_src

    # Verify brace balance across all Swift files
    for dirpath, _, filenames in os.walk(ROOT):
        for fn in filenames:
            if fn.endswith(".swift"):
                p = os.path.join(dirpath, fn)
                with open(p, encoding="utf-8") as f:
                    src = f.read()
                # Strip string literals & line comments for quick structural check
                cleaned = re.sub(r'//.*', '', src)
                assert cleaned.count("{") == cleaned.count("}"), f"Unbalanced braces in {p}"
    print("[OK] Swift files structural consistency & IMK bindings verified")

if __name__ == "__main__":
    test_cangjie3_table()
    test_info_plist()
    test_scripts_and_swift_consistency()
    print("\nALL VERIFICATION CHECKS PASSED!")
