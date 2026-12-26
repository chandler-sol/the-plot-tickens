import SwiftUI
import UIKit
import CoreText

// MARK: - Themes

enum ThemeID: String, CaseIterable, Codable, Identifiable, Sendable {
    case paper, eink, parchment, sepia, midnight, oled, system
    var id: String { rawValue }

    var name: String {
        switch self {
        case .paper: return "Paper"
        case .eink: return "E-Ink"
        case .parchment: return "Parchment"
        case .sepia: return "Sepia"
        case .midnight: return "Midnight"
        case .oled: return "OLED"
        case .system: return "System"
        }
    }

    func palette(dark: Bool) -> Palette {
        switch self {
        case .paper: return Palette(bg: 0xF4EFE6, text: 0x2B2926, muted: 0x7A746B, highlight: 0x141311, isDark: false)
        case .eink: return Palette(bg: 0xE4E4E1, text: 0x262626, muted: 0x6B6B69, highlight: 0x000000, isDark: false)
        case .parchment: return Palette(bg: 0xEBDFC4, text: 0x3B3226, muted: 0x7D6D55, highlight: 0x22190F, isDark: false)
        case .sepia: return Palette(bg: 0xF6ECD6, text: 0x5B4128, muted: 0x9A7F60, highlight: 0x3A2614, isDark: false)
        case .midnight: return Palette(bg: 0x0F1626, text: 0xE8DFCA, muted: 0x8F8A7C, highlight: 0xFFF6E0, isDark: true)
        case .oled: return Palette(bg: 0x000000, text: 0xCFCBC4, muted: 0x77736D, highlight: 0xF4F1EC, isDark: true)
        case .system: return dark ? ThemeID.oled.palette(dark: true) : ThemeID.paper.palette(dark: false)
        }
    }
}

struct Palette: Equatable, Sendable {
    let bg: Color
    let text: Color
    let muted: Color
    let highlight: Color
    let isDark: Bool

    /// Warm accent for the "highlight colour" phrase style.
    var accent: Color { isDark ? Color(hex: 0xD9B77E) : Color(hex: 0x8A5A2B) }

    init(bg: UInt32, text: UInt32, muted: UInt32, highlight: UInt32, isDark: Bool) {
        self.bg = Color(hex: bg)
        self.text = Color(hex: text)
        self.muted = Color(hex: muted)
        self.highlight = Color(hex: highlight)
        self.isDark = isDark
    }

    init(bg: Color, text: Color, muted: Color, highlight: Color, isDark: Bool) {
        self.bg = bg; self.text = text; self.muted = muted; self.highlight = highlight; self.isDark = isDark
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

// MARK: - Fonts

enum FontChoice: String, CaseIterable, Codable, Identifiable, Sendable {
    case ebGaramond, newYork, baskerville, georgia, palatino, charter, iowan
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ebGaramond: return "EB Garamond"
        case .newYork: return "New York"
        case .baskerville: return "Baskerville"
        case .georgia: return "Georgia"
        case .palatino: return "Palatino"
        case .charter: return "Charter"
        case .iowan: return "Iowan Old Style"
        }
    }

    private var names: (regular: String, medium: String, bold: String, italic: String)? {
        switch self {
        case .ebGaramond: return ("EBGaramond-Regular", "EBGaramond-Medium", "EBGaramond-Bold", "EBGaramond-Italic")
        case .baskerville: return ("Baskerville", "Baskerville-SemiBold", "Baskerville-Bold", "Baskerville-Italic")
        case .georgia: return ("Georgia", "Georgia", "Georgia-Bold", "Georgia-Italic")
        case .palatino: return ("Palatino-Roman", "Palatino-Roman", "Palatino-Bold", "Palatino-Italic")
        case .charter: return ("Charter-Roman", "Charter-Roman", "Charter-Bold", "Charter-Italic")
        case .iowan: return ("IowanOldStyle-Roman", "IowanOldStyle-Roman", "IowanOldStyle-Bold", "IowanOldStyle-Italic")
        case .newYork: return nil
        }
    }

    enum Face { case regular, medium, bold, italic }

    func uiFont(_ face: Face, size: CGFloat) -> UIFont {
        FontRegistry.ensureRegistered()
        if let names, let f = UIFont(name: {
            switch face {
            case .regular: return names.regular
            case .medium: return names.medium
            case .bold: return names.bold
            case .italic: return names.italic
            }
        }(), size: size) {
            return f
        }
        // System serif ("New York") or fallback
        let weight: UIFont.Weight = face == .bold ? .bold : face == .medium ? .medium : .regular
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        var descriptor = base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor
        if face == .italic, let italic = descriptor.withSymbolicTraits(.traitItalic) { descriptor = italic }
        return UIFont(descriptor: descriptor, size: size)
    }

    func font(_ face: Face, size: CGFloat) -> Font {
        Font(uiFont(face, size: size) as CTFont)
    }
}

enum FontRegistry {
    private static let once: Void = {
        let bundles = [Bundle.main] + Bundle.allBundles
        for bundle in bundles {
            for name in ["EBGaramond-Regular", "EBGaramond-Medium", "EBGaramond-Bold", "EBGaramond-Italic"] {
                if let url = bundle.url(forResource: name, withExtension: "ttf") {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                }
            }
        }
    }()

    static func ensureRegistered() { _ = once }
}

enum HighlightStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case bold, boldColor, underline
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .bold: return "Bold"
        case .boldColor: return "Bold, highlight colour"
        case .underline: return "Underlined"
        }
    }
}

enum QuoteAlignment: String, CaseIterable, Codable, Identifiable, Sendable {
    case leading, center
    var id: String { rawValue }
    var textAlignment: TextAlignment { self == .center ? .center : .leading }
    var nsAlignment: NSTextAlignment { self == .center ? .center : .natural }
    var frameAlignment: Alignment { self == .center ? .center : .leading }
}

/// Everything needed to typeset and fit a quotation.
struct QuoteTypography: Equatable, Sendable {
    var font: FontChoice = .ebGaramond
    var medium = false
    var highlight: HighlightStyle = .bold
    var alignment: QuoteAlignment = .leading
    var showAttribution = true

    static let lineSpacingRatio: CGFloat = 0.2

    static func attributionSize(for size: CGFloat) -> CGFloat { min(24, max(11, size * 0.46)) }

    /// Measures the quotation (and attribution) with UIKit text layout at `size`.
    func height(of quote: Quote, size: CGFloat, width: CGFloat) -> CGFloat {
        let para = NSMutableParagraphStyle()
        para.lineSpacing = size * Self.lineSpacingRatio
        para.alignment = alignment.nsAlignment
        let regular = font.uiFont(medium ? .medium : .regular, size: size)
        let bold = font.uiFont(.bold, size: size)
        let s = quote.segments
        let text = NSMutableAttributedString(string: s.before, attributes: [.font: regular, .paragraphStyle: para])
        text.append(NSAttributedString(string: s.phrase, attributes: [.font: bold, .paragraphStyle: para]))
        text.append(NSAttributedString(string: s.after, attributes: [.font: regular, .paragraphStyle: para]))
        var h = text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                  options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
        if showAttribution {
            let a = Self.attributionSize(for: size)
            let attrFont = font.uiFont(.regular, size: a)
            let italic = font.uiFont(.italic, size: a)
            let author = NSAttributedString(string: "— \(quote.author)", attributes: [.font: attrFont])
            let title = NSAttributedString(string: quote.displayTitle, attributes: [.font: italic])
            let box = CGSize(width: width, height: .greatestFiniteMagnitude)
            h += size * 0.8
            h += author.boundingRect(with: box, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
            h += title.boundingRect(with: box, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height + 2
        }
        return ceil(h)
    }

    /// Largest point size (between `minSize` and `maxSize`) at which the quotation fits `box`.
    func fittedSize(for quote: Quote, in box: CGSize, minSize: CGFloat = 10, maxSize: CGFloat = 64) -> CGFloat {
        guard box.width > 20, box.height > 20 else { return minSize }
        // SwiftUI and UIKit lay text out very slightly differently: keep a safety margin.
        let width = box.width - 6
        let limit = box.height * 0.94
        let hi = max(minSize, min(maxSize, box.width / 7.5, box.height / 3.2))
        if height(of: quote, size: hi, width: width) <= limit { return hi }
        var lo = minSize
        var top = hi
        for _ in 0..<14 where top - lo > 0.25 {
            let mid = (lo + top) / 2
            if height(of: quote, size: mid, width: width) <= limit { lo = mid } else { top = mid }
        }
        return floor(lo * 2) / 2
    }
}
