import SwiftUI

/// The quotation as SwiftUI `Text`, with the time phrase emphasised. Pure SwiftUI so it renders in widgets too.
struct HighlightedQuoteText: View {
    let quote: Quote
    let size: CGFloat
    let typography: QuoteTypography
    let palette: Palette

    var body: some View {
        let s = quote.segments
        let regular = typography.font.font(typography.medium ? .medium : .regular, size: size)
        let bold = typography.font.font(.bold, size: size)
        var phrase = Text(s.phrase).font(bold)
        switch typography.highlight {
        case .bold: phrase = phrase.foregroundColor(palette.highlight)
        case .boldColor: phrase = phrase.foregroundColor(palette.accent)
        case .underline: phrase = phrase.foregroundColor(palette.highlight).underline(true, color: palette.highlight)
        }
        return (Text(s.before).font(regular).foregroundColor(palette.text)
            + phrase
            + Text(s.after).font(regular).foregroundColor(palette.text))
            .lineSpacing(size * QuoteTypography.lineSpacingRatio)
            .multilineTextAlignment(typography.alignment.textAlignment)
    }
}

/// Author and title, right-aligned beneath the quotation.
struct AttributionView: View {
    let quote: Quote
    let size: CGFloat
    let typography: QuoteTypography
    let palette: Palette

    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text("— \(quote.author)")
                .font(typography.font.font(.regular, size: size).smallCaps())
            Text(quote.displayTitle)
                .font(typography.font.font(.italic, size: size))
        }
        .foregroundColor(palette.muted)
        .multilineTextAlignment(.trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }
}

/// A quotation fitted to the space it is given: the font size is the largest at which text and attribution fit.
struct FittedQuoteView: View {
    let quote: Quote
    let typography: QuoteTypography
    let palette: Palette
    var scale: CGFloat = 1
    var maxSize: CGFloat = 64
    var minSize: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let fitted = typography.fittedSize(for: quote, in: geo.size, minSize: minSize, maxSize: maxSize)
            let size = max(minSize, fitted * min(1, scale))
            VStack(alignment: .leading, spacing: size * 0.8) {
                HighlightedQuoteText(quote: quote, size: size, typography: typography, palette: palette)
                    .frame(maxWidth: .infinity, alignment: typography.alignment.frameAlignment)
                    .minimumScaleFactor(0.6)
                if typography.showAttribution {
                    AttributionView(quote: quote, size: QuoteTypography.attributionSize(for: size),
                                    typography: typography, palette: palette)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .center)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(quote.text) — \(quote.author), \(quote.displayTitle)")
    }
}

/// Shown when a minute has no eligible quotation: the time in words, never a borrowed quotation.
struct FallbackTimeView: View {
    let minute: Int
    let note: String
    let typography: QuoteTypography
    let palette: Palette
    var size: CGFloat = 30

    var body: some View {
        VStack(spacing: size * 0.6) {
            Text("It is \(Clock.timeInWords(minute)).")
                .font(typography.font.font(.italic, size: size))
                .foregroundColor(palette.text)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
            if !note.isEmpty {
                Text(note)
                    .font(typography.font.font(.regular, size: max(11, size * 0.42)))
                    .foregroundColor(palette.muted)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
