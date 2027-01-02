import Foundation

/// Fast in-memory associated phrase table (關聯字詞庫) for post-commit word prediction.
public final class PhraseTable {
    /// Leading character -> ordered list of associated suffixes (e.g. "香" -> ["港", "港人", "蕉", ...]).
    private var map: [String: [String]] = [:]

    public private(set) var totalPrefixes: Int = 0
    public private(set) var totalPhrases: Int = 0

    public init() {}

    /// Load `phrases.tsv` from disk.
    public func load(from url: URL) throws {
        let content = try String(contentsOf: url, encoding: .utf8)
        load(tsvContent: content)
    }

    /// Parse TSV content (`prefix\tsuffix1,suffix2,...`).
    public func load(tsvContent: String) {
        var newMap: [String: [String]] = [:]
        newMap.reserveCapacity(6500)
        var phraseCount = 0

        tsvContent.enumerateLines { line, _ in
            guard !line.isEmpty, !line.hasPrefix("#") else { return }
            let parts = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { return }

            let prefix = String(parts[0])
            let suffixes = parts[1].split(separator: ",").map(String.init).filter { !$0.isEmpty }
            guard !prefix.isEmpty, !suffixes.isEmpty else { return }

            newMap[prefix] = suffixes
            phraseCount += suffixes.count
        }

        self.map = newMap
        self.totalPrefixes = newMap.count
        self.totalPhrases = phraseCount
    }

    /// Look up associated word suffixes following the last character of `text`.
    public func lookup(after text: String) -> [String] {
        guard let lastChar = text.last else { return [] }
        return map[String(lastChar)] ?? []
    }
}
