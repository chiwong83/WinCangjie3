import Foundation

/// Persists per-code character selection history for Windows 11-style
/// dynamic candidate frequency adjustment (動態調整常用字排序).
public final class UserFrequencyStore {
    public struct Entry: Codable, Equatable {
        public var count: Int
        public var lastUsedSeq: Int

        public init(count: Int, lastUsedSeq: Int) {
            self.count = count
            self.lastUsedSeq = lastUsedSeq
        }
    }

    private struct StoragePayload: Codable {
        var sequence: Int
        var records: [String: [String: Entry]]
    }

    public static let shared = UserFrequencyStore()

    private let storageURL: URL?
    private let lock = NSLock()
    private let saveQueue = DispatchQueue(label: "com.wincangjie3.userfreq.save", qos: .utility)

    private var sequence: Int = 0
    /// Mapping: code -> (character -> Entry)
    private var records: [String: [String: Entry]] = [:]

    public init(storageURL: URL? = UserFrequencyStore.defaultStorageURL()) {
        self.storageURL = storageURL
        loadFromDisk()
    }

    public static func defaultStorageURL() -> URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return appSupport
            .appendingPathComponent("WinCangjie3", isDirectory: true)
            .appendingPathComponent("user_freq.json")
    }

    /// Record a user selection from a multi-candidate list.
    public func recordSelection(code: String, character: String) {
        let lower = code.lowercased()
        guard !lower.isEmpty, !character.isEmpty else { return }

        lock.lock()
        sequence += 1
        var perCode = records[lower] ?? [:]
        var entry = perCode[character] ?? Entry(count: 0, lastUsedSeq: 0)
        entry.count += 1
        entry.lastUsedSeq = sequence
        perCode[character] = entry
        records[lower] = perCode
        let snapshot = StoragePayload(sequence: sequence, records: records)
        lock.unlock()

        persistAsync(snapshot)
    }

    /// Retrieve the learned entry for `(code, character)`, if any.
    public func entry(for code: String, character: String) -> Entry? {
        lock.lock()
        defer { lock.unlock() }
        return records[code.lowercased()]?[character]
    }

    /// Clear all learned frequency records.
    public func reset() {
        lock.lock()
        sequence = 0
        records = [:]
        let snapshot = StoragePayload(sequence: 0, records: [:])
        lock.unlock()

        persistAsync(snapshot)
    }

    public var learnedCodeCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return records.count
    }

    private func loadFromDisk() {
        guard let url = storageURL, FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let payload = try JSONDecoder().decode(StoragePayload.self, from: data)
            lock.lock()
            self.sequence = payload.sequence
            self.records = payload.records
            lock.unlock()
        } catch {
            // Ignore corrupted cache file gracefully
        }
    }

    private func persistAsync(_ payload: StoragePayload) {
        guard let url = storageURL else { return }
        saveQueue.async {
            do {
                let dir = url.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let data = try JSONEncoder().encode(payload)
                try data.write(to: url, options: .atomic)
            } catch {
                // Best-effort persistence
            }
        }
    }
}
