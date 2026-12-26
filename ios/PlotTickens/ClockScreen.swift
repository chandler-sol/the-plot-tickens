import SwiftUI

struct ClockScreen: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var clock: ClockModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    @State private var controlsVisible = false
    @State private var hideTask: Task<Void, Never>?
    @State private var showLibrary = false
    @State private var showSettings = false
    @State private var sharing: Quote?

    private var s: AppSettings { settings.value }
    private var palette: Palette { s.theme.palette(dark: colorScheme == .dark) }

    private static let shifts: [CGSize] = [
        .zero, CGSize(width: 4, height: 2), CGSize(width: -3, height: 5), CGSize(width: -6, height: -1),
        CGSize(width: 3, height: -4), CGSize(width: 6, height: 4), CGSize(width: -4, height: -5), CGSize(width: 1, height: 6),
    ]

    var body: some View {
        ZStack {
            palette.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                if s.showClock {
                    TimeHeader(now: clock.now, settings: s, palette: palette)
                        .padding(.top, 8)
                }
                stage
                    .padding(.vertical, 12)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .offset(s.burnInShift ? Self.shifts[(clock.minute / 3) % Self.shifts.count] : .zero)
            .contentShape(Rectangle())
            .onTapGesture { toggleControls() }

            if s.nightDim > 0 {
                Color.black.opacity(s.nightDim).ignoresSafeArea().allowsHitTesting(false)
            }

            if controlsVisible {
                ControlsOverlay(
                    quote: clock.quote,
                    isFavorite: clock.quote.map(library.isFavorite) ?? false,
                    position: clock.position,
                    total: clock.total,
                    canGoBack: clock.canGoBack,
                    canGoForward: clock.canGoForward,
                    palette: palette,
                    onPrevious: { clock.previous(); keepControls() },
                    onNext: { clock.next(); keepControls() },
                    onFavorite: { if let q = clock.quote { library.toggleFavorite(q) }; keepControls() },
                    onShare: { sharing = clock.quote },
                    onLibrary: { showLibrary = true },
                    onSettings: { showSettings = true }
                )
                .transition(.opacity)
            }
        }
        .preferredColorScheme(s.theme == .system ? nil : (palette.isDark ? .dark : .light))
        .statusBarHidden(s.hideStatusBar)
        .persistentSystemOverlays(s.hideStatusBar ? .hidden : .automatic)
        .animation(.easeInOut(duration: 0.25), value: controlsVisible)
        .sheet(isPresented: $showLibrary) {
            LibraryView().environmentObject(settings).environmentObject(library)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView().environmentObject(settings).environmentObject(library).environmentObject(clock)
        }
        .sheet(item: $sharing) { q in
            ShareSheet(quote: q, palette: palette, typography: s.typography, hour12: s.hour12)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { clock.resync() }
            applyIdleTimer(phase: phase)
        }
        .onChange(of: s.keepAwake) { _, _ in applyIdleTimer(phase: scenePhase) }
        .onChange(of: s.reading) { _, prefs in clock.update(preferences: prefs) }
        .onAppear { applyIdleTimer(phase: scenePhase) }
    }

    @ViewBuilder private var stage: some View {
        if let q = clock.quote {
            FittedQuoteView(quote: q, typography: s.typography, palette: palette, scale: s.textScale)
                .id(q.listID)
                .transition(.opacity)
        } else if clock.loaded {
            FallbackTimeView(
                minute: clock.minute,
                note: clock.unfilteredTotal > 0
                    ? "No quotation for this minute matches your reading preferences."
                    : "No literary quotation has been found for this minute — yet.",
                typography: s.typography,
                palette: palette
            )
        } else {
            Color.clear
        }
    }

    private func applyIdleTimer(phase: ScenePhase) {
        UIApplication.shared.isIdleTimerDisabled = s.keepAwake && phase == .active
    }

    private func toggleControls() {
        if controlsVisible {
            controlsVisible = false
            hideTask?.cancel()
        } else {
            controlsVisible = true
            keepControls()
        }
    }

    private func keepControls() {
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if !Task.isCancelled { controlsVisible = false }
        }
    }
}

struct TimeHeader: View {
    let now: Date
    let settings: AppSettings
    let palette: Palette

    var body: some View {
        VStack(spacing: 2) {
            if settings.showSeconds {
                TimelineView(.periodic(from: Clock.startOfMinute(now), by: 1)) { context in
                    label(context.date)
                }
            } else {
                label(now)
            }
            if settings.showDate {
                Text(now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(settings.typography.font.font(.italic, size: 15))
                    .foregroundColor(palette.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func label(_ date: Date) -> some View {
        Text(Clock.format(date, hour12: settings.hour12, seconds: settings.showSeconds))
            .font(settings.typography.font.font(.regular, size: 18))
            .tracking(1.5)
            .monospacedDigit()
            .foregroundColor(palette.muted)
    }
}

struct ControlsOverlay: View {
    let quote: Quote?
    let isFavorite: Bool
    let position: Int
    let total: Int
    let canGoBack: Bool
    let canGoForward: Bool
    let palette: Palette
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onFavorite: () -> Void
    let onShare: () -> Void
    let onLibrary: () -> Void
    let onSettings: () -> Void

    var body: some View {
        VStack {
            HStack {
                pill { Button(action: onLibrary) { Label("Library", systemImage: "books.vertical") } }
                Spacer()
                pill { Button(action: onSettings) { Image(systemName: "gearshape").accessibilityLabel("Settings") } }
            }
            Spacer()
            HStack(spacing: 14) {
                pill {
                    HStack(spacing: 18) {
                        Button(action: onPrevious) { Image(systemName: "chevron.left") }
                            .disabled(!canGoBack)
                            .accessibilityLabel("Previous quotation")
                        Text(total > 0 ? "\(min(position, total)) / \(total)" : "0")
                            .font(.footnote.monospacedDigit())
                            .foregroundColor(palette.muted)
                        Button(action: onNext) { Image(systemName: "chevron.right") }
                            .disabled(!canGoForward)
                            .accessibilityLabel("Next quotation")
                    }
                }
                pill {
                    Button(action: onFavorite) { Image(systemName: isFavorite ? "heart.fill" : "heart") }
                        .disabled(quote == nil)
                        .accessibilityLabel(isFavorite ? "Remove from favourites" : "Add to favourites")
                }
                pill {
                    Button(action: onShare) { Image(systemName: "square.and.arrow.up") }
                        .disabled(quote == nil)
                        .accessibilityLabel("Share")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .font(.system(size: 17))
        .tint(palette.text)
        .foregroundColor(palette.text)
    }

    private func pill<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(.ultraThinMaterial, in: Capsule())
    }
}
