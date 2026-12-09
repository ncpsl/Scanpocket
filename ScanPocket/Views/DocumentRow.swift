import SwiftUI

/// Ligne de document avec ses actions : ouvrir, renommer, partager, enregistrer dans Photos, supprimer.
struct DocumentRow: View {
    let document: ScanDocument

    @EnvironmentObject private var store: DocumentStore
    @EnvironmentObject private var state: AppState
    @AppStorage(SettingsKey.quality) private var quality: ExportQuality = .high

    @State private var showRename = false
    @State private var newName = ""
    @State private var showShareFormats = false
    @State private var shareItem: ShareItem?
    @State private var confirmDelete = false
    @State private var isWorking = false

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let first = document.pages.first {
                    PageThumbnail(page: first, maxDimension: 200)
                } else {
                    Color(.tertiarySystemFill)
                }
            }
            .frame(width: 56, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1))

            VStack(alignment: .leading, spacing: 4) {
                Text(document.name)
                    .font(.headline)
                    .lineLimit(1)
                Text("\(document.pageCountLabel) · \(document.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if document.savedToPhotos {
                    Label("Enregistré dans Photos", systemImage: "checkmark.circle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.green)
                }
            }

            Spacer(minLength: 0)

            if isWorking {
                ProgressView().frame(width: 36, height: 36)
            } else {
                Menu { actions } label: {
                    Image(systemName: "ellipsis")
                        .rotationEffect(.degrees(90))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Actions")
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { open() }
        .contextMenu { actions }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button { confirmDelete = true } label: {
                Label("Supprimer", systemImage: "trash")
            }
            .tint(.red)
            Button { showShareFormats = true } label: {
                Label("Partager", systemImage: "square.and.arrow.up")
            }
            .tint(.accentColor)
        }
        .alert("Renommer le document", isPresented: $showRename) {
            TextField("Nom du document", text: $newName)
            Button("Annuler", role: .cancel) {}
            Button("Renommer") {
                let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { store.rename(document.id, to: trimmed) }
            }
        }
        .confirmationDialog("Partager au format", isPresented: $showShareFormats, titleVisibility: .visible) {
            ForEach(ExportFormat.allCases) { format in
                Button(format.title) { share(format) }
            }
            Button("Annuler", role: .cancel) {}
        }
        .confirmationDialog("Supprimer « \(document.name) » ?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) {
                withAnimation { store.delete(document) }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Le document sera supprimé de ScanPocket. Les images déjà enregistrées dans Photos sont conservées.")
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: item.urls)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button { open() } label: {
            Label("Ouvrir et modifier", systemImage: "slider.horizontal.3")
        }
        Button {
            newName = document.name
            showRename = true
        } label: {
            Label("Renommer", systemImage: "pencil")
        }
        Button { showShareFormats = true } label: {
            Label("Partager", systemImage: "square.and.arrow.up")
        }
        Button { saveToPhotos() } label: {
            Label("Enregistrer dans Photos", systemImage: "photo.on.rectangle.angled")
        }
        Divider()
        Button(role: .destructive) { confirmDelete = true } label: {
            Label("Supprimer", systemImage: "trash")
        }
    }

    private func open() {
        guard !document.pages.isEmpty else { return }
        state.editorSession = EditorSession(document: document, isNew: false)
    }

    private func share(_ format: ExportFormat) {
        let doc = document
        let urls = doc.pages.map { store.imageURL(for: $0.imageFile) }
        let q = quality
        isWorking = true
        Task { @MainActor in
            do {
                let files = try await Task.detached(priority: .userInitiated) {
                    try ExportService.exportFiles(document: doc, pageURLs: urls, format: format, quality: q)
                }.value
                isWorking = false
                shareItem = ShareItem(urls: files)
            } catch {
                isWorking = false
                state.alert = AppAlert(title: "Export impossible", message: error.localizedDescription)
            }
        }
    }

    private func saveToPhotos() {
        let doc = document
        let urls = doc.pages.map { store.imageURL(for: $0.imageFile) }
        let q = quality
        isWorking = true
        Task { @MainActor in
            do {
                try await DocumentActions.saveToPhotos(doc, pageURLs: urls, quality: q)
                store.markSavedToPhotos(doc.id)
                isWorking = false
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                state.showToast(doc.pages.count > 1 ? "\(doc.pages.count) pages enregistrées dans Photos"
                                                    : "Enregistré dans Photos")
            } catch {
                isWorking = false
                state.alert = DocumentActions.alert(for: error)
            }
        }
    }
}
