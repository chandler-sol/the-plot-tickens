import Foundation

/// Which quotations the reader wants to see.
struct ReadingPreferences: Codable, Equatable, Sendable {
    var familyFriendly = false
    var hiddenFlags: Set<ContentFlag> = [.slur]
    var allowAmbiguous = true
    var allowApproximate = true
    var includeTranslations = true
    var maxLength: Int? = nil

    var excludedFlags: Set<ContentFlag> { familyFriendly ? Set(ContentFlag.allCases) : hiddenFlags }
}

enum Selection {
    static func filter(_ quotes: [Quote], prefs: ReadingPreferences, minute: Int) -> [Quote] {
        let excluded = prefs.excludedFlags
        let isPM = minute >= 720
        return quotes.filter { q in
            if q.flags.contains(where: { excluded.contains($0) }) { return false }
            if !prefs.allowApproximate && q.approximate { return false }
            if !prefs.includeTranslations && q.translator != nil { return false }
            if let max = prefs.maxLength, q.text.count > max { return false }
            if q.meridiem == .am && isPM { return false }
            if q.meridiem == .pm && !isPM { return false }
            if !prefs.allowAmbiguous && q.meridiem == .ambiguous { return false }
            return true
        }
    }

    /// A stable 64-bit FNV-1a hash (Swift's `hashValue` changes between launches).
    static func stableHash(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for b in s.utf8 {
            h ^= UInt64(b)
            h = h &* 0x100000001b3
        }
        return h
    }

    /// Deterministic choice for widgets: the same minute on the same day always shows the same quotation,
    /// preferring ones short enough for the widget's size.
    static func widgetPick(_ candidates: [Quote], minute: Int, day: Int, maxLength: Int) -> Quote? {
        guard !candidates.isEmpty else { return nil }
        let fitting = candidates.filter { $0.text.count <= maxLength }
        let pool = (fitting.isEmpty ? [candidates.min { $0.text.count < $1.text.count }!] : fitting)
            .sorted { $0.id < $1.id }
        let seed = stableHash("\(day)-\(minute)")
        return pool[Int(seed % UInt64(pool.count))]
    }
}

/// Per-minute "shuffle bag": nothing repeats until every eligible quotation for that minute has been shown.
struct Rotation: Codable, Equatable, Sendable {
    var seen: [String: [String]] = [:]
    var last: [String: String] = [:]

    mutating func pick<R: RandomNumberGenerator>(from candidates: [Quote], minute: Int, avoiding current: String? = nil,
                                                 using rng: inout R) -> Quote? {
        guard !candidates.isEmpty else { return nil }
        let key = String(minute)
        if candidates.count == 1 {
            record(candidates[0].id, key: key)
            return candidates[0]
        }
        let ids = Set(candidates.map(\.id))
        var seenNow = (seen[key] ?? []).filter { ids.contains($0) }
        var pool = candidates.filter { !seenNow.contains($0.id) }
        if pool.isEmpty {
            seenNow = []
            let avoid = current ?? last[key]
            pool = candidates.filter { $0.id != avoid }
        }
        if let current {
            let withoutCurrent = pool.filter { $0.id != current }
            if !withoutCurrent.isEmpty { pool = withoutCurrent }
        }
        let choice = pool.randomElement(using: &rng)!
        seen[key] = seenNow
        record(choice.id, key: key)
        return choice
    }

    mutating func pick(from candidates: [Quote], minute: Int, avoiding current: String? = nil) -> Quote? {
        var g = SystemRandomNumberGenerator()
        return pick(from: candidates, minute: minute, avoiding: current, using: &g)
    }

    private mutating func record(_ id: String, key: String) {
        var list = seen[key] ?? []
        if !list.contains(id) { list.append(id) }
        if list.count > 400 { list.removeFirst(list.count - 400) }
        seen[key] = list
        last[key] = id
    }
}
