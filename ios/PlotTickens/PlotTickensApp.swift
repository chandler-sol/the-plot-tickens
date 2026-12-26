import SwiftUI
import WidgetKit

@main
struct PlotTickensApp: App {
    @StateObject private var settings = SettingsStore()
    @StateObject private var library = LibraryStore()
    @StateObject private var clock = ClockModel()

    init() {
        FontRegistry.ensureRegistered()
    }

    var body: some Scene {
        WindowGroup {
            ClockScreen()
                .environmentObject(settings)
                .environmentObject(library)
                .environmentObject(clock)
                .onAppear {
                    clock.onShown = { [weak library] q in library?.recordShown(q) }
                    clock.start(preferences: settings.value.reading)
                    WidgetCenter.shared.reloadAllTimelines()
                }
        }
    }
}
