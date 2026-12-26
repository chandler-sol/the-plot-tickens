import SwiftUI

/// The quotation typeset as a 4:5 card, rendered to an image on device for sharing.
struct ShareCard: View {
    let quote: Quote
    let palette: Palette
    let typography: QuoteTypography
    let hour12: Bool

    var body: some View {
        VStack(spacing: 0) {
            Text(Clock.format(minute: quote.minute, hour12: hour12))
                .font(typography.font.font(.regular, size: 30))
                .tracking(2)
                .foregroundColor(palette.muted)
                .padding(.top, 70)
            FittedQuoteView(quote: quote, typography: { var t = typography; t.showAttribution = true; return t }(),
                            palette: palette, maxSize: 72, minSize: 22)
                .padding(.horizontal, 100)
                .padding(.vertical, 60)
            Text("The Plot Tickens")
                .font(typography.font.font(.regular, size: 24))
                .foregroundColor(palette.muted.opacity(0.8))
                .padding(.bottom, 50)
        }
        .frame(width: 1080, height: 1350)
        .background(palette.bg)
    }
}

struct ShareSheet: View {
    let quote: Quote
    let palette: Palette
    let typography: QuoteTypography
    let hour12: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var image: Image?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let image {
                    image
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary))
                        .accessibilityLabel("Preview of the quotation image")
                } else {
                    ProgressView().frame(maxHeight: .infinity)
                }
                HStack(spacing: 12) {
                    if let image {
                        ShareLink(item: image, preview: SharePreview("Quotation for \(Clock.format(minute: quote.minute, hour12: hour12))", image: image)) {
                            Label("Share image", systemImage: "photo")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    ShareLink(item: quote.shareText) {
                        Label("Share text", systemImage: "text.quote")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                .controlSize(.large)
            }
            .padding()
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
        .task { render() }
    }

    @MainActor private func render() {
        let renderer = ImageRenderer(content: ShareCard(quote: quote, palette: palette, typography: typography, hour12: hour12))
        renderer.scale = 1
        if let ui = renderer.uiImage { image = Image(uiImage: ui) }
    }
}
