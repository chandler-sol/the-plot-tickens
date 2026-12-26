import Foundation

/// AM/PM certainty of a quotation's time phrase.
enum Meridiem: Int, Codable, Hashable, Sendable {
    case ambiguous = 0, am = 1, pm = 2
}

/// Content flags assigned by the data pipeline (same bit order as the web app).
enum ContentFlag: String, CaseIterable, Codable, Hashable, Sendable {
    case slur, profanity, sexual, violence, drugs

    var displayName: String {
        switch self {
        case .slur: return "Racial and ethnic slurs"
        case .profanity: return "Profanity and oaths"
        case .sexual: return "Sexual or suggestive content"
        case .violence: return "Violence and death"
        case .drugs: return "Drugs and intoxicants"
        }
    }

    static func from(bits: Int) -> [ContentFlag] {
        allCases.enumerated().compactMap { index, flag in bits & (1 << index) != 0 ? flag : nil }
    }
}

/// A quotation for one minute of the day.
struct Quote: Hashable, Codable, Sendable, Identifiable {
    let id: String
    let minute: Int
    let text: String
    /// UTF-16 offsets of the time phrase within `text` (as produced by the JS pipeline).
    let phraseStart: Int
    let phraseEnd: Int
    let meridiem: Meridiem
    let approximate: Bool
    let flags: [ContentFlag]
    let title: String
    let author: String
    let year: Int?
    let translator: String?
    let part: String?
    let sourceURL: String?

    /// Unique across minutes (the same passage can appear at 3:02 and 15:02).
    var listID: String { "\(id)@\(minute)" }

    /// The text split around the highlighted phrase. Falls back to no highlight if offsets are invalid.
    var segments: (before: String, phrase: String, after: String) {
        let ns = text as NSString
        guard phraseStart >= 0, phraseEnd > phraseStart, phraseEnd <= ns.length else { return (text, "", "") }
        return (
            ns.substring(to: phraseStart),
            ns.substring(with: NSRange(location: phraseStart, length: phraseEnd - phraseStart)),
            ns.substring(from: phraseEnd)
        )
    }

    var phrase: String { segments.phrase }

    var displayTitle: String {
        if let part, !part.isEmpty, part != title { return "\(part), \(title)" }
        return title
    }

    var shareText: String {
        var meta: [String] = []
        if let year { meta.append(String(year)) }
        if let translator { meta.append("trans. \(translator)") }
        let tail = meta.isEmpty ? "" : " (\(meta.joined(separator: ", ")))"
        return "\(text)\n\n— \(author), \(displayTitle)\(tail)"
    }
}

// MARK: - Bundled database format (see pipeline/build.ts)

/// [id, text, phraseStart, phraseEnd, workIndex, meridiem, flagBits, approximate]
struct QuoteRow: Decodable, Sendable {
    let id: String
    let text: String
    let phraseStart: Int
    let phraseEnd: Int
    let work: Int
    let meridiem: Int
    let flagBits: Int
    let approximate: Int

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        id = try c.decode(String.self)
        text = try c.decode(String.self)
        phraseStart = try c.decode(Int.self)
        phraseEnd = try c.decode(Int.self)
        work = try c.decode(Int.self)
        meridiem = try c.decode(Int.self)
        flagBits = try c.decode(Int.self)
        approximate = try c.decode(Int.self)
    }
}

/// [title, author, year, translator, part, sourceIndex, url]
struct WorkRow: Decodable, Sendable {
    let title: String
    let author: String
    let year: Int?
    let translator: String?
    let part: String?
    let source: Int
    let url: String?

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        title = try c.decode(String.self)
        author = try c.decode(String.self)
        year = try c.decodeIfPresent(Int.self)
        translator = try c.decodeIfPresent(String.self)
        part = try c.decodeIfPresent(String.self)
        source = try c.decode(Int.self)
        url = try c.decodeIfPresent(String.self)
    }
}

struct SourceInfo: Decodable, Sendable, Hashable {
    let key: String
    let name: String
    let url: String
    let license: String
    let attribution: String
}

struct DatasetMeta: Decodable, Sendable {
    let version: String
    let totalEntries: Int
    let uniqueQuotes: Int
    let counts: [Int]
    let works: [WorkRow]
    let sources: [SourceInfo]
    let shardFiles: [String]?
}

struct Shard: Decodable, Sendable {
    let hour: Int
    let minutes: [String: [QuoteRow]]
}

extension Quote {
    init(row: QuoteRow, minute: Int, meta: DatasetMeta) {
        let work = meta.works.indices.contains(row.work) ? meta.works[row.work] : nil
        self.init(
            id: row.id,
            minute: minute,
            text: row.text,
            phraseStart: row.phraseStart,
            phraseEnd: row.phraseEnd,
            meridiem: Meridiem(rawValue: row.meridiem) ?? .ambiguous,
            approximate: row.approximate == 1,
            flags: ContentFlag.from(bits: row.flagBits),
            title: work?.title ?? "Unknown",
            author: work?.author ?? "Unknown",
            year: work?.year,
            translator: work?.translator,
            part: work?.part,
            sourceURL: work?.url
        )
    }
}
