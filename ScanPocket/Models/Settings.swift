import SwiftUI

/// Clés des préférences stockées dans UserDefaults.
enum SettingsKey {
    static let autoSave = "autoSaveToPhotos"
    static let defaultFilter = "defaultFilter"
    static let quality = "exportQuality"
    static let appearance = "appearance"
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Système"
        case .light: return "Clair"
        case .dark: return "Sombre"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum ExportQuality: String, CaseIterable, Identifiable {
    case standard, high, maximum

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return "Standard"
        case .high: return "Haute"
        case .maximum: return "Maximale"
        }
    }

    var jpegQuality: CGFloat {
        switch self {
        case .standard: return 0.72
        case .high: return 0.9
        case .maximum: return 1.0
        }
    }
}

enum ExportFormat: String, CaseIterable, Identifiable {
    case jpg, png, pdf

    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}
