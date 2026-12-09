import UIKit
import Vision

/// Détection des contours d'un document dans une photo importée (framework Vision).
enum DocumentDetector {
    static func detectQuad(in image: UIImage) -> Quad {
        guard let cg = image.cgImage else { return .full }
        let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])

        // 1. Segmentation de document (réseau neuronal embarqué, iOS 15+).
        let segmentation = VNDetectDocumentSegmentationRequest()
        if (try? handler.perform([segmentation])) != nil,
           let obs = segmentation.results?.first, obs.confidence > 0.5 {
            let detected = makeQuad(from: obs)
            if detected.area > 0.12 { return detected }
        }

        // 2. Repli : détection de rectangle classique.
        let rectangles = VNDetectRectanglesRequest()
        rectangles.minimumAspectRatio = 0.3
        rectangles.maximumAspectRatio = 1
        rectangles.minimumSize = 0.3
        rectangles.minimumConfidence = 0.6
        rectangles.maximumObservations = 1
        if (try? handler.perform([rectangles])) != nil,
           let obs = rectangles.results?.first {
            let detected = makeQuad(from: obs)
            if detected.area > 0.12 { return detected }
        }
        return .full
    }

    /// Vision utilise une origine en bas à gauche ; on convertit en haut à gauche.
    private static func makeQuad(from obs: VNRectangleObservation) -> Quad {
        func flip(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, 0), 1), y: min(max(1 - p.y, 0), 1))
        }
        return Quad(topLeft: flip(obs.topLeft), topRight: flip(obs.topRight),
                    bottomRight: flip(obs.bottomRight), bottomLeft: flip(obs.bottomLeft))
    }
}
