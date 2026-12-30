import Foundation

/// A single Cangjie 3 candidate entry.
public struct CangjieCandidate: Equatable {
    public let character: String
    public let code: String
    public let tier: Int

    public init(character: String, code: String, tier: Int) {
        self.character = character
        self.code = code
        self.tier = tier
    }

    public var displayCode: String {
        CangjieKeyMap.displayRadicals(for: code)
    }
}

/// Fast in-memory Microsoft Windows Cangjie 3rd Generation dictionary.
public final class CangjieTable {
    /// Exact code -> ordered candidates (tier 0 first, preserving Windows Big5 order).
    private var exactMap: [String: [CangjieCandidate]] = [:]

    /// All unique codes sorted lexicographically for wildcard queries.
    private var sortedCodes: [String] = []

    /// Reverse lookup: character -> Cangjie 3 codes.
    private var reverseMap: [String: [String]] = [:]

    public private(set) var totalEntries: Int = 0

    public init() {}

    /// Load `cangjie3.tsv` from disk.
    public func load(from url: URL) throws {
        let content = try String(contentsOf: url, encoding: .utf8)
        load(tsvContent: content)
    }

    /// Parse TSV content (`code\tchar\ttier`).
    public func load(tsvContent: String) {
        var map: [String: [CangjieCandidate]] = [:]
        var rev: [String: [String]] = [:]
        map.reserveCapacity(24000)
        rev.reserveCapacity(75000)

        var count = 0
        tsvContent.enumerateLines { line, _ in
            guard !line.isEmpty, !line.hasPrefix("#") else { return }
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count >= 2 else { return }

            let code = String(parts[0])
            let char = String(parts[1])
            let tier = parts.count >= 3 ? (Int(parts[2]) ?? 0) : 0

            let candidate = CangjieCandidate(character: char, code: code, tier: tier)
            map[code, default: []].append(candidate)
            rev[char, default: []].append(code)
            count += 1
        }

        self.exactMap = map
        self.sortedCodes = map.keys.sorted()
        self.reverseMap = rev
        self.totalEntries = count
    }

    /// Exact lookup for a Cangjie 3 code filtered by `maxTier`.
    public func lookup(code: String, maxTier: Int) -> [CangjieCandidate] {
        guard let entries = exactMap[code.lowercased()] else { return [] }
        return entries.filter { $0.tier <= maxTier }
    }

    /// Wildcard lookup supporting Windows ChangJie `*` (0+ radicals) and `z` (single radical wildcard,
    /// except when code starts with `zx` which is Windows full-width punctuation).
    public func lookupWildcard(pattern: String, maxTier: Int, limit: Int = 180) -> [CangjieCandidate] {
        let lower = pattern.lowercased()
        guard !lower.isEmpty else { return [] }

        // Special case: Windows zx punctuation prefix (e.g., "zx*" or exact "zxab")
        let isPunctPrefix = lower.hasPrefix("zx")

        var results: [CangjieCandidate] = []
        var seenChars: Set<String> = []
        results.reserveCapacity(min(limit, 64))

        // Collect matching entries grouped by tier so Big5 always appears before HKSCS/Extended.
        var tierBuckets: [[CangjieCandidate]] = [[], [], []]

        let patChars = Array(lower)
        for code in sortedCodes {
            if !isPunctPrefix && code.hasPrefix("zx") {
                continue
            }
            if matchesWildcard(code: code, pattern: patChars, treatZAsSingleWildcard: !isPunctPrefix) {
                if let entries = exactMap[code] {
                    for entry in entries where entry.tier <= maxTier {
                        let bucketIndex = min(max(entry.tier, 0), 2)
                        tierBuckets[bucketIndex].append(entry)
                    }
                }
            }
        }

        for bucket in tierBuckets {
            for candidate in bucket {
                if seenChars.insert(candidate.character).inserted {
                    results.append(candidate)
                    if results.count >= limit {
                        return results
                    }
                }
            }
        }
        return results
    }

    /// Reverse lookup: returns Cangjie 3 codes for a Chinese character.
    public func codes(for character: String) -> [String] {
        reverseMap[character] ?? []
    }

    /// Standard glob matching where `*` matches 0+ characters and optionally `z` matches 1 character.
    private func matchesWildcard(code: String, pattern: [Character], treatZAsSingleWildcard: Bool) -> Bool {
        let text = Array(code)
        var ti = 0
        var pi = 0
        var starIdx: Int? = nil
        var matchIdx = 0

        while ti < text.count {
            if pi < pattern.count && (pattern[pi] == text[ti] || (treatZAsSingleWildcard && pattern[pi] == "z")) {
                ti += 1
                pi += 1
            } else if pi < pattern.count && pattern[pi] == "*" {
                starIdx = pi
                matchIdx = ti
                pi += 1
            } else if let s = starIdx {
                pi = s + 1
                matchIdx += 1
                ti = matchIdx
            } else {
                return false
            }
        }

        while pi < pattern.count && pattern[pi] == "*" {
            pi += 1
        }
        return pi == pattern.count
    }
}
