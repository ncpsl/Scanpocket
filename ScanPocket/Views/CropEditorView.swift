import SwiftUI

/// Recadrage libre à 4 coins avec correction de perspective et détection automatique (Vision).
struct CropEditorView: View {
    @Binding var page: ScanPage
    let sourceURL: URL

    @Environment(\.dismiss) private var dismiss
    @State private var quad: Quad
    @State private var image: UIImage?
    @State private var detecting = false
    @State private var detectionMessage: String?

    private enum Corner: CaseIterable {
        case topLeft, topRight, bottomRight, bottomLeft
    }

    init(page: Binding<ScanPage>, sourceURL: URL) {
        _page = page
        self.sourceURL = sourceURL
        _quad = State(initialValue: page.wrappedValue.quad)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Text("Faites glisser les coins sur les bords du document")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.top, 8)

                GeometryReader { geo in
                    let rect = fitRect(in: geo.size)
                    ZStack {
                        if let image {
                            Image(uiImage: image)
                                .resizable()
                                .frame(width: rect.width, height: rect.height)
                                .position(x: rect.midX, y: rect.midY)

                            // Assombrit l'extérieur de la zone sélectionnée.
                            Path { path in
                                path.addRect(rect)
                                path.addLines(Corner.allCases.map { point(for: $0, in: rect) })
                                path.closeSubpath()
                            }
                            .fill(Color.black.opacity(0.5), style: FillStyle(eoFill: true))

                            Path { path in
                                path.addLines(Corner.allCases.map { point(for: $0, in: rect) })
                                path.closeSubpath()
                            }
                            .stroke(Color.accentColor, lineWidth: 2)

                            ForEach(Corner.allCases, id: \.self) { corner in
                                handle(for: corner, in: rect)
                            }
                        } else {
                            ProgressView().tint(.white)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .coordinateSpace(name: "crop")
                }
                .padding(24)

                if let detectionMessage {
                    Text(detectionMessage)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.bottom, 4)
                }

                HStack(spacing: 12) {
                    Button {
                        withAnimation(.spring(response: 0.35)) { quad = .full }
                        detectionMessage = nil
                    } label: {
                        Label("Page entière", systemImage: "arrow.up.left.and.arrow.down.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button { autoDetect() } label: {
                        Group {
                            if detecting {
                                ProgressView()
                            } else {
                                Label("Détection auto", systemImage: "viewfinder")
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(detecting || image == nil)
                }
                .controlSize(.large)
                .padding(.horizontal)
                .padding(.bottom, 12)
            }
            .background(Color.black.ignoresSafeArea())
            .navigationTitle("Recadrer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        page.quad = quad
                        dismiss()
                    } label: {
                        Text("Valider").bold()
                    }
                }
            }
            .task {
                let url = sourceURL
                image = await Task.detached(priority: .userInitiated) {
                    ImageProcessor.shared.loadUIImage(url: url, maxDimension: 1600)
                }.value
            }
        }
    }

    // MARK: - Géométrie

    private func fitRect(in container: CGSize) -> CGRect {
        guard let image, image.size.width > 0, image.size.height > 0 else {
            return CGRect(origin: .zero, size: container)
        }
        let scale = min(container.width / image.size.width, container.height / image.size.height)
        let width = image.size.width * scale
        let height = image.size.height * scale
        return CGRect(x: (container.width - width) / 2, y: (container.height - height) / 2,
                      width: width, height: height)
    }

    private func normalized(for corner: Corner) -> CGPoint {
        switch corner {
        case .topLeft: return quad.topLeft
        case .topRight: return quad.topRight
        case .bottomRight: return quad.bottomRight
        case .bottomLeft: return quad.bottomLeft
        }
    }

    private func setNormalized(_ point: CGPoint, for corner: Corner) {
        switch corner {
        case .topLeft: quad.topLeft = point
        case .topRight: quad.topRight = point
        case .bottomRight: quad.bottomRight = point
        case .bottomLeft: quad.bottomLeft = point
        }
    }

    private func point(for corner: Corner, in rect: CGRect) -> CGPoint {
        let p = normalized(for: corner)
        return CGPoint(x: rect.minX + p.x * rect.width, y: rect.minY + p.y * rect.height)
    }

    private func handle(for corner: Corner, in rect: CGRect) -> some View {
        Circle()
            .fill(Color.accentColor)
            .frame(width: 24, height: 24)
            .overlay(Circle().stroke(Color.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.4), radius: 3)
            .frame(width: 48, height: 48)
            .contentShape(Rectangle())
            .position(point(for: corner, in: rect))
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("crop"))
                    .onChanged { value in
                        guard rect.width > 0, rect.height > 0 else { return }
                        let x = min(max((value.location.x - rect.minX) / rect.width, 0), 1)
                        let y = min(max((value.location.y - rect.minY) / rect.height, 0), 1)
                        setNormalized(CGPoint(x: x, y: y), for: corner)
                        detectionMessage = nil
                    }
            )
    }

    private func autoDetect() {
        detecting = true
        detectionMessage = nil
        let url = sourceURL
        Task { @MainActor in
            let detected = await Task.detached(priority: .userInitiated) { () -> Quad in
                guard let source = ImageProcessor.shared.loadUIImage(url: url, maxDimension: 1600) else { return .full }
                return DocumentDetector.detectQuad(in: source)
            }.value
            detecting = false
            if detected.isFull {
                detectionMessage = "Aucun contour détecté : ajustez les coins manuellement."
            } else {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { quad = detected }
            }
        }
    }
}
