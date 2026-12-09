import SwiftUI
import PhotosUI

/// Écran Accueil.
struct HomeView: View {
    @EnvironmentObject private var store: DocumentStore
    @EnvironmentObject private var state: AppState
    @AppStorage(SettingsKey.defaultFilter) private var defaultFilter: ScanFilter = .documentHD

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showSettings = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                scanButton
                importButton
                recentSection
                privacyNote
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsView() }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            state.handleImport(items, store: store, filter: defaultFilter)
            pickerItems = []
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("ScanPocket").font(.largeTitle.bold())
                Text("Votre scanner de poche").foregroundStyle(.secondary)
            }
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(.secondarySystemGroupedBackground), in: Circle())
            }
            .accessibilityLabel("Réglages")
        }
        .padding(.top, 8)
    }

    private var scanButton: some View {
        Button { state.requestScan() } label: {
            VStack(spacing: 14) {
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 46, weight: .medium))
                Text("Scanner un document")
                    .font(.title2.bold())
                Text("Détection des bords et capture automatique")
                    .font(.subheadline)
                    .opacity(0.85)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 34)
            .background(
                LinearGradient(colors: [Color.accentColor, Color.accentColor.opacity(0.78)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .shadow(color: Color.accentColor.opacity(0.35), radius: 18, y: 10)
        }
        .buttonStyle(PressableStyle())
    }

    private var importButton: some View {
        PhotosPicker(selection: $pickerItems, maxSelectionCount: 20, matching: .images) {
            HStack(spacing: 14) {
                Image(systemName: "photo.badge.plus")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                Text("Importer depuis Photos")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(18)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Documents récents").font(.title3.bold())
                Spacer()
                if !store.documents.isEmpty {
                    Button("Tout voir") { state.tab = .documents }
                        .font(.subheadline.weight(.semibold))
                }
            }

            if store.documents.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 32))
                        .foregroundStyle(.tertiary)
                    Text("Aucun document pour l'instant")
                        .font(.headline)
                    Text("Vos scans apparaîtront ici.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                VStack(spacing: 0) {
                    let recent = Array(store.documents.prefix(5))
                    ForEach(Array(recent.enumerated()), id: \.element.id) { index, document in
                        DocumentRow(document: document)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        if index < recent.count - 1 {
                            Divider().padding(.leading, 84)
                        }
                    }
                }
                .background(Color(.secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
        }
    }

    private var privacyNote: some View {
        Label("100 % hors ligne : vos documents restent sur votre iPhone.", systemImage: "lock.shield")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
    }
}
