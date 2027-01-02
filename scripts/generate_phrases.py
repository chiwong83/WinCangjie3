#!/usr/bin/env python3
"""
Generate Resources/phrases.tsv for WinCangjie3 (關聯字聯想詞庫).

Format: prefix<TAB>suffix1,suffix2,...
  - Built from rime-cantonese (essay-cantonese.txt, CC-BY-4.0) HK/Traditional Chinese corpus.
  - Strictly excludes PUA characters, Latin/digits, and duplicate suffixes.
  - Keeps top 18 associated words (length 1-4 suffix chars) per starting character,
    prioritizing natural Hong Kong & Traditional Chinese everyday phrases.
"""

import os
import sys

def is_clean_cjk_phrase(s: str) -> bool:
    if not s or len(s) < 2 or len(s) > 5:
        return False
    for ch in s:
        cp = ord(ch)
        if 0xE000 <= cp <= 0xF8FF or 0xF0000 <= cp <= 0x10FFFF:
            return False
        # Require standard CJK Unified Ideographs / Extension A / B+
        is_cjk = (
            (0x4E00 <= cp <= 0x9FFF)
            or (0x3400 <= cp <= 0x4DBF)
            or (0x20000 <= cp <= 0x2CEAF)
        )
        if not is_cjk:
            return False
    return True

def main():
    if len(sys.argv) != 3:
        print(f"Usage: {sys.argv[0]} <essay-cantonese.txt> <output_phrases.tsv>")
        sys.exit(1)

    essay_path, out_path = sys.argv[1], sys.argv[2]

    # prefix -> {suffix: max_freq}
    by_prefix = {}
    with open(essay_path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) < 2 or not parts[1].isdigit():
                continue
            word, freq = parts[0], int(parts[1])
            if not is_clean_cjk_phrase(word):
                continue
            if freq < 80:
                continue

            prefix = word[0]
            suffix = word[1:]
            bucket = by_prefix.setdefault(prefix, {})
            if freq > bucket.get(suffix, 0):
                bucket[suffix] = freq

    # Curated Hong Kong Cantonese & everyday Traditional Chinese supplements
    # (for chars like 喺 that may be missing or sparsely ranked in written corpora)
    supplements = {
        "喺": ["邊度", "呢度", "屋企", "香港", "度", "公司", "入面", "出面", "上面", "下面", "前面", "後面"],
        "咗": ["好多", "一陣", "少少", "啲", "未", "好耐", "先", "啦"],
        "㗎": ["啦", "嘛", "咩", "囉", "咋"],
        "啲": ["嘢", "人", "字", "錢", "水", "時間", "事", "色"],
        "嘢": ["食", "飲", "買", "玩", "睇", "做", "講"],
        "嘅": ["嘢", "人", "事", "話", "時候", "時間", "問題", "地方", "分別"],
        "唔": ["係", "好", "知", "識", "記得", "該", "使", "同", "怕", "夠", "得"],
        "係": ["唔係", "咪", "噉", "咁", "因為", "呢度", "嗰度", "真嘅", "假嘅"],
        "佢": ["哋", "話", "係", "唔", "想", "要", "去", "會", "有"],
        "我": ["哋", "想", "要", "係", "唔", "覺得", "會", "有", "去", "知", "講"],
        "你": ["哋", "好", "係", "唔", "想", "要", "點", "知", "有", "去"],
        "香": ["港", "港人", "港政府", "港大學", "蕉", "腸", "水", "味", "煙", "港島"],
        "今": ["日", "晚", "朝", "年", "次", "個", "天", "世"],
        "明": ["白", "日", "天", "年", "顯", "星", "知", "細", "信片"],
        "電": ["話", "腦", "視", "影", "郵", "池", "梯", "信", "力", "視機"],
        "謝": ["謝", "謝你", "謝大家", "絕", "幕", "意"],
        "對": ["唔住", "方", "於", "面", "話", "手", "象", "比", "付"],
        "問": ["題", "下", "你", "我", "過", "號", "卷", "答"],
    }

    for prefix, extras in supplements.items():
        bucket = by_prefix.setdefault(prefix, {})
        base = max(bucket.values(), default=100000) + 500000
        for idx, suf in enumerate(extras):
            bucket[suf] = max(bucket.get(suf, 0), base - idx * 100)

    # Emit top 18 suffixes per prefix for prefixes with >= 1 entry
    max_per_prefix = 18
    total_prefixes = 0
    total_pairs = 0
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    with open(out_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("# WinCangjie3 Associated Phrases Table (關聯字詞庫)\n")
        f.write("# Format: prefix<TAB>suffix1,suffix2,...\n")
        f.write("# Source: rime-cantonese (essay-cantonese.txt, CC-BY-4.0) + HK everyday phrases\n")
        for prefix in sorted(by_prefix.keys()):
            items = sorted(by_prefix[prefix].items(), key=lambda x: (-x[1], len(x[0]), x[0]))
            suffixes = [suf for suf, _ in items[:max_per_prefix]]
            if not suffixes:
                continue
            f.write(f"{prefix}\t{','.join(suffixes)}\n")
            total_prefixes += 1
            total_pairs += len(suffixes)

    print(f"Generated {out_path}: prefixes={total_prefixes}, total_phrases={total_pairs}")

if __name__ == "__main__":
    main()
