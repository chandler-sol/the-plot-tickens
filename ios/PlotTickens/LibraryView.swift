import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss

    enum Section: String, CaseIterable, Identifiable {
        case favorites = "Favourites", recent = "Recent", search = "Search", time = "By time", authors = "Authors"
        var id: String { rawValue }
    }

    @State private var section: Section = .favorites
    @State private var all: [Quote] = []
    @State private var loadingAll = false
    @State private var query = ""
    @State private var previewTime = Date()
    @State private var sharing: Quote?

    private var hour12: Bool { settings.value.hour12 }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $section) {
                    ForEach(Section.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.bottom, 8)

                content
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if section == .favorites && !library.favorites.isEmpty {
                    ToolbarItem(placement: .topBarLeading) {
                        ShareLink(item: library.exportFavoritesMarkdown(hour12: hour12)) {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .sheet(item: $sharing) { q in
                ShareSheet(quote: q, palette: ThemeID.paper.palette(dark: false), typography: settings.value.typography, hour12: hour12)
            }
        }
        .onChange(of: section) { _, s in
            if s == .search || s == .time || s == .authors { loadAll() }
        }
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .favorites:
            if library.favorites.isEmpty {
                empty("No favourites yet. Tap the clock, then the heart, to keep a quotation.")
            } else {
                quoteList(library.favorites.map(\.quote))
            }
        case .recent:
            if library.history.isEmpty {
                empty("Quotations you have seen will appear here.")
            } else {
                quoteList(library.history.map(\.quote))
            }
        case .search:
            VStack(spacing: 0) {
                TextField("Words, authors, titles…", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .padding(.horizontal)
                if loadingAll { ProgressView().padding() }
                quoteList(searchResults, limit: 200)
            }
        case .time:
            VStack(spacing: 0) {
                DatePicker("Preview a time", selection: $previewTime, displayedComponents: .hourAndMinute)
                    .padding(.horizontal)
                if loadingAll { ProgressView().padding() }
                let m = Clock.minuteOfDay(previewTime)
                let list = all.filter { $0.minute == m }
                if !loadingAll && list.isEmpty {
                    empty("No quotation has been found for \(Clock.format(minute: m, hour12: hour12)) yet.")
                } else {
                    quoteList(list)
                }
            }
        case .authors:
            if loadingAll {
                ProgressView().frame(maxHeight: .infinity)
            } else {
                List(authors, id: \.name) { a in
                    NavigationLink {
                        quoteList(all.filter { $0.author == a.name }, limit: 400)
                            .navigationTitle(a.name)
                    } label: {
                        HStack {
                            Text(a.name)
                            Spacer()
                            Text("\(a.count)").foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var searchResults: [Quote] {
        let terms = query.lowercased().split(separator: " ").map(String.init)
        guard query.count >= 2 else { return [] }
        return all.filter { q in
            let hay = "\(q.text) \(q.author) \(q.title)".lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
    }

    private var authors: [(name: String, count: Int)] {
        Dictionary(grouping: all, by: \.author).map { ($0.key, $0.value.count) }.sorted { $0.name < $1.name }
    }

    private func loadAll() {
        guard all.isEmpty, !loadingAll else { return }
        loadingAll = true
        Task.detached(priority: .userInitiated) {
            let quotes = QuoteLibrary.shared.allQuotes()
            await MainActor.run {
                all = quotes
                loadingAll = false
            }
        }
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(40)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func quoteList(_ quotes: [Quote], limit: Int = 500) -> some View {
        List(Array(quotes.prefix(limit)), id: \.listID) { q in
            QuoteRowView(quote: q, hour12: hour12, typography: settings.value.typography)
                .swipeActions(edge: .trailing) {
                    Button { library.toggleFavorite(q) } label: {
                        Label(library.isFavorite(q) ? "Unfavourite" : "Favourite", systemImage: library.isFavorite(q) ? "heart.slash" : "heart")
                    }
                    .tint(.pink)
                    Button { sharing = q } label: { Label("Share", systemImage: "square.and.arrow.up") }
                        .tint(.blue)
                }
                .contextMenu {
                    Button { library.toggleFavorite(q) } label: {
                        Label(library.isFavorite(q) ? "Remove from favourites" : "Add to favourites", systemImage: "heart")
                    }
                    Button { sharing = q } label: { Label("Share…", systemImage: "square.and.arrow.up") }
                    Button { UIPasteboard.general.string = q.shareText } label: { Label("Copy", systemImage: "doc.on.doc") }
                }
        }
        .listStyle(.plain)
    }
}

struct QuoteRowView: View {
    let quote: Quote
    let hour12: Bool
    let typography: QuoteTypography

    var body: some View {
        let s = quote.segments
        VStack(alignment: .leading, spacing: 6) {
            Text(Clock.format(minute: quote.minute, hour12: hour12) + (quote.meridiem == .ambiguous ? " · either half of the day" : ""))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            (Text(s.before) + Text(s.phrase).bold() + Text(s.after))
                .font(typography.font.font(.regular, size: 18))
            Text("— \(quote.author), ").font(.footnote) + Text(quote.displayTitle).font(.footnote).italic()
        }
        .padding(.vertical, 6)
    }
}
