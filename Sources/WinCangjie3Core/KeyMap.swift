import Foundation

/// Microsoft Windows Cangjie 3rd Generation keyboard & radical mapping.
public enum CangjieKeyMap {
    /// Standard 26-key Cangjie radical layout (A-Z).
    public static let keyToRadical: [Character: Character] = [
        "a": "日", "b": "月", "c": "金", "d": "木", "e": "水",
        "f": "火", "g": "土", "h": "竹", "i": "戈", "j": "十",
        "k": "大", "l": "中", "m": "一", "n": "弓", "o": "人",
        "p": "心", "q": "手", "r": "口", "s": "尸", "t": "廿",
        "u": "山", "v": "女", "w": "田", "x": "難", "y": "卜",
        "z": "重"
    ]

    /// Convert an ASCII Cangjie code (e.g. "ohs" or "a*a") into display radicals (e.g. "人竹尸" or "日＊日").
    public static func displayRadicals(for code: String) -> String {
        var result = ""
        result.reserveCapacity(code.count)
        for ch in code.lowercased() {
            if let radical = keyToRadical[ch] {
                result.append(radical)
            } else if ch == "*" {
                result.append("＊")
            } else {
                result.append(ch)
            }
        }
        return result
    }

    /// Returns true if the character is a standard Cangjie code letter (`a`–`z`).
    public static func isCangjieLetter(_ ch: Character) -> Bool {
        guard let ascii = ch.asciiValue else { return false }
        return ascii >= 97 && ascii <= 122 // 'a'...'z'
    }
}

/// Windows Traditional Chinese full-width punctuation mapping.
public enum WindowsPunctuation {
    /// Direct punctuation keys when in Chinese + Full-Width Punctuation mode.
    public static let directFullWidth: [String: String] = [
        ",": "，",
        ".": "。",
        ";": "；",
        ":": "：",
        "?": "？",
        "!": "！",
        "(": "（",
        ")": "）",
        "[": "「",
        "]": "」",
        "{": "『",
        "}": "』",
        "<": "《",
        ">": "》",
        "\\": "、",
        "~": "～",
        "`": "｀"
    ]

    /// Punctuation keys triggered with Ctrl+Alt or Ctrl+key (Windows ChangJie quick punctuation).
    public static let ctrlQuickPunctuation: [String: String] = [
        ",": "，",
        ".": "。",
        "'": "、",
        ";": "；",
        ":": "：",
        "?": "？",
        "!": "！",
        "[": "「",
        "]": "」",
        "\\": "、"
    ]

    /// Convert half-width ASCII printable characters (0x21...0x7E) to full-width forms.
    public static func toFullWidthCharacter(_ str: String) -> String {
        if str == " " { return "\u{3000}" }
        var out = ""
        for scalar in str.unicodeScalars {
            if scalar.value >= 0x21 && scalar.value <= 0x7E {
                if let fw = UnicodeScalar(scalar.value + 0xFEE0) {
                    out.unicodeScalars.append(fw)
                    continue
                }
            }
            out.unicodeScalars.append(scalar)
        }
        return out
    }
}
