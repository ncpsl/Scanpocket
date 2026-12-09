import UIKit
import ImageIO
import CoreImage
import CoreImage.CIFilterBuiltins

/// Moteur de rendu Core Image : perspective, redressement, rotation, filtres et réglages.
/// Le traitement est non destructif : l'image source n'est jamais modifiée.
final class ImageProcessor {
    static let shared = ImageProcessor()

    private let context = CIContext(options: [.cacheIntermediates: false])
    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 150
        cache.totalCostLimit = 220 * 1024 * 1024
    }

    // MARK: - Cache

    func clearCache() { cache.removeAllObjects() }

    func cacheKey(page: ScanPage, maxDimension: CGFloat) -> String {
        "\(Int(maxDimension))|\(page.renderSignature)"
    }

    func cachedImage(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    /// Aperçu réduit, calculé en arrière-plan et mis en cache.
    func renderedPreview(page: ScanPage, sourceURL: URL, maxDimension: CGFloat) async -> UIImage? {
        let key = cacheKey(page: page, maxDimension: maxDimension)
        if let cached = cachedImage(forKey: key) { return cached }
        let image = await Task.detached(priority: .userInitiated) {
            ImageProcessor.shared.render(page: page, sourceURL: sourceURL, maxDimension: maxDimension)
        }.value
        if let image {
            let cost = Int(image.size.width * image.size.height * 4)
            cache.setObject(image, forKey: key as NSString, cost: cost)
        }
        return image
    }

    // MARK: - Rendu

    /// Rendu complet. `maxDimension = nil` → pleine résolution (export / Photos).
    func render(page: ScanPage, sourceURL: URL, maxDimension: CGFloat? = nil) -> UIImage? {
        guard let source = loadCIImage(url: sourceURL, maxDimension: maxDimension) else { return nil }
        return makeUIImage(process(source, page: page))
    }

    func loadUIImage(url: URL, maxDimension: CGFloat) -> UIImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func loadCIImage(url: URL, maxDimension: CGFloat?) -> CIImage? {
        if let maxDimension {
            guard let ui = loadUIImage(url: url, maxDimension: maxDimension), let cg = ui.cgImage else { return nil }
            return CIImage(cgImage: cg)
        }
        guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else { return nil }
        return image.normalizedOrigin()
    }

    func process(_ input: CIImage, page: ScanPage) -> CIImage {
        var image = applyPerspective(page.quad, to: input)
        image = applyStraighten(degrees: page.adjustments.straighten, to: image)
        image = applyRotation(page.rotation, to: image)
        let extent = image.extent
        image = applyFilter(page.filter, to: image)
        image = applyAdjustments(page.adjustments, to: image)
        return image.cropped(to: extent)
    }

    private func makeUIImage(_ image: CIImage) -> UIImage? {
        let extent = image.extent.integral
        guard !extent.isInfinite, extent.width >= 1, extent.height >= 1,
              let cg = context.createCGImage(image, from: extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Géométrie

    private func applyPerspective(_ quad: Quad, to image: CIImage) -> CIImage {
        guard !quad.isFull, quad.area > 0.02 else { return image }
        let e = image.extent
        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: e.minX + p.x * e.width, y: e.minY + (1 - p.y) * e.height)
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = image
        filter.topLeft = point(quad.topLeft)
        filter.topRight = point(quad.topRight)
        filter.bottomRight = point(quad.bottomRight)
        filter.bottomLeft = point(quad.bottomLeft)
        return filter.outputImage?.normalizedOrigin() ?? image
    }

    private func applyStraighten(degrees: Double, to image: CIImage) -> CIImage {
        guard abs(degrees) > 0.05 else { return image }
        let filter = CIFilter.straighten()
        filter.inputImage = image
        filter.angle = Float(-degrees * .pi / 180)
        guard let out = filter.outputImage else { return image }
        return out.cropped(to: image.extent).normalizedOrigin()
    }

    private func applyRotation(_ quarterTurns: Int, to image: CIImage) -> CIImage {
        switch ((quarterTurns % 4) + 4) % 4 {
        case 1: return image.oriented(.right).normalizedOrigin()
        case 2: return image.oriented(.down).normalizedOrigin()
        case 3: return image.oriented(.left).normalizedOrigin()
        default: return image
        }
    }

    // MARK: - Filtres

    private func applyFilter(_ filter: ScanFilter, to image: CIImage) -> CIImage {
        switch filter {
        case .original:
            return image

        case .documentHD:
            var out = flattenBackground(image, strength: 0.85)
            out = colorControls(out, saturation: 1.05, contrast: 1.12, brightness: 0)
            return sharpen(out, amount: 0.45)

        case .blackWhite:
            var out = flattenBackground(image)
            out = colorControls(out, saturation: 0, contrast: 1, brightness: 0)
            out = toneCurve(out, [CGPoint(x: 0, y: 0), CGPoint(x: 0.25, y: 0.04),
                                  CGPoint(x: 0.5, y: 0.36), CGPoint(x: 0.75, y: 0.92),
                                  CGPoint(x: 1, y: 1)])
            return sharpen(out, amount: 0.3)

        case .enhancedColor:
            let hs = CIFilter.highlightShadowAdjust()
            hs.inputImage = image
            hs.shadowAmount = 0.6
            hs.highlightAmount = 0.9
            var out = hs.outputImage?.cropped(to: image.extent) ?? image
            let vibrance = CIFilter.vibrance()
            vibrance.inputImage = out
            vibrance.amount = 0.45
            out = vibrance.outputImage ?? out
            out = colorControls(out, saturation: 1.08, contrast: 1.12, brightness: 0.02)
            return sharpen(out, amount: 0.35)

        case .shadowRemoval:
            let out = flattenBackground(image)
            return colorControls(out, saturation: 1, contrast: 1.04, brightness: 0)

        case .textHD:
            var out = flattenBackground(image)
            out = colorControls(out, saturation: 0, contrast: 1.3, brightness: 0.02)
            let usm = CIFilter.unsharpMask()
            usm.inputImage = out.clampedToExtent()
            usm.radius = 2
            usm.intensity = 0.7
            return (usm.outputImage ?? out).cropped(to: image.extent)
        }
    }

    private func applyAdjustments(_ a: PageAdjustments, to image: CIImage) -> CIImage {
        var out = image
        if a.brightness != 0 || a.contrast != 1 {
            out = colorControls(out, saturation: 1, contrast: Float(a.contrast), brightness: Float(a.brightness))
        }
        if a.sharpness > 0 {
            out = sharpen(out, amount: Float(a.sharpness) * 1.5)
        }
        return out
    }

    /// Supprime les ombres et l'éclairage irrégulier : on estime le fond du papier
    /// (dilatation + flou sur une version réduite) puis on divise l'image par ce fond.
    /// Le texte et les tracés sont conservés, seul l'éclairage est uniformisé.
    private func flattenBackground(_ image: CIImage, strength: Float = 1) -> CIImage {
        let extent = image.extent
        let longest = max(extent.width, extent.height)
        guard longest > 32 else { return image }

        let scale = min(1, 320 / longest)
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let smallExtent = small.extent

        let dilate = CIFilter.morphologyMaximum()
        dilate.inputImage = small.clampedToExtent()
        dilate.radius = 5

        let blur = CIFilter.gaussianBlur()
        blur.inputImage = dilate.outputImage
        blur.radius = 8

        guard let blurredSmall = blur.outputImage?.cropped(to: smallExtent) else { return image }

        // Évite d'éclaircir à l'excès les grandes zones sombres (photos, aplats).
        let floor = CIFilter.colorClamp()
        floor.inputImage = blurredSmall
        floor.minComponents = CIVector(x: 0.35, y: 0.35, z: 0.35, w: 1)
        floor.maxComponents = CIVector(x: 1, y: 1, z: 1, w: 1)
        let backgroundSmall = floor.outputImage ?? blurredSmall

        let background = backgroundSmall.clampedToExtent()
            .transformed(by: CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
            .cropped(to: extent)

        let divide = CIFilter.divideBlendMode()
        divide.inputImage = background      // diviseur
        divide.backgroundImage = image      // dividende → image / fond
        guard var result = divide.outputImage?.cropped(to: extent) else { return image }

        let clamp = CIFilter.colorClamp()
        clamp.inputImage = result
        clamp.minComponents = CIVector(x: 0, y: 0, z: 0, w: 0)
        clamp.maxComponents = CIVector(x: 1, y: 1, z: 1, w: 1)
        result = clamp.outputImage ?? result

        if strength < 1 {
            let mix = CIFilter.dissolveTransition()
            mix.inputImage = image
            mix.targetImage = result
            mix.time = strength
            result = mix.outputImage?.cropped(to: extent) ?? result
        }
        return result
    }

    private func colorControls(_ image: CIImage, saturation: Float, contrast: Float, brightness: Float) -> CIImage {
        let f = CIFilter.colorControls()
        f.inputImage = image
        f.saturation = saturation
        f.contrast = contrast
        f.brightness = brightness
        return f.outputImage ?? image
    }

    private func sharpen(_ image: CIImage, amount: Float) -> CIImage {
        let f = CIFilter.sharpenLuminance()
        f.inputImage = image.clampedToExtent()
        f.sharpness = amount
        return (f.outputImage ?? image).cropped(to: image.extent)
    }

    private func toneCurve(_ image: CIImage, _ p: [CGPoint]) -> CIImage {
        guard p.count == 5 else { return image }
        let f = CIFilter.toneCurve()
        f.inputImage = image
        f.point0 = p[0]
        f.point1 = p[1]
        f.point2 = p[2]
        f.point3 = p[3]
        f.point4 = p[4]
        return f.outputImage ?? image
    }
}

extension CIImage {
    func normalizedOrigin() -> CIImage {
        let e = extent
        guard !e.isInfinite, e.origin != .zero else { return self }
        return transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
    }
}

extension UIImage {
    /// Redessine l'image en orientation « haut », fond blanc, résolution plafonnée.
    func normalizedForStorage(maxPixelDimension: CGFloat = 4800) -> UIImage {
        let pixelW = size.width * scale
        let pixelH = size.height * scale
        guard pixelW > 0, pixelH > 0 else { return self }
        let factor = min(1, maxPixelDimension / max(pixelW, pixelH))
        let target = CGSize(width: (pixelW * factor).rounded(), height: (pixelH * factor).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: target, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: target))
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
