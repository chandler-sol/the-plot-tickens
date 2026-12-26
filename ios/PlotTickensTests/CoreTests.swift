import XCTest
import SwiftUI

final class CoreTests: XCTestCase {
    private lazy var library = QuoteLibrary(bundle: Bundle(for: CoreTests.self))

    // MARK: Bundled database

    func testMetadataLoadsAndCoversTheDay() throws {
        let meta = try library.meta()
        XCTAssertEqual(meta.counts.count, 1440)
        XCTAssertGreaterThan(meta.uniqueQuotes, 10_000)
        XCTAssertEqual(meta.shardFiles?.count, 24)
        XCTAssertGreaterThan(meta.counts.filter { $0 > 0 }.count, 1200)
    }

    func testEveryQuotationMatchesItsMinuteAndHighlight() throws {
        let meta = try library.meta()
        for minute in stride(from: 0, to: 1440, by: 7) {
            let quotes = library.quotes(forMinute: minute)
            XCTAssertEqual(quotes.count, meta.counts[minute], "count mismatch at \(minute)")
            for q in quotes {
                XCTAssertEqual(q.minute, minute)
                XCTAssertFalse(q.phrase.isEmpty, "empty highlight for \(q.id)")
                XCTAssertTrue(q.text.contains(q.phrase))
                if q.meridiem == .am { XCTAssertLessThan(minute, 720) }
                if q.meridiem == .pm { XCTAssertGreaterThanOrEqual(minute, 720) }
            }
        }
    }

    func testCanonicalExampleAtTwoMinutesPastThree() {
        let quotes = library.quotes(forMinute: 15 * 60 + 2)
        XCTAssertTrue(quotes.contains { $0.author == "Amelia E. Barr" && $0.phrase == "two minutes past three" })
    }

    func testHighlightUsesUTF16Offsets() {
        let q = Quote(id: "x", minute: 0, text: "“Café” — it was midnight.", phraseStart: 16, phraseEnd: 24,
                      meridiem: .am, approximate: false, flags: [], title: "T", author: "A", year: nil,
                      translator: nil, part: nil, sourceURL: nil)
        XCTAssertEqual(q.phrase, "midnight")
        XCTAssertEqual(q.segments.before, "“Café” — it was ")
    }

    // MARK: Time

    func testMinuteOfDayAcrossDaylightSaving() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let beforeSpring = Date(timeIntervalSince1970: 1_772_953_140) // 2026-03-08 06:59 UTC = 01:59 EST
        XCTAssertEqual(Clock.minuteOfDay(beforeSpring, calendar: cal), 119)
        XCTAssertEqual(Clock.minuteOfDay(beforeSpring.addingTimeInterval(60), calendar: cal), 180)
        let beforeFall = Date(timeIntervalSince1970: 1_793_512_740) // 2026-11-01 05:59 UTC = 01:59 EDT
        XCTAssertEqual(Clock.minuteOfDay(beforeFall, calendar: cal), 119)
        XCTAssertEqual(Clock.minuteOfDay(beforeFall.addingTimeInterval(60), calendar: cal), 60)
    }

    func testNextMinuteBoundary() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let d = Date(timeIntervalSince1970: 1_000_000_042.5)
        let next = Clock.nextMinute(after: d, calendar: cal)
        XCTAssertEqual(next.timeIntervalSince1970.truncatingRemainder(dividingBy: 60), 0)
        XCTAssertEqual(next.timeIntervalSince(d), 37.5, accuracy: 0.001)
    }

    func testFormattingAndWords() {
        XCTAssertEqual(Clock.format(minute: 5, hour12: true), "12:05 AM")
        XCTAssertEqual(Clock.format(minute: 725, hour12: true), "12:05 PM")
        XCTAssertEqual(Clock.format(minute: 905, hour12: false), "15:05")
        XCTAssertEqual(Clock.timeInWords(0), "midnight")
        XCTAssertEqual(Clock.timeInWords(720), "noon")
        XCTAssertEqual(Clock.timeInWords(15 * 60 + 2), "two minutes past three in the afternoon")
        XCTAssertEqual(Clock.timeInWords(16 * 60 + 37), "twenty-three minutes to five in the afternoon")
        XCTAssertEqual(Clock.timeInWords(23 * 60 + 45), "a quarter to midnight")
    }

    // MARK: Selection

    private func q(_ id: String, _ minute: Int = 600, flags: [ContentFlag] = [], meridiem: Meridiem = .ambiguous,
                   text: String = "It was ten o’clock.") -> Quote {
        Quote(id: id, minute: minute, text: text, phraseStart: 7, phraseEnd: 18, meridiem: meridiem, approximate: false,
              flags: flags, title: "T", author: "A", year: nil, translator: nil, part: nil, sourceURL: nil)
    }

    func testRotationShowsEveryQuotationBeforeRepeating() {
        let cands = (0..<6).map { q("q\($0)") }
        var rotation = Rotation()
        var seen: [String] = []
        for _ in 0..<6 { seen.append(rotation.pick(from: cands, minute: 600)!.id) }
        XCTAssertEqual(Set(seen).count, 6)
        let next = rotation.pick(from: cands, minute: 600)!
        XCTAssertNotEqual(next.id, seen.last)
    }

    func testRotationWithSingleQuotation() {
        var rotation = Rotation()
        for _ in 0..<3 { XCTAssertEqual(rotation.pick(from: [q("only")], minute: 1)?.id, "only") }
        XCTAssertNil(rotation.pick(from: [], minute: 1))
    }

    func testFilters() {
        let cands = [q("plain"), q("slur", flags: [.slur]), q("violent", flags: [.violence]), q("am", meridiem: .am), q("pm", meridiem: .pm)]
        var prefs = ReadingPreferences()
        XCTAssertEqual(Selection.filter(cands, prefs: prefs, minute: 900).map(\.id), ["plain", "violent", "pm"])
        prefs.familyFriendly = true
        XCTAssertEqual(Selection.filter(cands, prefs: prefs, minute: 900).map(\.id), ["plain", "pm"])
        prefs = ReadingPreferences()
        prefs.allowAmbiguous = false
        XCTAssertEqual(Selection.filter(cands, prefs: prefs, minute: 300).map(\.id), ["am"])
    }

    func testWidgetPickIsStableAndPrefersShortQuotations() {
        let long = String(repeating: "word ", count: 80)
        let cands = [q("a"), q("b"), q("c", text: long)]
        let first = Selection.widgetPick(cands, minute: 600, day: 9000, maxLength: 100)
        XCTAssertEqual(first, Selection.widgetPick(cands, minute: 600, day: 9000, maxLength: 100))
        XCTAssertNotEqual(first?.id, "c")
        XCTAssertEqual(Selection.widgetPick([q("c", text: long)], minute: 1, day: 1, maxLength: 10)?.id, "c")
    }

    // MARK: Typography

    func testFittedSizeShrinksForLongerQuotations() {
        let t = QuoteTypography()
        let box = CGSize(width: 340, height: 520)
        let short = q("s", text: "It was ten o’clock.")
        let long = q("l", text: String(repeating: "A long sentence goes on and on. ", count: 14) + "It was ten o’clock.")
        let shortSize = t.fittedSize(for: short, in: box)
        let longSize = t.fittedSize(for: long, in: box)
        XCTAssertGreaterThan(shortSize, longSize)
        XCTAssertLessThanOrEqual(t.height(of: long, size: longSize, width: box.width - 6), box.height)
        XCTAssertGreaterThanOrEqual(longSize, 10)
    }

    func testBundledFontRegisters() {
        FontRegistry.ensureRegistered()
        XCTAssertNotNil(UIFont(name: "EBGaramond-Regular", size: 12))
        XCTAssertNotNil(UIFont(name: "EBGaramond-Bold", size: 12))
    }
}

/// Renders widget-sized previews to PNG files so CI can publish them for visual review.
final class PreviewRenderingTests: XCTestCase {
    @MainActor
    func testRenderWidgetPreviews() throws {
        let library = QuoteLibrary(bundle: Bundle(for: PreviewRenderingTests.self))
        // CI passes TEST_RUNNER_PREVIEW_DIR (seen here as PREVIEW_DIR) so the PNGs land on the build machine.
        let dir = ProcessInfo.processInfo.environment["PREVIEW_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("previews", isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let sizes: [(String, CGSize, Int, CGFloat, Bool)] = [
            ("small", CGSize(width: 170, height: 170), 130, 22, false),
            ("medium", CGSize(width: 364, height: 170), 230, 30, true),
            ("large", CGSize(width: 364, height: 382), 480, 30, true),
        ]
        let themes: [ThemeID] = [.paper, .midnight]
        for minute in [15 * 60 + 2, 9 * 60 + 41, 23 * 60 + 58] {
            let candidates = Selection.filter(library.quotes(forMinute: minute), prefs: ReadingPreferences(), minute: minute)
            for (name, size, maxLen, maxSize, attribution) in sizes {
                guard let q = Selection.widgetPick(candidates, minute: minute, day: 1, maxLength: maxLen) else { continue }
                for theme in themes {
                    let palette = theme.palette(dark: false)
                    var t = QuoteTypography(); t.showAttribution = attribution
                    let view = VStack(spacing: 6) {
                        Text(Clock.format(minute: minute, hour12: true))
                            .font(FontChoice.ebGaramond.font(.regular, size: 12)).foregroundColor(palette.muted)
                        FittedQuoteView(quote: q, typography: t, palette: palette, maxSize: maxSize, minSize: 8)
                    }
                    .padding(16)
                    .frame(width: size.width, height: size.height)
                    .background(palette.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    let r = ImageRenderer(content: view)
                    r.scale = 3
                    let png = try XCTUnwrap(r.uiImage?.pngData())
                    try png.write(to: dir.appendingPathComponent("widget-\(name)-\(theme.rawValue)-\(minute).png"))
                }
            }
        }
        print("PREVIEW_DIR=\(dir.path)")
    }
}
