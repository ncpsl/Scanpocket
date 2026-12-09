import UIKit
import PDFKit
import PhotosUI
import SwiftUI

enum ExportError: LocalizedError {
    case renderFailed, pdfFailed

    var errorDescription: String? {
        switch self {
        case .renderFailed: return "Impossible de générer l'image de la page."
        case .pdfFailed: return "Impossible de créer le fichier PDF."
        }
    }
}

/// Génération des fichiers JPG / PNG / PDF à partager.
enum ExportService {
    static func safeFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        let cleaned = name.components(separatedBy: invalid).joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Scan" : String(cleaned.prefix(80))
    }

    static func exportFiles(document: ScanDocument, pageURLs: [URL],
                            format: ExportFormat, quality: ExportQuality) throws -> [URL] {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let base = safeFileName(document.name)

        switch format {
        case .jpg, .png:
            var urls: [URL] = []
            for (i, page) in document.pages.enumerated() {
                try autoreleasepool {
                    guard let image = ImageProcessor.shared.render(page: page, sourceURL: pageURLs[i]) else {
                        throw ExportError.renderFailed
                    }
                    let data = format == .jpg
                        ? image.jpegData(compressionQuality: quality.jpegQuality)
                        : image.pngData()
                    guard let data else { throw ExportError.renderFailed }
                    let suffix = document.pages.count > 1 ? " - page \(i + 1)" : ""
                    let url = dir.appendingPathComponent("\(base)\(suffix).\(format.rawValue)")
                    try data.write(to: url, options: .atomic)
                    urls.append(url)
                }
            }
            return urls

        case .pdf:
            let url = dir.appendingPathComponent("\(base).pdf")
            try makePDF(document: document, pageURLs: pageURLs, quality: quality, to: url)
            return [url]
        }
    }

    /// PDF multipage : largeur A4, hauteur proportionnelle à chaque page, images en haute résolution.
    static func makePDF(document: ScanDocument, pageURLs: [URL], quality: ExportQuality, to url: URL) throws {
        let pageWidth: CGFloat = 595.2
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: 841.8))
        var failed = false

        let data = renderer.pdfData { ctx in
            for (i, page) in document.pages.enumerated() {
                autoreleasepool {
                    guard let rendered = ImageProcessor.shared.render(page: page, sourceURL: pageURLs[i]),
                          let jpeg = rendered.jpegData(compressionQuality: quality.jpegQuality),
                          let image = UIImage(data: jpeg),
                          image.size.width > 0 else {
                        failed = true
                        return
                    }
                    let bounds = CGRect(x: 0, y: 0, width: pageWidth,
                                        height: pageWidth * image.size.height / image.size.width)
                    ctx.beginPage(withBounds: bounds, pageInfo: [:])
                    image.draw(in: bounds)
                }
            }
        }
        if failed { throw ExportError.renderFailed }

        guard let pdf = PDFDocument(data: data) else { throw ExportError.pdfFailed }
        pdf.documentAttributes = [
            PDFDocumentAttribute.titleAttribute: document.name,
            PDFDocumentAttribute.creatorAttribute: "ScanPocket",
            PDFDocumentAttribute.creationDateAttribute: document.createdAt
        ]
        guard pdf.write(to: url) else { throw ExportError.pdfFailed }
    }
}

/// Actions partagées entre les écrans (enregistrement Photos, messages d'erreur).
enum DocumentActions {
    static func saveToPhotos(_ document: ScanDocument, pageURLs: [URL], quality: ExportQuality) async throws {
        guard await PhotoLibraryService.requestAddAccess() else { throw PhotoLibraryService.SaveError.denied }
        let items: [(data: Data, fileName: String)] = try await Task.detached(priority: .userInitiated) {
            var result: [(data: Data, fileName: String)] = []
            let base = ExportService.safeFileName(document.name)
            for (i, page) in document.pages.enumerated() {
                try autoreleasepool {
                    guard let image = ImageProcessor.shared.render(page: page, sourceURL: pageURLs[i]),
                          let data = image.jpegData(compressionQuality: quality.jpegQuality) else {
                        throw ExportError.renderFailed
                    }
                    let name = document.pages.count > 1 ? "\(base) - page \(i + 1).jpg" : "\(base).jpg"
                    result.append((data: data, fileName: name))
                }
            }
            return result
        }.value
        try await PhotoLibraryService.save(items)
    }

    static func alert(for error: Error, savedLocally: Bool = false) -> AppAlert {
        if let saveError = error as? PhotoLibraryService.SaveError, saveError == .denied {
            let prefix = savedLocally ? "Le document est bien enregistré dans ScanPocket. " : ""
            return AppAlert(title: "Accès à Photos refusé",
                            message: prefix + "Autorisez l'ajout de photos dans Réglages › ScanPocket › Photos pour enregistrer vos scans dans la galerie.",
                            showsSettingsButton: true)
        }
        return AppAlert(title: "Enregistrement impossible", message: error.localizedDescription)
    }
}

/// Création des pages à partir d'images (scanner ou galerie).
enum PageFactory {
    static func makePages(from images: [UIImage], detectEdges: Bool,
                          filter: ScanFilter, store: DocumentStore) throws -> [ScanPage] {
        var pages: [ScanPage] = []
        for image in images {
            try autoreleasepool {
                let normalized = image.normalizedForStorage()
                let quad = detectEdges ? DocumentDetector.detectQuad(in: normalized) : .full
                let file = try store.storeImage(normalized)
                pages.append(ScanPage(imageFile: file, quad: quad, filter: filter))
            }
        }
        return pages
    }

    static func loadImages(from items: [PhotosPickerItem]) async -> [UIImage] {
        var images: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                images.append(image)
            }
        }
        return images
    }
}
