import Foundation

/// Read-only access to the bundled quotation database (`data/meta.json` + 24 hourly shards).
/// Only the shards that are needed are decoded; a small cache keeps memory low (important in the widget).
final class QuoteLibrary: @unchecked Sendable {
    static let shared = QuoteLibrary(bundle: .main)

    enum LibraryError: Error { case missingData(String) }

    private let dataURL: URL?
    private let lock = NSLock()
    private var cachedMeta: DatasetMeta?
    private var shardCache: [Int: Shard] = [:]
    private var shardOrder: [Int] = []
    private let maxShards: Int

    init(bundle: Bundle, maxShards: Int = 3) {
        self.dataURL = bundle.resourceURL?.appendingPathComponent("data", isDirectory: true)
        self.maxShards = maxShards
    }

    func meta() throws -> DatasetMeta {
        lock.lock(); defer { lock.unlock() }
        if let cachedMeta { return cachedMeta }
        let m: DatasetMeta = try decode("meta.json")
        cachedMeta = m
        return m
    }

    private func decode<T: Decodable>(_ relativePath: String) throws -> T {
        guard let url = dataURL?.appendingPathComponent(relativePath),
              let data = try? Data(contentsOf: url) else {
            throw LibraryError.missingData(relativePath)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private func shard(hour: Int, meta: DatasetMeta) throws -> Shard {
        lock.lock()
        if let s = shardCache[hour] {
            shardOrder.removeAll { $0 == hour }
            shardOrder.append(hour)
            lock.unlock()
            return s
        }
        lock.unlock()
        let name = meta.shardFiles?[safe: hour] ?? String(format: "q/%02d.json", hour)
        let s: Shard = try decode(name)
        lock.lock()
        shardCache[hour] = s
        shardOrder.append(hour)
        while shardOrder.count > maxShards {
            let oldest = shardOrder.removeFirst()
            shardCache[oldest] = nil
        }
        lock.unlock()
        return s
    }

    /// Every quotation for one minute of the day (0–1439), unfiltered.
    func quotes(forMinute minute: Int) -> [Quote] {
        let m = ((minute % 1440) + 1440) % 1440
        guard let meta = try? meta(), let shard = try? shard(hour: m / 60, meta: meta) else { return [] }
        return (shard.minutes[String(m)] ?? []).map { Quote(row: $0, minute: m, meta: meta) }
    }

    /// The whole library (used by search and browsing). Decodes all shards without caching them.
    func allQuotes() -> [Quote] {
        guard let meta = try? meta() else { return [] }
        var out: [Quote] = []
        out.reserveCapacity(meta.totalEntries)
        for hour in 0..<24 {
            let name = meta.shardFiles?[safe: hour] ?? String(format: "q/%02d.json", hour)
            guard let shard: Shard = try? decode(name) else { continue }
            for (key, rows) in shard.minutes {
                guard let minute = Int(key) else { continue }
                out.append(contentsOf: rows.map { Quote(row: $0, minute: minute, meta: meta) })
            }
        }
        return out.sorted { $0.minute == $1.minute ? $0.id < $1.id : $0.minute < $1.minute }
    }

    func count(forMinute minute: Int) -> Int {
        guard let meta = try? meta(), meta.counts.indices.contains(minute) else { return 0 }
        return meta.counts[minute]
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
