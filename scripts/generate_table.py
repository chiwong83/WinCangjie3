#!/usr/bin/env python3
"""
Generate Resources/cangjie3.tsv for WinCangjie3 (Microsoft Windows Cangjie 3rd Gen for macOS).

Tiers:
  0 = Classic Microsoft Windows Big5 Cangjie 3 + Windows zx full-width punctuation codes
      (preserves deterministic Windows Big5 candidate ordering)
  1 = HKSCS Hong Kong Supplementary Characters (e.g. 嘅, 喺, 啲, 咗, 㗎, 嘢, 哋, 嚟, 啱, 攰, 瞓, 冚)
  2 = Extended Unicode CJK Cangjie 3 characters (from libcangjie Public Domain v3 table)

All Private Use Area (PUA) characters (U+E000..U+F8FF, U+F0000..U+10FFFF) are stripped.
"""

import os
import sqlite3
import sys

def is_pua_or_control(s: str) -> bool:
    if not s:
        return True
    for ch in s:
        cp = ord(ch)
        if cp < 0x20:
            return True
        if 0xE000 <= cp <= 0xF8FF:
            return True
        if 0xF0000 <= cp <= 0x10FFFF:
            return True
    return False

def is_valid_code(code: str) -> bool:
    if not code or len(code) > 5:
        return False
    return code.isascii() and code.isalpha() and code.islower()

def main():
    if len(sys.argv) != 4:
        print(f"Usage: {sys.argv[0]} <ibus_cangjie3.db> <libcangjie_cangjie.db> <output.tsv>")
        sys.exit(1)

    ibus_db_path, lib_db_path, out_path = sys.argv[1], sys.argv[2], sys.argv[3]

    entries = []  # list of (code, char, tier, rank)
    seen_code_char = set()
    big5_chars = set()

    # 1. Load Tier 0 (Classic Windows Big5 + zx punctuation) and Tier 1 (HKSCS/Common Ext)
    #    from ibus-table-cangjie3 (cangjie3.txt, freely redistributable without restriction).
    ci = sqlite3.connect(ibus_db_path)
    rows = ci.execute(
        "SELECT tabkeys, phrase, freq, id FROM phrases ORDER BY tabkeys ASC, freq DESC, id ASC"
    ).fetchall()
    ci.close()

    # Preserve exact ordering per code within each tier
    tier0_rows = []
    tier1_rows = []
    for code, ch, freq, row_id in rows:
        if not is_valid_code(code):
            continue
        if is_pua_or_control(ch):
            continue
        key = (code, ch)
        if key in seen_code_char:
            continue
        seen_code_char.add(key)

        if freq >= 400:
            tier0_rows.append((code, ch, freq, row_id))
            big5_chars.add(ch)
        else:
            tier1_rows.append((code, ch, freq, row_id))

    # Ensure common Hong Kong Cangjie 3 alternate codes are present in Tier 1
    hk_extras = [
        ("rhpu", "嘅"),  # Common HK alternate for 嘅 (alongside raiu)
    ]
    for code, ch in hk_extras:
        if (code, ch) not in seen_code_char:
            seen_code_char.add((code, ch))
            tier1_rows.append((code, ch, 10, 999999))

    # Assign per-code sequential rank
    code_ranks = {}
    for code, ch, _, _ in tier0_rows:
        r = code_ranks.get(code, 0)
        entries.append((code, ch, 0, r))
        code_ranks[code] = r + 1

    for code, ch, _, _ in tier1_rows:
        r = code_ranks.get(code, 0)
        entries.append((code, ch, 1, r))
        code_ranks[code] = r + 1

    # 2. Load Tier 2 (Extended Unicode CJK Cangjie 3) from libcangjie (Public Domain)
    #    Only include characters that are NOT already covered in Big5/HKSCS (so we never
    #    inject CJ5 alternate codes like oos->作 or mwsl->面 into classic CJ3 codes!).
    cl = sqlite3.connect(lib_db_path)
    lib_rows = cl.execute("""
        SELECT c.code, ch.chchar, ch.big5, ch.hkscs, c.frequency, ch.char_index
        FROM codes c
        JOIN chars ch ON c.char_index = ch.char_index
        WHERE c.version = 3
          AND ch.zh = 1
          AND ch.punct = 0
          AND ch.symbol = 0
        ORDER BY c.code ASC, ch.hkscs DESC, c.frequency DESC, ch.char_index ASC
    """).fetchall()
    cl.close()

    existing_chars = {ch for _, ch, _, _ in entries}
    tier2_count = 0
    for code, ch, is_big5, is_hkscs, freq, char_idx in lib_rows:
        if not is_valid_code(code):
            continue
        if code.startswith("z"):
            continue
        if is_pua_or_control(ch):
            continue
        # Never add alternate codes for characters that already have their canonical CJ3 code
        if ch in existing_chars:
            continue
        key = (code, ch)
        if key in seen_code_char:
            continue
        seen_code_char.add(key)

        tier = 1 if is_hkscs == 1 else 2
        r = code_ranks.get(code, 0)
        entries.append((code, ch, tier, r))
        code_ranks[code] = r + 1
        if tier == 2:
            tier2_count += 1

    # Sort deterministically by (code, tier, rank)
    entries.sort(key=lambda x: (x[0], x[2], x[3]))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("# WinCangjie3 Table (Microsoft Windows Cangjie 3rd Generation)\n")
        f.write("# Format: code<TAB>char<TAB>tier\n")
        f.write("# tier 0 = Classic Windows Big5 CJ3 + zx punctuation\n")
        f.write("# tier 1 = HKSCS Hong Kong Supplementary Characters\n")
        f.write("# tier 2 = Extended Unicode CJK CJ3\n")
        for code, ch, tier, _ in entries:
            f.write(f"{code}\t{ch}\t{tier}\n")

    t0 = sum(1 for e in entries if e[2] == 0)
    t1 = sum(1 for e in entries if e[2] == 1)
    t2 = sum(1 for e in entries if e[2] == 2)
    print(f"Generated {out_path}: total={len(entries)} (tier0={t0}, tier1={t1}, tier2={t2})")

if __name__ == "__main__":
    main()
