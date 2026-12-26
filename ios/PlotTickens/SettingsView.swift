import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var clock: ClockModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var confirmReset = false
    @State private var notice = ""

    private var meta: DatasetMeta? { try? QuoteLibrary.shared.meta() }

    var body: some View {
        NavigationStack {
            Form {
                Section("Theme") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(ThemeID.allCases) { theme in
                                ThemeSwatch(theme: theme, selected: settings.value.theme == theme, dark: colorScheme == .dark)
                                    .onTapGesture { settings.value.theme = theme }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Typography") {
                    Picker("Typeface", selection: $settings.value.typography.font) {
                        ForEach(FontChoice.allCases) { Text($0.displayName).tag($0) }
                    }
                    Toggle("Medium weight", isOn: $settings.value.typography.medium)
                    Picker("Time phrase", selection: $settings.value.typography.highlight) {
                        ForEach(HighlightStyle.allCases) { Text($0.displayName).tag($0) }
                    }
                    Picker("Alignment", selection: $settings.value.typography.alignment) {
                        Text("Left").tag(QuoteAlignment.leading)
                        Text("Centred").tag(QuoteAlignment.center)
                    }
                    VStack(alignment: .leading) {
                        Text("Text size \(Int(settings.value.textScale * 100))%")
                        Slider(value: $settings.value.textScale, in: 0.6...1, step: 0.05)
                    }
                    Toggle("Show author and title", isOn: $settings.value.typography.showAttribution)
                }

                Section("Clock") {
                    Toggle("Show numerical time", isOn: $settings.value.showClock)
                    Toggle("Show seconds", isOn: $settings.value.showSeconds)
                    Toggle("Show date", isOn: $settings.value.showDate)
                    Toggle("24-hour time", isOn: Binding(get: { !settings.value.hour12 }, set: { settings.value.hour12 = !$0 }))
                    Toggle("Hide status bar", isOn: $settings.value.hideStatusBar)
                }

                Section {
                    Toggle("Keep screen awake", isOn: $settings.value.keepAwake)
                    Toggle("Burn-in protection", isOn: $settings.value.burnInShift)
                    VStack(alignment: .leading) {
                        Text(settings.value.nightDim == 0 ? "Night dimming: off" : "Night dimming: \(Int(settings.value.nightDim * 100))%")
                        Slider(value: $settings.value.nightDim, in: 0...0.8, step: 0.05)
                    }
                } header: {
                    Text("Always-on display")
                } footer: {
                    Text("Keeps the screen on while the clock is open. Burn-in protection moves the text slightly every few minutes, for OLED screens.")
                }

                Section {
                    Toggle("Family-friendly", isOn: $settings.value.reading.familyFriendly)
                    if !settings.value.reading.familyFriendly {
                        ForEach(ContentFlag.allCases, id: \.self) { flag in
                            Toggle("Hide: \(flag.displayName)", isOn: Binding(
                                get: { settings.value.reading.hiddenFlags.contains(flag) },
                                set: { on in
                                    if on { settings.value.reading.hiddenFlags.insert(flag) }
                                    else { settings.value.reading.hiddenFlags.remove(flag) }
                                }))
                        }
                    }
                    Toggle("Allow times without AM/PM", isOn: $settings.value.reading.allowAmbiguous)
                    Toggle("Allow approximate times", isOn: $settings.value.reading.allowApproximate)
                    Toggle("Include translations", isOn: $settings.value.reading.includeTranslations)
                } header: {
                    Text("Reading preferences")
                } footer: {
                    Text("Flags come from automated word lists, so they are cautious rather than perfect.")
                }

                Section("History") {
                    Button("Clear history") { library.clearHistory(); notice = "History cleared." }
                    Button("Forget which quotations I’ve seen") { clock.forgetRotation(); notice = "Rotation memory cleared." }
                    Button("Reset all settings", role: .destructive) { confirmReset = true }
                    if !notice.isEmpty { Text(notice).foregroundStyle(.secondary) }
                }

                Section {
                    if let meta {
                        let covered = meta.counts.filter { $0 > 0 }.count
                        LabeledContent("Quotations", value: meta.uniqueQuotes.formatted())
                        LabeledContent("Minutes covered", value: "\(covered) of 1,440")
                        LabeledContent("Works", value: meta.works.count.formatted())
                        LabeledContent("Edition", value: meta.version)
                        ForEach(meta.sources, id: \.key) { src in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(src.name).font(.headline)
                                Text(src.license).font(.footnote).foregroundStyle(.secondary)
                                if let url = URL(string: src.url) { Link(src.url, destination: url).font(.footnote) }
                            }
                        }
                    }
                } header: {
                    Text("The library")
                } footer: {
                    Text("Quotations come only from works believed to be in the public domain in the United States. Some may still be protected elsewhere. EB Garamond is used under the SIL Open Font License.")
                }

                Section("About") {
                    LabeledContent("Version", value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                    Text("No accounts, tracking or advertising. Favourites and history stay on this device.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Reset all settings?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { settings.reset() }
            }
        }
    }
}

struct ThemeSwatch: View {
    let theme: ThemeID
    let selected: Bool
    let dark: Bool

    var body: some View {
        let p = theme.palette(dark: dark)
        VStack(alignment: .leading, spacing: 8) {
            (Text("It was ") + Text("half past nine").bold().foregroundColor(p.highlight) + Text(", and the lamps were lit."))
                .font(FontChoice.ebGaramond.font(.regular, size: 14))
                .foregroundColor(p.text)
                .lineLimit(3)
            Spacer(minLength: 0)
            Text(theme.name.uppercased())
                .font(.caption2)
                .tracking(1)
                .foregroundColor(p.muted)
        }
        .padding(10)
        .frame(width: 120, height: 104, alignment: .topLeading)
        .background(p.bg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Color.accentColor : Color.gray.opacity(0.3), lineWidth: selected ? 3 : 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}
