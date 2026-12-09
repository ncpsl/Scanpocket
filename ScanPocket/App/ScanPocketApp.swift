import SwiftUI

@main
struct ScanPocketApp: App {
    @StateObject private var store = DocumentStore()
    @StateObject private var appState = AppState()
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(appState)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
