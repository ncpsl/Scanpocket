import Photos

/// Enregistrement dans l'app Photos avec l'autorisation minimale « ajout uniquement ».
enum PhotoLibraryService {
    enum SaveError: LocalizedError {
        case denied

        var errorDescription: String? { "ScanPocket n'est pas autorisé à ajouter des photos." }
    }

    static func requestAddAccess() async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            return status == .authorized || status == .limited
        default:
            return false
        }
    }

    /// Chaque élément devient une photo indépendante, dans l'ordre des pages.
    static func save(_ items: [(data: Data, fileName: String)]) async throws {
        guard await requestAddAccess() else { throw SaveError.denied }
        let start = Date()
        try await PHPhotoLibrary.shared().performChanges {
            for (index, item) in items.enumerated() {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = item.fileName
                request.addResource(with: .photo, data: item.data, options: options)
                request.creationDate = start.addingTimeInterval(Double(index))
            }
        }
    }
}
