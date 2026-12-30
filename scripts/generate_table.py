#!/usr/bin/env python3
"""
Generate Resources/cangjie3.tsv for WinCangjie3 (Microsoft Windows Cangjie 3rd Gen for macOS).

Format: code<TAB>char<TAB>tier<TAB>freq
  - Lines within each (code, tier) are stored in Classic Windows Big5 deterministic order.
  - `freq` stores authentic Traditional Chinese (HK/TW) corpus frequency derived from
    rime-data-jyut6ping3 (essay-cantonese.txt) + rime-data-luna-pinyin, enabling
    Windows 11-style common-character-first candidate ordering while still allowing
    instant switching back to Classic Big5 fixed order in Preferences!

Tiers:
  0 = Classic Microsoft Windows Big5 Cangjie 3 + Windows zx full-width punctuation codes
  1 = Genuine HKSCS Hong Kong Supplementary Characters (excluding CJK radical symbols & PUA)
  2 = Extended Unicode CJK Cangjie 3 characters + CJK radical symbols (from libcangjie v3)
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

def is_cjk_radical_or_compat(s: str) -> bool:
    """Detect CJK Radicals Supplement / Kangxi Radicals / CJK Compatibility Ideographs
    that shouldn't pollute everyday Big5+HKSCS Tier 1 lookups (e.g. ⻣ on 骨, ⺕ on 刁)."""
    if len(s) != 1:
        return False
    cp = ord(s)
    return (0x2E80 <= cp <= 0x2FDF) or (0xF900 <= cp <= 0xFAFF) or (0x2F800 <= cp <= 0x2FA1F)

def is_valid_code(code: str) -> bool:
    if not code or len(code) > 5:
        return False
    return code.isascii() and code.isalpha() and code.islower()

def load_corpus_frequencies(essay_path: str, luna_path: str) -> dict:
    freq = {}
    if essay_path and os.path.exists(essay_path):
        with open(essay_path, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line or line.startswith("#"):
                    continue
                parts = line.split("\t")
                if len(parts) >= 2 and parts[1].isdigit():
                    word, w = parts[0], int(parts[1])
                    if len(word) == 1:
                        freq[word] = freq.get(word, 0) + w * 2
                    else:
                        for ch in word:
                            freq[ch] = freq.get(ch, 0) + w

    if luna_path and os.path.exists(luna_path):
        in_body = False
        with open(luna_path, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line == "...":
                    in_body = True
                    continue
                if not in_body or not line or line.startswith("#"):
                    continue
                parts = line.split("\t")
                if len(parts) >= 3 and len(parts[0]) == 1:
                    ch, val = parts[0], parts[2]
                    bonus = 0
                    if val.endswith("%"):
                        try:
                            bonus = int(float(val[:-1]) * 10)
                        except ValueError:
                            bonus = 0
                    elif val.isdigit():
                        bonus = int(val)
                    if bonus > 0 and ch not in freq:
                        freq[ch] = bonus

    # Fine-tune a few well-known everyday HK/TW pairs where proper-noun corpus bias skews raw counts
    overrides = {
        "喜": max(freq.get("喜", 0), freq.get("嘉", 0) + 50000),
        "燊": max(freq.get("燊", 0), freq.get("爃", 0) + 1000),
    }
    freq.update(overrides)
    return freq

def main():
    if len(sys.argv) < 4:
        print(f"Usage: {sys.argv[0]} <ibus_cangjie3.db> <libcangjie_cangjie.db> <output.tsv> [essay_cantonese.txt] [luna_pinyin.dict.yaml]")
        sys.exit(1)

    ibus_db_path = sys.argv[1]
    lib_db_path = sys.argv[2]
    out_path = sys.argv[3]
    essay_path = sys.argv[4] if len(sys.argv) > 4 else ""
    luna_path = sys.argv[5] if len(sys.argv) > 5 else ""

    corpus_freq = load_corpus_frequencies(essay_path, luna_path)

    # Load verified HKSCS set from libcangjie so Tier 1 stays strictly clean HKSCS
    cl = sqlite3.connect(lib_db_path)
    hkscs_chars = {r[0] for r in cl.execute("SELECT chchar FROM chars WHERE hkscs=1").fetchall()}

    entries = []  # list of (code, char, tier, rank, freq)
    seen_code_char = set()

    # 1. Load Tier 0 (Classic Windows Big5 + zx punctuation) and Tier 1 (HKSCS) from ibus-table-cangjie3
    ci = sqlite3.connect(ibus_db_path)
    rows = ci.execute(
        "SELECT tabkeys, phrase, freq, id FROM phrases ORDER BY tabkeys ASC, freq DESC, id ASC"
    ).fetchall()
    ci.close()

    tier0_rows = []
    tier1_rows = []
    tier2_demoted = []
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
            tier0_rows.append((code, ch))
        else:
            # Keep genuine HKSCS everyday characters in Tier 1; demote CJK radical symbols & non-HKSCS leaks to Tier 2
            if ch in hkscs_chars and not is_cjk_radical_or_compat(ch):
                tier1_rows.append((code, ch))
            else:
                tier2_demoted.append((code, ch))

    # Ensure common Hong Kong Cangjie 3 alternate codes are present in Tier 1
    hk_extras = [
        ("rhpu", "嘅"),
    ]
    for code, ch in hk_extras:
        if (code, ch) not in seen_code_char:
            seen_code_char.add((code, ch))
            tier1_rows.append((code, ch))

    code_ranks = {}
    for code, ch in tier0_rows:
        r = code_ranks.get(code, 0)
        entries.append((code, ch, 0, r, corpus_freq.get(ch, 0)))
        code_ranks[code] = r + 1

    for code, ch in tier1_rows:
        r = code_ranks.get(code, 0)
        entries.append((code, ch, 1, r, corpus_freq.get(ch, 0)))
        code_ranks[code] = r + 1

    for code, ch in tier2_demoted:
        r = code_ranks.get(code, 0)
        entries.append((code, ch, 2, r, corpus_freq.get(ch, 0)))
        code_ranks[code] = r + 1

    # 2. Load Tier 2 (Extended Unicode CJK Cangjie 3) from libcangjie (Public Domain)
    lib_rows = cl.execute("""
        SELECT c.code, ch.chchar, ch.hkscs, c.frequency, ch.char_index
        FROM codes c
        JOIN chars ch ON c.char_index = ch.char_index
        WHERE c.version = 3
          AND ch.zh = 1
          AND ch.punct = 0
          AND ch.symbol = 0
        ORDER BY c.code ASC, ch.hkscs DESC, c.frequency DESC, ch.char_index ASC
    """).fetchall()
    cl.close()

    existing_chars = {ch for _, ch, _, _, _ in entries}
    for code, ch, is_hkscs, _, _ in lib_rows:
        if not is_valid_code(code) or code.startswith("z") or is_pua_or_control(ch):
            continue
        if ch in existing_chars:
            continue
        key = (code, ch)
        if key in seen_code_char:
            continue
        seen_code_char.add(key)

        tier = 1 if (is_hkscs == 1 and not is_cjk_radical_or_compat(ch)) else 2
        r = code_ranks.get(code, 0)
        entries.append((code, ch, tier, r, corpus_freq.get(ch, 0)))
        code_ranks[code] = r + 1

    # Sort deterministically by (code, tier, Big5/table rank)
    entries.sort(key=lambda x: (x[0], x[2], x[3]))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("# WinCangjie3 Table (Microsoft Windows Cangjie 3rd Generation)\n")
        f.write("# Format: code<TAB>char<TAB>tier<TAB>freq\n")
        f.write("# tier 0 = Classic Windows Big5 CJ3 + zx punctuation (Big5 order preserved)\n")
        f.write("# tier 1 = HKSCS Hong Kong Supplementary Characters\n")
        f.write("# tier 2 = Extended Unicode CJK CJ3\n")
        f.write("# freq   = Traditional Chinese (HK/TW) corpus frequency for Win 11 ordering\n")
        for code, ch, tier, _, cf in entries:
            f.write(f"{code}\t{ch}\t{tier}\t{cf}\n")

    t0 = sum(1 for e in entries if e[2] == 0)
    t1 = sum(1 for e in entries if e[2] == 1)
    t2 = sum(1 for e in entries if e[2] == 2)
    print(f"Generated {out_path}: total={len(entries)} (tier0={t0}, tier1={t1}, tier2={t2})")

if __name__ == "__main__":
    main()
