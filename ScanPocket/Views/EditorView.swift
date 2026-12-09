import SwiftUI
import PhotosUI

private enum EditorPanel: String, CaseIterable, Identifiable {
    case filters, adjust
    var id: String { rawValue }
    var title: String { self == .filters ? "Filtres" : "Réglages" }
}

/// Écran Édition : aperçu, recadrage, rotation, filtres, réglages, ajout/suppression de pages.
struct EditorView: View {
    @EnvironmentObject private var store: DocumentStore
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.autoSave) private var autoSave = true
    @AppStorage(SettingsKey.quality) private var quality: ExportQuality = .high

    private let isNew: Bool
    private let original: ScanDocument

    @State private var doc: ScanDocument
    @State private var addedFiles: [String] = []
    @State private var index = 0
    @State private var panel: EditorPanel = .filters
    @State private var showCrop = false
    @State private var showScanner = false
    @State private var showImporter = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var isBusy = false
    @State private var busyText = ""
    @State private var confirmDiscard = false
    @State private var errorAlert: AppAlert?
    @State private var dismissAfterAlert = false

    init(session: EditorSession) {
        isNew = session.isNew
        original = session.document
        _doc = State(initialValue: session.document)
    }

    // MARK: - Page courante

    private var safeIndex: Int { min(max(index, 0), max(doc.pages.count - 1, 0)) }
    private var currentPage: ScanPage { doc.pages[safeIndex] }

    private var currentPageBinding: Binding<ScanPage> {
        Binding(get: { doc.pages[safeIndex] }, set: { doc.pages[safeIndex] = $0 })
    }

    private func mutateCurrentPage(_ change: (inout ScanPage) -> Void) {
        guard doc.pages.indices.contains(safeIndex) else { return }
        change(&doc.pages[safeIndex])
    }

    private func adjustment(_ keyPath: WritableKeyPath<PageAdjustments, Double>) -> Binding<Double> {
        Binding(get: { currentPage.adjustments[keyPath: keyPath] },
                set: { value in mutateCurrentPage { $0.adjustments[keyPath: keyPath] = value } })
    }

    private var alertBinding: Binding<Bool> {
        Binding(get: { errorAlert != nil }, set: { if !$0 { errorAlert = nil } })
    }

    // MARK: - Vue

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                nameField
                pager
                Text("Page \(safeIndex + 1) sur \(doc.pages.count)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
                toolBar
                panelView
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(isNew ? "Nouveau scan" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { cancelTapped() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { save() } label: {
                        Text(isNew ? "Valider" : "Enregistrer").bold()
                    }
                    .disabled(isBusy)
                }
            }
            .overlay {
                if isBusy { ProcessingOverlay(text: busyText) }
            }
            .fullScreenCover(isPresented: $showCrop) {
                CropEditorView(page: currentPageBinding,
                               sourceURL: store.imageURL(for: currentPage.imageFile))
            }
            .fullScreenCover(isPresented: $showScanner) {
                DocumentScannerView(
                    onFinish: { images in
                        showScanner = false
                        addPages(images, detectEdges: false)
                    },
                    onCancel: { showScanner = false }
                )
                .ignoresSafeArea()
            }
            .photosPicker(isPresented: $showImporter, selection: $pickerItems,
                          maxSelectionCount: 20, matching: .images)
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                pickerItems = []
                importPages(items)
            }
            .confirmationDialog(isNew ? "Abandonner ce scan ?" : "Annuler les modifications ?",
                                isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(isNew ? "Abandonner le scan" : "Annuler les modifications", role: .destructive) {
                    discard()
                }
                Button("Continuer l'édition", role: .cancel) {}
            }
            .alert(errorAlert?.title ?? "", isPresented: alertBinding, presenting: errorAlert) { alert in
                if alert.showsSettingsButton {
                    Button("Ouvrir les Réglages") {
                        openAppSettings()
                        if dismissAfterAlert { dismiss() }
                    }
                }
                Button("OK", role: .cancel) {
                    if dismissAfterAlert { dismiss() }
                }
            } message: { alert in
                Text(alert.message)
            }
        }
        .interactiveDismissDisabled()
    }

    private var nameField: some View {
        HStack(spacing: 10) {
            Image(systemName: "doc.text").foregroundStyle(.secondary)
            TextField("Nom du document", text: $doc.name)
                .font(.headline)
                .submitLabel(.done)
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var pager: some View {
        TabView(selection: $index) {
            ForEach(Array(doc.pages.enumerated()), id: \.element.id) { i, page in
                PagePreview(page: page, sourceURL: store.imageURL(for: page.imageFile))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .frame(maxHeight: .infinity)
    }

    private var toolBar: some View {
        HStack(spacing: 0) {
            ToolButton(title: "Recadrer", systemImage: "crop") { showCrop = true }
            ToolButton(title: "Pivoter", systemImage: "rotate.right") {
                withAnimation(.spring(response: 0.35)) {
                    mutateCurrentPage { $0.rotation = ($0.rotation + 1) % 4 }
                }
            }
            Menu {
                Button { scanMore() } label: { Label("Scanner des pages", systemImage: "doc.viewfinder") }
                Button { showImporter = true } label: { Label("Importer depuis Photos", systemImage: "photo") }
            } label: {
                ToolLabel(title: "Ajouter", systemImage: "plus.rectangle.on.rectangle")
            }
            .frame(maxWidth: .infinity)
            ToolButton(title: "Supprimer", systemImage: "trash", role: .destructive) { deleteCurrentPage() }
                .disabled(doc.pages.count <= 1)
                .opacity(doc.pages.count <= 1 ? 0.4 : 1)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var panelView: some View {
        VStack(spacing: 12) {
            Picker("Panneau", selection: $panel) {
                ForEach(EditorPanel.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            if panel == .filters {
                filtersPanel
            } else {
                adjustPanel
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(Color(.secondarySystemGroupedBackground).ignoresSafeArea(edges: .bottom))
    }

    private var filtersPanel: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(ScanFilter.allCases) { filter in
                        let selected = currentPage.filter == filter
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                mutateCurrentPage { $0.filter = filter }
                            }
                        } label: {
                            VStack(spacing: 6) {
                                PageThumbnail(page: variant(of: currentPage, filter: filter), maxDimension: 200)
                                    .frame(width: 62, height: 80)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(selected ? Color.accentColor : Color.primary.opacity(0.1),
                                                    lineWidth: selected ? 3 : 1)
                                    )
                                Text(filter.title)
                                    .font(.caption2.weight(selected ? .bold : .regular))
                                    .foregroundStyle(selected ? Color.accentColor : .primary)
                                    .lineLimit(1)
                            }
                            .frame(width: 72)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(.horizontal)
            }
            if doc.pages.count > 1 {
                Button("Appliquer à toutes les pages") { applyToAllPages() }
                    .font(.footnote.weight(.semibold))
            }
        }
    }

    private var adjustPanel: some View {
        VStack(spacing: 6) {
            SliderRow(title: "Luminosité", systemImage: "sun.max", value: adjustment(\.brightness),
                      range: -0.3...0.3, display: { String(format: "%+.0f", $0 * 100 / 0.3) })
            SliderRow(title: "Contraste", systemImage: "circle.lefthalf.filled", value: adjustment(\.contrast),
                      range: 0.6...1.6, display: { String(format: "%+.0f", ($0 - 1) * 100) })
            SliderRow(title: "Netteté", systemImage: "wand.and.stars", value: adjustment(\.sharpness),
                      range: 0...1, display: { String(format: "%.0f", $0 * 100) })
            SliderRow(title: "Redresser", systemImage: "level", value: adjustment(\.straighten),
                      range: -15...15, display: { String(format: "%+.1f°", $0) })
            HStack {
                Button("Réinitialiser") {
                    withAnimation { mutateCurrentPage { $0.adjustments = PageAdjustments() } }
                }
                Spacer()
                if doc.pages.count > 1 {
                    Button("Appliquer à toutes les pages") { applyToAllPages() }
                }
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal)
        }
    }

    private func variant(of page: ScanPage, filter: ScanFilter) -> ScanPage {
        var copy = page
        copy.filter = filter
        return copy
    }

    // MARK: - Actions

    private func applyToAllPages() {
        let filter = currentPage.filter
        let adjustments = currentPage.adjustments
        for i in doc.pages.indices {
            doc.pages[i].filter = filter
            doc.pages[i].adjustments = adjustments
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func deleteCurrentPage() {
        guard doc.pages.count > 1 else { return }
        let i = safeIndex
        withAnimation {
            doc.pages.remove(at: i)
            index = min(i, doc.pages.count - 1)
        }
    }

    private func scanMore() {
        if let problem = ScannerAccess.problem() {
            dismissAfterAlert = false
            errorAlert = problem
        } else {
            showScanner = true
        }
    }

    private func importPages(_ items: [PhotosPickerItem]) {
        busyText = "Importation…"
        isBusy = true
        Task { @MainActor in
            let images = await PageFactory.loadImages(from: items)
            isBusy = false
            addPages(images, detectEdges: true)
        }
    }

    private func addPages(_ images: [UIImage], detectEdges: Bool) {
        guard !images.isEmpty else { return }
        busyText = "Traitement des pages…"
        isBusy = true
        let filter = currentPage.filter
        let store = self.store
        Task { @MainActor in
            if !detectEdges { try? await Task.sleep(nanoseconds: 400_000_000) }
            do {
                let pages = try await Task.detached(priority: .userInitiated) {
                    try PageFactory.makePages(from: images, detectEdges: detectEdges, filter: filter, store: store)
                }.value
                addedFiles += pages.map(\.imageFile)
                let firstNew = doc.pages.count
                doc.pages.append(contentsOf: pages)
                isBusy = false
                withAnimation { index = firstNew }
            } catch {
                isBusy = false
                dismissAfterAlert = false
                errorAlert = AppAlert(title: "Erreur", message: error.localizedDescription)
            }
        }
    }

    private func cancelTapped() {
        if isNew || doc != original {
            confirmDiscard = true
        } else {
            dismiss()
        }
    }

    private func discard() {
        let files = isNew ? original.pages.map(\.imageFile) + addedFiles : addedFiles
        store.deleteFiles(Array(Set(files)))
        dismiss()
    }

    private func save() {
        var result = doc
        let trimmed = result.name.trimmingCharacters(in: .whitespacesAndNewlines)
        result.name = trimmed.isEmpty ? ScanDocument.defaultName(date: result.createdAt) : trimmed
        result.modifiedAt = Date()

        let pagesChanged = result.pages != original.pages
        let keptFiles = Set(result.pages.map(\.imageFile))
        let orphanedFiles = Set(original.pages.map(\.imageFile) + addedFiles).subtracting(keptFiles)
        let shouldSaveToPhotos = autoSave && (isNew || pagesChanged)
        let urls = result.pages.map { store.imageURL(for: $0.imageFile) }
        let q = quality

        busyText = shouldSaveToPhotos ? "Enregistrement dans Photos…" : "Enregistrement…"
        isBusy = true

        let snapshot = result
        Task { @MainActor in
            var saved = snapshot
            var photoError: Error?
            if shouldSaveToPhotos {
                do {
                    try await DocumentActions.saveToPhotos(saved, pageURLs: urls, quality: q)
                    saved.savedToPhotos = true
                } catch {
                    photoError = error
                    saved.savedToPhotos = false
                }
            } else if pagesChanged {
                // La version dans Photos ne correspond plus au document modifié.
                saved.savedToPhotos = false
            }

            store.upsert(saved)
            store.deleteFiles(Array(orphanedFiles))
            isBusy = false

            if let photoError {
                dismissAfterAlert = true
                errorAlert = DocumentActions.alert(for: photoError, savedLocally: true)
            } else {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if shouldSaveToPhotos {
                    state.showToast(saved.pages.count > 1 ? "\(saved.pages.count) pages enregistrées dans Photos"
                                                          : "Enregistré dans Photos")
                } else {
                    state.showToast("Document enregistré")
                }
                dismiss()
            }
        }
    }
}

// MARK: - Composants de l'éditeur

private struct ToolLabel: View {
    let title: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: systemImage).font(.system(size: 20, weight: .medium))
            Text(title).font(.caption2.weight(.medium))
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .contentShape(Rectangle())
    }
}

private struct ToolButton: View {
    let title: String
    let systemImage: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            ToolLabel(title: title, systemImage: systemImage)
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(role == .destructive ? Color.red : Color.primary)
        .frame(maxWidth: .infinity)
    }
}

private struct SliderRow: View {
    let title: String
    let systemImage: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let display: (Double) -> String

    var body: some View {
        HStack(spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.footnote.weight(.medium))
                .frame(width: 118, alignment: .leading)
            Slider(value: $value, in: range)
            Text(display(value))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing)
        }
        .padding(.horizontal)
    }
}
