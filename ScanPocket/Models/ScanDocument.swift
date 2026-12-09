import Foundation
import CoreGraphics

/// Modes de traitement proposés pour chaque page.
enum ScanFilter: String, Codable, CaseIterable, Identifiable {
    case original
    case documentHD
    case blackWhite
    case enhancedColor
    case shadowRemoval
    case textHD

    var id: String { rawValue }

    var title: String {
        switch self {
        case .original: return "Original"
        case .documentHD: return "Document HD"
        case .blackWhite: return "Noir et blanc"
        case .enhancedColor: return "Couleur +"
        case .shadowRemoval: return "Sans ombres"
        case .textHD: return "Texte HD"
        }
    }

    var symbol: String {
        switch self {
        case .original: return "photo"
        case .documentHD: return "doc.text.magnifyingglass"
        case .blackWhite: return "circle.lefthalf.filled"
        case .enhancedColor: return "paintpalette"
        case .shadowRemoval: return "shadow"
        case .textHD: return "textformat"
        }
    }
}

/// Quadrilatère de recadrage, en coordonnées normalisées (0…1, origine en haut à gauche).
struct Quad: Codable, Equatable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint

    static let full = Quad(
        topLeft: CGPoint(x: 0, y: 0),
        topRight: CGPoint(x: 1, y: 0),
        bottomRight: CGPoint(x: 1, y: 1),
        bottomLeft: CGPoint(x: 0, y: 1)
    )

    var points: [CGPoint] { [topLeft, topRight, bottomRight, bottomLeft] }

    var isFull: Bool {
        zip(points, Quad.full.points).allSatisfy { abs($0.x - $1.x) < 0.002 && abs($0.y - $1.y) < 0.002 }
    }

    /// Aire normalisée (formule du lacet).
    var area: CGFloat {
        let p = points
        var sum: CGFloat = 0
        for i in 0..<p.count {
            let a = p[i], b = p[(i + 1) % p.count]
            sum += a.x * b.y - b.x * a.y
        }
        return abs(sum) / 2
    }
}

struct PageAdjustments: Codable, Equatable {
    var brightness: Double = 0      // -0.3 … 0.3
    var contrast: Double = 1        // 0.6 … 1.6
    var sharpness: Double = 0       // 0 … 1
    var straighten: Double = 0      // degrés, -15 … 15
}

struct ScanPage: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    /// Image source (non modifiée) stockée dans le dossier de l'application.
    var imageFile: String
    var quad: Quad = .full
    /// Quarts de tour dans le sens horaire (0…3).
    var rotation: Int = 0
    var filter: ScanFilter = .documentHD
    var adjustments = PageAdjustments()

    /// Signature unique des paramètres de rendu (sert de clé de cache).
    var renderSignature: String {
        "\(imageFile)|\(quad.points)|\(rotation)|\(filter.rawValue)|\(adjustments)"
    }
}

struct ScanDocument: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var createdAt: Date = Date()
    var modifiedAt: Date = Date()
    var pages: [ScanPage]
    var savedToPhotos: Bool = false

    static func defaultName(date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "d MMM yyyy 'à' HH'h'mm"
        return "Scan du \(formatter.string(from: date))"
    }

    var pageCountLabel: String {
        pages.count > 1 ? "\(pages.count) pages" : "1 page"
    }
}

struct EditorSession: Identifiable {
    let id = UUID()
    var document: ScanDocument
    let isNew: Bool
}
