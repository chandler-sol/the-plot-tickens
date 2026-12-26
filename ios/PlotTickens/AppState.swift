import SwiftUI
import Combine
import WidgetKit

// MARK: - Settings

struct AppSettings: Codable, Equatable {
    var theme: ThemeID = .system
    var typography = QuoteTypography()
    var textScale: Double = 1
    var showClock = true
    var showSeconds = false
    var showDate = false
    var hour12 = true
    var keepAwake = true
    var hideStatusBar = true
    var nightDim: Double = 0 // 0 = off; otherwise opacity of the dimming veil
    var burnInShift = false
    var reading = ReadingPreferences()

    init() {}

    // Tolerant decoding: new fields fall back to defaults instead of wiping saved settings.
    init(from decoder: Decoder) throws {
        let d = AppSettings()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = (try? c.decode(ThemeID.self, forKey: .theme)) ?? d.theme
        typography = (try? c.decode(QuoteTypography.self, forKey: .typography)) ?? d.typography
        textScale = (try? c.decode(Double.self, forKey: .textScale)) ?? d.textScale
        showClock = (try? c.decode(Bool.self, forKey: .showClock)) ?? d.showClock
        showSeconds = (try? c.decode(Bool.self, forKey: .showSeconds)) ?? d.showSeconds
        showDate = (try? c.decode(Bool.self, forKey: .showDate)) ?? d.showDate
        hour12 = (try? c.decode(Bool.self, forKey: .hour12)) ?? d.hour12
        keepAwake = (try? c.decode(Bool.self, forKey: .keepAwake)) ?? d.keepAwake
        hideStatusBar = (try? c.decode(Bool.self, forKey: .hideStatusBar)) ?? d.hideStatusBar
        nightDim = (try? c.decode(Double.self, forKey: .nightDim)) ?? d.nightDim
        burnInShift = (try? c.decode(Bool.self, forKey: .burnInShift)) ?? d.burnInShift
        reading = (try? c.decode(ReadingPreferences.self, forKey: .reading)) ?? d.reading
    }
}

extension QuoteTypography: Codable {
    enum CodingKeys: String, CodingKey { case font, medium, highlight, alignment, showAttribution }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        font = (try? c.decode(FontChoice.self, forKey: .font)) ?? .ebGaramond
        medium = (try? c.decode(Bool.self, forKey: .medium)) ?? false
        highlight = (try? c.decode(HighlightStyle.self, forKey: .highlight)) ?? .bold
        alignment = (try? c.decode(QuoteAlignment.self, forKey: .alignment)) ?? .leading
        showAttribution = (try? c.decode(Bool.self, forKey: .showAttribution)) ?? true
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(font, forKey: .font)
        try c.encode(medium, forKey: .medium)
        try c.encode(highlight, forKey: .highlight)
        try c.encode(alignment, forKey: .alignment)
        try c.encode(showAttribution, forKey: .showAttribution)
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    private static let key = "settings.v1"
    @Published var value: AppSettings {
        didSet {
            guard value != oldValue else { return }
            if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: Self.key) }
        }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let s = try? JSONDecoder().decode(AppSettings.self, from: data) {
            value = s
        } else {
            value = AppSettings()
        }
    }

    func reset() { value = AppSettings() }
}

// MARK: - Favourites and history (JSON files in Application Support)

struct SavedQuote: Codable, Identifiable, Hashable {
    var id: String { quote.listID + "|\(date.timeIntervalSince1970)" }
    let quote: Quote
    let date: Date
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var favorites: [SavedQuote] = []
    @Published private(set) var history: [SavedQuote] = []
    private let folder: URL
    static let historyLimit = 300

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        folder = base.appendingPathComponent("PlotTickens", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        favorites = load("favorites.json")
        history = load("history.json")
    }

    private func load(_ name: String) -> [SavedQuote] {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)) else { return [] }
        return (try? JSONDecoder().decode([SavedQuote].self, from: data)) ?? []
    }

    private func save(_ items: [SavedQuote], _ name: String) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: folder.appendingPathComponent(name), options: .atomic)
    }

    func isFavorite(_ q: Quote) -> Bool { favorites.contains { $0.quote.id == q.id } }

    func toggleFavorite(_ q: Quote) {
        if isFavorite(q) {
            favorites.removeAll { $0.quote.id == q.id }
        } else {
            favorites.insert(SavedQuote(quote: q, date: Date()), at: 0)
        }
        save(favorites, "favorites.json")
    }

    func recordShown(_ q: Quote) {
        if history.first?.quote.listID == q.listID { return }
        history.insert(SavedQuote(quote: q, date: Date()), at: 0)
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
        save(history, "history.json")
    }

    func clearHistory() {
        history = []
        save(history, "history.json")
    }

    func exportFavoritesMarkdown(hour12: Bool) -> String {
        "# Favourite quotations\n\n" + favorites.map { f in
            let q = f.quote
            return "## \(Clock.format(minute: q.minute, hour12: hour12))\n\n> \(q.text.replacingOccurrences(of: "\n", with: "\n> "))\n>\n> — \(q.author), *\(q.displayTitle)*\n"
        }.joined(separator: "\n")
    }
}

// MARK: - The clock

/// Tracks the current minute (exactly on minute boundaries, resynchronised on resume, time-zone and DST changes)
/// and chooses the quotation to show.
@MainActor
final class ClockModel: ObservableObject {
    @Published private(set) var now = Date()
    @Published private(set) var minute = Clock.minuteOfDay(Date())
    @Published private(set) var quote: Quote?
    @Published private(set) var total = 0
    @Published private(set) var unfilteredTotal = 0
    @Published private(set) var position = 0
    @Published private(set) var loaded = false

    private let library: QuoteLibrary
    private var all: [Quote] = []
    private var candidates: [Quote] = []
    private var trail: [Quote] = []
    private var rotation: Rotation
    private var timer: Timer?
    private var dayKey = ""
    private var zoneKey = ""
    private var observers: [NSObjectProtocol] = []
    private var preferences = ReadingPreferences()
    var onShown: (@MainActor (Quote) -> Void)?

    private static let rotationKey = "rotation.v1"

    init(library: QuoteLibrary = .shared) {
        self.library = library
        if let data = UserDefaults.standard.data(forKey: Self.rotationKey),
           let r = try? JSONDecoder().decode(Rotation.self, from: data) {
            rotation = r
        } else {
            rotation = Rotation()
        }
        let center = NotificationCenter.default
        for name in [UIApplication.significantTimeChangeNotification, .NSSystemTimeZoneDidChange,
                     UIApplication.willEnterForegroundNotification, UIApplication.didBecomeActiveNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.resync() }
            })
        }
    }

    func start(preferences: ReadingPreferences) {
        self.preferences = preferences
        resync(force: true)
    }

    /// Re-read the clock now and re-arm the timer for the next minute boundary.
    func resync(force: Bool = false) {
        timer?.invalidate()
        var date = Date()
        var m = Clock.minuteOfDay(date)
        // Launch argument `-PTFixedMinute 905` freezes the clock at a minute (screenshots and previews).
        if let raw = UserDefaults.standard.string(forKey: "PTFixedMinute"), let fixed = Int(raw), (0..<1440).contains(fixed) {
            m = fixed
            date = Calendar.current.date(bySettingHour: fixed / 60, minute: fixed % 60, second: 0, of: date) ?? date
        }
        let day = String(Clock.dayNumber(date))
        let zone = "\(TimeZone.current.identifier)|\(TimeZone.current.secondsFromGMT(for: date))"
        now = date
        if force || m != minute || day != dayKey || zone != zoneKey || !loaded {
            minute = m
            dayKey = day
            zoneKey = zone
            load()
        }
        let next = Clock.nextMinute(after: date).addingTimeInterval(0.02)
        let t = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.resync() }
        }
        t.tolerance = 0.05
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func update(preferences: ReadingPreferences) {
        guard preferences != self.preferences else { return }
        self.preferences = preferences
        applyFilters(keepCurrent: true)
    }

    private func load() {
        all = library.quotes(forMinute: minute)
        trail = []
        position = 0
        applyFilters(keepCurrent: false)
        loaded = true
    }

    private func applyFilters(keepCurrent: Bool) {
        candidates = Selection.filter(all, prefs: preferences, minute: minute)
        unfilteredTotal = all.count
        total = candidates.count
        if keepCurrent, let q = quote, q.minute == minute, candidates.contains(where: { $0.id == q.id }) { return }
        trail = []
        position = 0
        if candidates.isEmpty {
            quote = nil
            return
        }
        advance()
    }

    private func advance() {
        let current = trail.indices.contains(position - 1) ? trail[position - 1] : nil
        guard let q = rotation.pick(from: candidates, minute: minute, avoiding: current?.id) else { return }
        trail = Array(trail.prefix(position))
        trail.append(q)
        position = trail.count
        quote = q
        if let data = try? JSONEncoder().encode(rotation) { UserDefaults.standard.set(data, forKey: Self.rotationKey) }
        onShown?(q)
    }

    var canGoBack: Bool { position > 1 }
    var canGoForward: Bool { total > 1 }

    func next() {
        guard !candidates.isEmpty else { return }
        if position < trail.count {
            position += 1
            quote = trail[position - 1]
        } else if candidates.count > 1 {
            advance()
        }
    }

    func previous() {
        guard position > 1 else { return }
        position -= 1
        quote = trail[position - 1]
    }

    func forgetRotation() {
        rotation = Rotation()
        UserDefaults.standard.removeObject(forKey: Self.rotationKey)
    }
}
