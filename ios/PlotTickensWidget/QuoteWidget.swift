import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Configuration (long-press the widget → Edit Widget)

enum WidgetThemeOption: String, AppEnum {
    case system, paper, eink, parchment, sepia, midnight, oled

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Theme" }
    static var caseDisplayRepresentations: [WidgetThemeOption: DisplayRepresentation] {
        [.system: "System", .paper: "Paper", .eink: "E-Ink", .parchment: "Parchment",
         .sepia: "Sepia", .midnight: "Midnight", .oled: "OLED"]
    }

    var theme: ThemeID { ThemeID(rawValue: rawValue) ?? .system }
}

struct QuoteWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Literary clock" }
    static var description: IntentDescription { IntentDescription("Choose how the quotation looks.") }

    @Parameter(title: "Theme", default: .system)
    var theme: WidgetThemeOption

    @Parameter(title: "Show author", default: true)
    var showAuthor: Bool

    @Parameter(title: "Show time", default: true)
    var showTime: Bool

    @Parameter(title: "Family-friendly", default: false)
    var familyFriendly: Bool

    init() {}
}

// MARK: - Timeline

struct QuoteEntry: TimelineEntry {
    let date: Date
    let minute: Int
    let quote: Quote?
    let configuration: QuoteWidgetIntent
}

struct QuoteProvider: AppIntentTimelineProvider {
    /// How many minutes of entries to hand WidgetKit at once. iOS shows each entry at its date and asks
    /// for a new timeline when they run out, which stays well within the daily refresh budget.
    static let horizon = 90

    func placeholder(in context: Context) -> QuoteEntry {
        let now = Date()
        return QuoteEntry(date: now, minute: Clock.minuteOfDay(now), quote: Self.sample, configuration: QuoteWidgetIntent())
    }

    func snapshot(for configuration: QuoteWidgetIntent, in context: Context) async -> QuoteEntry {
        let now = Date()
        let minute = Clock.minuteOfDay(now)
        let quote = Self.pick(minute: minute, date: now, family: context.family, configuration: configuration) ?? Self.sample
        return QuoteEntry(date: now, minute: minute, quote: quote, configuration: configuration)
    }

    func timeline(for configuration: QuoteWidgetIntent, in context: Context) async -> Timeline<QuoteEntry> {
        FontRegistry.ensureRegistered()
        let start = Clock.startOfMinute(Date())
        var entries: [QuoteEntry] = []
        entries.reserveCapacity(Self.horizon)
        for offset in 0..<Self.horizon {
            guard let date = Calendar.current.date(byAdding: .minute, value: offset, to: start) else { continue }
            let minute = Clock.minuteOfDay(date)
            let quote = Self.pick(minute: minute, date: date, family: context.family, configuration: configuration)
            entries.append(QuoteEntry(date: date, minute: minute, quote: quote, configuration: configuration))
        }
        return Timeline(entries: entries, policy: .atEnd)
    }

    static func maxLength(for family: WidgetFamily) -> Int {
        switch family {
        case .systemSmall: return 130
        case .systemMedium: return 230
        case .systemLarge: return 480
        case .systemExtraLarge: return 600
        case .accessoryRectangular: return 90
        default: return 120
        }
    }

    static func pick(minute: Int, date: Date, family: WidgetFamily, configuration: QuoteWidgetIntent) -> Quote? {
        var prefs = ReadingPreferences()
        prefs.familyFriendly = configuration.familyFriendly
        let candidates = Selection.filter(QuoteLibrary.shared.quotes(forMinute: minute), prefs: prefs, minute: minute)
        return Selection.widgetPick(candidates, minute: minute, day: Clock.dayNumber(date), maxLength: maxLength(for: family))
    }

    static let sample = Quote(
        id: "sample", minute: 15 * 60 + 2,
        text: "It was only two minutes past three, but I seemed to have lived hours in that two minutes.",
        phraseStart: 12, phraseEnd: 34, meridiem: .ambiguous, approximate: false, flags: [],
        title: "An Orkney Maid", author: "Amelia E. Barr", year: 1918, translator: nil, part: nil, sourceURL: nil)
}

// MARK: - Views

struct QuoteWidgetView: View {
    let entry: QuoteEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme

    private var palette: Palette { entry.configuration.theme.theme.palette(dark: colorScheme == .dark) }

    private var typography: QuoteTypography {
        var t = QuoteTypography()
        t.showAttribution = entry.configuration.showAuthor && family != .systemSmall
        return t
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: inline
            case .accessoryRectangular: rectangular
            default: home
            }
        }
        .containerBackground(for: .widget) {
            if family == .accessoryInline || family == .accessoryRectangular {
                Color.clear
            } else {
                palette.bg
            }
        }
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: 6) {
            if entry.configuration.showTime {
                Text(Clock.format(minute: entry.minute, hour12: true))
                    .font(FontChoice.ebGaramond.font(.regular, size: family == .systemSmall ? 11 : 12))
                    .tracking(1)
                    .monospacedDigit()
                    .foregroundColor(palette.muted)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            if let q = entry.quote {
                FittedQuoteView(quote: q, typography: typography, palette: palette,
                                maxSize: family == .systemSmall ? 22 : 30, minSize: 8)
                if family == .systemSmall && entry.configuration.showAuthor {
                    Text("— \(q.author)")
                        .font(FontChoice.ebGaramond.font(.regular, size: 10).smallCaps())
                        .foregroundColor(palette.muted)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            } else {
                FallbackTimeView(minute: entry.minute, note: "", typography: typography, palette: palette,
                                 size: family == .systemSmall ? 17 : 22)
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let q = entry.quote {
                let s = q.segments
                (Text(s.before) + Text(s.phrase).bold() + Text(s.after))
                    .font(.system(size: 13, design: .serif))
                    .minimumScaleFactor(0.6)
                    .lineLimit(3)
                if entry.configuration.showAuthor {
                    Text("— \(q.author)").font(.system(size: 10, design: .serif)).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Text(Clock.timeInWords(entry.minute).capitalizedFirst)
                    .font(.system(size: 14, design: .serif).italic())
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetAccentable()
    }

    @ViewBuilder private var inline: some View {
        if let q = entry.quote {
            Text("“\(q.phrase)” — \(q.author)")
        } else {
            Text(Clock.timeInWords(entry.minute).capitalizedFirst)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

struct QuoteWidget: Widget {
    let kind = "QuoteWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: QuoteWidgetIntent.self, provider: QuoteProvider()) { entry in
            QuoteWidgetView(entry: entry)
        }
        .configurationDisplayName("Literary Clock")
        .description("The time, told by a line from a book. Changes every minute.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge,
                            .accessoryRectangular, .accessoryInline])
    }
}

@main
struct PlotTickensWidgets: WidgetBundle {
    var body: some Widget {
        QuoteWidget()
    }
}
