import Foundation
import UIKit

enum StoreError: LocalizedError {
    case encoding

    var errorDescription: String? { "Impossible d'enregistrer l'image sur l'appareil." }
}

/// Stockage local et hors ligne des documents (index JSON + images sources).
final class DocumentStore: ObservableObject {
    @Published private(set) var documents: [ScanDocument] = []

    let imagesDirectory: URL
    private let indexURL: URL

    init() {
        let fm = FileManager.default
        let support = (try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                   appropriateFor: nil, create: true)) ?? fm.temporaryDirectory
        let base = support.appendingPathComponent("ScanPocket", isDirectory: true)
        imagesDirectory = base.appendingPathComponent("Pages", isDirectory: true)
        indexURL = base.appendingPathComponent("documents.json")
        try? fm.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        load()
    }

    func imageURL(for file: String) -> URL {
        imagesDirectory.appendingPathComponent(file)
    }

    // MARK: - Lecture / écriture de l'index

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let docs = try? decoder.decode([ScanDocument].self, from: data) {
            documents = docs.sorted { $0.createdAt > $1.createdAt }
        }
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(documents) else { return }
        try? data.write(to: indexURL, options: [.atomic, .completeFileProtection])
    }

    // MARK: - Images

    /// Enregistre une image source. Peut être appelé hors du thread principal.
    func storeImage(_ image: UIImage) throws -> String {
        let name = UUID().uuidString + ".jpg"
        guard let data = image.jpegData(compressionQuality: 0.95) else { throw StoreError.encoding }
        try data.write(to: imageURL(for: name), options: [.atomic, .completeFileProtection])
        return name
    }

    func deleteFiles(_ files: [String]) {
        guard !files.isEmpty else { return }
        for file in files {
            try? FileManager.default.removeItem(at: imageURL(for: file))
        }
        ImageProcessor.shared.clearCache()
    }

    // MARK: - Documents (à appeler sur le thread principal)

    func upsert(_ document: ScanDocument) {
        if let i = documents.firstIndex(where: { $0.id == document.id }) {
            documents[i] = document
        } else {
            documents.insert(document, at: 0)
        }
        persist()
    }

    func rename(_ id: UUID, to name: String) {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[i].name = name
        documents[i].modifiedAt = Date()
        persist()
    }

    func markSavedToPhotos(_ id: UUID) {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[i].savedToPhotos = true
        persist()
    }

    func delete(_ document: ScanDocument) {
        documents.removeAll { $0.id == document.id }
        persist()
        deleteFiles(document.pages.map(\.imageFile))
    }
}
