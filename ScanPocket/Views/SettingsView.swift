import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.autoSave) private var autoSave = true
    @AppStorage(SettingsKey.quality) private var quality: ExportQuality = .high
    @AppStorage(SettingsKey.defaultFilter) private var defaultFilter: ScanFilter = .documentHD
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Enregistrer automatiquement dans Photos", isOn: $autoSave)
                    Picker("Qualité des images", selection: $quality) {
                        ForEach(ExportQuality.allCases) { Text($0.title).tag($0) }
                    }
                } header: {
                    Text("Enregistrement")
                } footer: {
                    Text("Après validation, chaque page est ajoutée à Photos comme une image indépendante, en haute résolution et sans filigrane.")
                }

                Section("Numérisation") {
                    Picker("Filtre par défaut", selection: $defaultFilter) {
                        ForEach(ScanFilter.allCases) { filter in
                            Label(filter.title, systemImage: filter.symbol).tag(filter)
                        }
                    }
                }

                Section("Apparence") {
                    Picker("Thème", selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Label("Fonctionne entièrement hors ligne. Aucun compte, aucune publicité, aucune donnée envoyée sur Internet.",
                          systemImage: "lock.shield")
                        .font(.subheadline)
                    LabeledContent("Version", value: appVersion)
                } header: {
                    Text("Confidentialité")
                }
            }
            .navigationTitle("Réglages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
    }
}
