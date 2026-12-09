import SwiftUI
import UIKit

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct ProcessingOverlay: View {
    let text: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text(text).font(.subheadline.weight(.medium))
            }
            .padding(28)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .transition(.opacity)
    }
}

struct ToastView: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text(text)
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.top, 8)
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// Miniature d'une page, rendue en arrière-plan avec les réglages appliqués.
struct PageThumbnail: View {
    let page: ScanPage
    var maxDimension: CGFloat = 240

    @EnvironmentObject private var store: DocumentStore
    @State private var image: UIImage?

    var body: some View {
        let key = ImageProcessor.shared.cacheKey(page: page, maxDimension: maxDimension)
        ZStack {
            Color(.tertiarySystemFill)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .clipped()
        .task(id: key) {
            if let cached = ImageProcessor.shared.cachedImage(forKey: key) {
                image = cached
                return
            }
            let rendered = await ImageProcessor.shared.renderedPreview(
                page: page, sourceURL: store.imageURL(for: page.imageFile), maxDimension: maxDimension)
            if !Task.isCancelled, let rendered { image = rendered }
        }
    }
}

/// Aperçu grand format d'une page dans l'écran d'édition.
struct PagePreview: View {
    let page: ScanPage
    let sourceURL: URL
    var maxDimension: CGFloat = 1600

    @State private var image: UIImage?

    var body: some View {
        let key = ImageProcessor.shared.cacheKey(page: page, maxDimension: maxDimension)
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: key) {
            if let cached = ImageProcessor.shared.cachedImage(forKey: key) {
                image = cached
                return
            }
            // Léger délai : évite de recalculer à chaque pas pendant le glissement d'un curseur.
            try? await Task.sleep(nanoseconds: 70_000_000)
            guard !Task.isCancelled else { return }
            let rendered = await ImageProcessor.shared.renderedPreview(
                page: page, sourceURL: sourceURL, maxDimension: maxDimension)
            if !Task.isCancelled, let rendered {
                withAnimation(.easeInOut(duration: 0.15)) { image = rendered }
            }
        }
    }
}
