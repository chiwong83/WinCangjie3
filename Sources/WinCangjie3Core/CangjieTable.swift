import Foundation

/// A single Cangjie 3 candidate entry.
public struct CangjieCandidate: Equatable {
    public let character: String
    public let code: String
    public let tier: Int
    public let frequency: Int

    public init(character: String, code: String, tier: Int, frequency: Int = 0) {
        self.character = character
        self.code = code
        self.tier = tier
        self.frequency = frequency
    }

    public var displayCode: String {
        CangjieKeyMap.displayRadicals(for: code)
    }
}

/// Fast in-memory Microsoft Windows Cangjie 3rd Generation dictionary.
public final class CangjieTable {
    /// Exact code -> entries in deterministic Classic Big5 order.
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

    /// Parse TSV content (`code\tchar\ttier[\tfreq]`).
    public func load(tsvContent: String) {
        var map: [String: [CangjieCandidate]] = [:]
        var rev: [String: [String]] = [:]
        map.reserveCapacity(24000)
        rev.reserveCapacity(75000)

        var count = 0
        tsvContent.enumerateLines { line, _ in
            guard !line.isEmpty, !line.hasPrefix("#") else { return }
            let parts = line.split(separator: "\t", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 2 else { return }

            let code = String(parts[0])
            let char = String(parts[1])
            let tier = parts.count >= 3 ? (Int(parts[2]) ?? 0) : 0
            let freq = parts.count >= 4 ? (Int(parts[3]) ?? 0) : 0

            let candidate = CangjieCandidate(character: char, code: code, tier: tier, frequency: freq)
            map[code, default: []].append(candidate)
            rev[char, default: []].append(code)
            count += 1
        }

        self.exactMap = map
        self.sortedCodes = map.keys.sorted()
        self.reverseMap = rev
        self.totalEntries = count
    }

    /// Exact lookup for a Cangjie 3 code filtered by `maxTier`, sorted by Windows 11 frequency
    /// or Classic Big5 order, with optional Windows 11-style dynamic user frequency promotion.
    public func lookup(
        code: String,
        maxTier: Int,
        sortOrder: CandidateSortOrder = .win11Frequency,
        userFrequency: UserFrequencyStore? = nil
    ) -> [CangjieCandidate] {
        let lower = code.lowercased()
        guard let entries = exactMap[lower] else { return [] }
        let filtered = entries.filter { $0.tier <= maxTier }
        guard filtered.count > 1 else { return filtered }

        // Preserve original Big5 index for deterministic tie-breaking
        let indexed = filtered.enumerated().map { ($0.offset, $0.element) }
        let sorted = indexed.sorted { lhs, rhs in
            let (li, a) = lhs
            let (ri, b) = rhs

            // 1. Dynamic user frequency learning (Windows 11 style)
            if let uf = userFrequency {
                let ua = uf.entry(for: lower, character: a.character)
                let ub = uf.entry(for: lower, character: b.character)
                let ca = ua?.count ?? 0
                let cb = ub?.count ?? 0
                if ca != cb {
                    return ca > cb
                }
                let sa = ua?.lastUsedSeq ?? 0
                let sb = ub?.lastUsedSeq ?? 0
                if sa != sb {
                    return sa > sb
                }
            }

            // 2. Character set tier (Big5 tier 0 before HKSCS tier 1 before Extended tier 2)
            if a.tier != b.tier {
                return a.tier < b.tier
            }

            // 3. Base sort order: Win 11 corpus frequency vs Classic Big5 fixed order
            if sortOrder == .win11Frequency && a.frequency != b.frequency {
                return a.frequency > b.frequency
            }

            return li < ri
        }
        return sorted.map(\.1)
    }

    /// Wildcard lookup supporting Windows ChangJie `*` (0+ radicals) and `z` (single radical wildcard,
    /// except when code starts with `zx` which is Windows full-width punctuation).
    public func lookupWildcard(
        pattern: String,
        maxTier: Int,
        sortOrder: CandidateSortOrder = .win11Frequency,
        limit: Int = 180
    ) -> [CangjieCandidate] {
        let lower = pattern.lowercased()
        guard !lower.isEmpty else { return [] }

        let isPunctPrefix = lower.hasPrefix("zx")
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

        var results: [CangjieCandidate] = []
        var seenChars: Set<String> = []
        results.reserveCapacity(min(limit, 64))

        for var bucket in tierBuckets {
            if sortOrder == .win11Frequency && !isPunctPrefix {
                bucket.sort { lhs, rhs in
                    if lhs.frequency != rhs.frequency {
                        return lhs.frequency > rhs.frequency
                    }
                    return lhs.code < rhs.code
                }
            }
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
