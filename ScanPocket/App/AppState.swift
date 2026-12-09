import SwiftUI
import PhotosUI
import VisionKit
import AVFoundation

enum AppTab: Hashable {
    case home, scan, documents
}

struct AppAlert: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var showsSettingsButton = false
}

struct ShareItem: Identifiable {
    let id = UUID()
    let urls: [URL]
}

func openAppSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
    }
}

enum ScannerAccess {
    /// Renvoie une alerte si le scanner ne peut pas être ouvert, sinon nil.
    static func problem() -> AppAlert? {
        guard VNDocumentCameraViewController.isSupported else {
            return AppAlert(title: "Scanner indisponible",
                            message: "La numérisation nécessite l'appareil photo d'un iPhone ou d'un iPad.")
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .denied, .restricted:
            return AppAlert(title: "Accès à l'appareil photo refusé",
                            message: "Autorisez ScanPocket à utiliser l'appareil photo dans Réglages pour numériser vos documents.",
                            showsSettingsButton: true)
        default:
            return nil
        }
    }
}

/// État global de navigation et de traitement.
final class AppState: ObservableObject {
    @Published var tab: AppTab = .home
    @Published var showScanner = false
    @Published var editorSession: EditorSession?
    @Published var isProcessing = false
    @Published var toast: String?
    @Published var alert: AppAlert?

    func requestScan() {
        if let problem = ScannerAccess.problem() {
            alert = problem
        } else {
            showScanner = true
        }
    }

    func showToast(_ text: String) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            guard let self, self.toast == text else { return }
            withAnimation(.easeInOut) { self.toast = nil }
        }
    }

    /// Pages issues du scanner VisionKit (déjà détourées et redressées).
    func handleScanned(_ images: [UIImage], store: DocumentStore, filter: ScanFilter) {
        guard !images.isEmpty else { return }
        isProcessing = true
        Task { @MainActor in
            // Laisse le temps à l'écran du scanner de se fermer avant d'ouvrir l'édition.
            try? await Task.sleep(nanoseconds: 450_000_000)
            await self.createPages(images: images, detectEdges: false, store: store, filter: filter)
        }
    }

    /// Photos importées depuis la galerie : détection des contours par Vision.
    func handleImport(_ items: [PhotosPickerItem], store: DocumentStore, filter: ScanFilter) {
        guard !items.isEmpty else { return }
        isProcessing = true
        Task { @MainActor in
            let images = await PageFactory.loadImages(from: items)
            guard !images.isEmpty else {
                self.isProcessing = false
                self.alert = AppAlert(title: "Importation impossible",
                                      message: "Les images sélectionnées n'ont pas pu être chargées.")
                return
            }
            await self.createPages(images: images, detectEdges: true, store: store, filter: filter)
        }
    }

    @MainActor
    private func createPages(images: [UIImage], detectEdges: Bool, store: DocumentStore, filter: ScanFilter) async {
        do {
            let pages = try await Task.detached(priority: .userInitiated) {
                try PageFactory.makePages(from: images, detectEdges: detectEdges, filter: filter, store: store)
            }.value
            isProcessing = false
            guard !pages.isEmpty else { return }
            editorSession = EditorSession(document: ScanDocument(name: ScanDocument.defaultName(), pages: pages),
                                          isNew: true)
        } catch {
            isProcessing = false
            alert = AppAlert(title: "Erreur", message: error.localizedDescription)
        }
    }
}
