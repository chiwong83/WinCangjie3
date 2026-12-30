import Foundation

/// Character set filter tiers matching Microsoft Windows Cangjie 3 usage in HK/TW.
public enum CharacterSetMode: Int, CaseIterable {
    /// Tier 0 only: Pure Microsoft Windows Big5 Cangjie 3 + zx punctuation.
    /// Single-candidate Big5 codes commit immediately without extra HKSCS collisions.
    case classicBig5 = 0

    /// Tier 0 + 1 (Default): Big5 + HKSCS Hong Kong Supplementary Characters
    /// (includes 嘅, 喺, 啲, 咗, 㗎, 嘢, 哋, 嚟, 啱, 攰, 瞓, 冚, etc. with Big5 ordered first).
    case big5AndHKSCS = 1

    /// Tier 0 + 1 + 2: Full Unicode CJK Cangjie 3 table (~74,700 entries).
    case extendedUnicode = 2

    public var displayName: String {
        switch self {
        case .classicBig5:
            return "純微軟 Big5 經典字集"
        case .big5AndHKSCS:
            return "繁體 Big5 + 香港常用字 (預設)"
        case .extendedUnicode:
            return "大字集 (Big5 + 香港字 + 擴展漢字)"
        }
    }
}

public enum InputMode: Int {
    case chinese = 0
    case english = 1

    public var shortBadge: String {
        switch self {
        case .chinese: return "倉3"
        case .english: return "英"
        }
    }

    public var hudLabel: String {
        switch self {
        case .chinese: return "中（倉頡三代）"
        case .english: return "英（直接輸入）"
        }
    }
}

public enum PunctuationMode: Int {
    case fullWidth = 0
    case halfWidth = 1

    public var displayName: String {
        switch self {
        case .fullWidth: return "全形標點（，。；：）"
        case .halfWidth: return "半形標點（, . ; :）"
        }
    }
}

public enum CandidateOrientation: Int {
    case horizontal = 0
    case vertical = 1
}

public enum SpaceCandidateBehavior: Int {
    /// Classic Microsoft Windows ChangJie: Space flips to next page (or commits if only 1 page).
    case nextPage = 0
    /// Space immediately commits the highlighted candidate.
    case commitSelected = 1
}

/// Persistent user preferences backed by UserDefaults.
public final class WinCangjiePreferences {
    public static let shared = WinCangjiePreferences()

    private let defaults: UserDefaults

    private enum Keys {
        static let characterSetMode = "WinCangjie3.characterSetMode"
        static let punctuationMode = "WinCangjie3.punctuationMode"
        static let shiftToggleEnglish = "WinCangjie3.shiftToggleEnglish"
        static let spaceCandidateBehavior = "WinCangjie3.spaceCandidateBehavior"
        static let autoClearOnInvalidCode = "WinCangjie3.autoClearOnInvalidCode"
        static let enableWildcard = "WinCangjie3.enableWildcard"
        static let showCodeHint = "WinCangjie3.showCodeHint"
        static let candidateOrientation = "WinCangjie3.candidateOrientation"
        static let candidatePageSize = "WinCangjie3.candidatePageSize"
        static let fullWidthAlphanumeric = "WinCangjie3.fullWidthAlphanumeric"
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        registerDefaults()
    }

    private func registerDefaults() {
        defaults.register(defaults: [
            Keys.characterSetMode: CharacterSetMode.big5AndHKSCS.rawValue,
            Keys.punctuationMode: PunctuationMode.fullWidth.rawValue,
            Keys.shiftToggleEnglish: true,
            Keys.spaceCandidateBehavior: SpaceCandidateBehavior.nextPage.rawValue,
            Keys.autoClearOnInvalidCode: true,
            Keys.enableWildcard: true,
            Keys.showCodeHint: true,
            Keys.candidateOrientation: CandidateOrientation.horizontal.rawValue,
            Keys.candidatePageSize: 9,
            Keys.fullWidthAlphanumeric: false
        ])
    }

    public var characterSetMode: CharacterSetMode {
        get { CharacterSetMode(rawValue: defaults.integer(forKey: Keys.characterSetMode)) ?? .big5AndHKSCS }
        set { defaults.set(newValue.rawValue, forKey: Keys.characterSetMode) }
    }

    public var punctuationMode: PunctuationMode {
        get { PunctuationMode(rawValue: defaults.integer(forKey: Keys.punctuationMode)) ?? .fullWidth }
        set { defaults.set(newValue.rawValue, forKey: Keys.punctuationMode) }
    }

    public var shiftToggleEnglish: Bool {
        get { defaults.bool(forKey: Keys.shiftToggleEnglish) }
        set { defaults.set(newValue, forKey: Keys.shiftToggleEnglish) }
    }

    public var spaceCandidateBehavior: SpaceCandidateBehavior {
        get { SpaceCandidateBehavior(rawValue: defaults.integer(forKey: Keys.spaceCandidateBehavior)) ?? .nextPage }
        set { defaults.set(newValue.rawValue, forKey: Keys.spaceCandidateBehavior) }
    }

    public var autoClearOnInvalidCode: Bool {
        get { defaults.bool(forKey: Keys.autoClearOnInvalidCode) }
        set { defaults.set(newValue, forKey: Keys.autoClearOnInvalidCode) }
    }

    public var enableWildcard: Bool {
        get { defaults.bool(forKey: Keys.enableWildcard) }
        set { defaults.set(newValue, forKey: Keys.enableWildcard) }
    }

    public var showCodeHint: Bool {
        get { defaults.bool(forKey: Keys.showCodeHint) }
        set { defaults.set(newValue, forKey: Keys.showCodeHint) }
    }

    public var candidateOrientation: CandidateOrientation {
        get { CandidateOrientation(rawValue: defaults.integer(forKey: Keys.candidateOrientation)) ?? .horizontal }
        set { defaults.set(newValue.rawValue, forKey: Keys.candidateOrientation) }
    }

    public var candidatePageSize: Int {
        get {
            let val = defaults.integer(forKey: Keys.candidatePageSize)
            return (val >= 5 && val <= 9) ? val : 9
        }
        set {
            defaults.set(min(max(newValue, 5), 9), forKey: Keys.candidatePageSize)
        }
    }

    public var fullWidthAlphanumeric: Bool {
        get { defaults.bool(forKey: Keys.fullWidthAlphanumeric) }
        set { defaults.set(newValue, forKey: Keys.fullWidthAlphanumeric) }
    }
}
