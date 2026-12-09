import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: DocumentStore
    @EnvironmentObject private var state: AppState
    @AppStorage(SettingsKey.defaultFilter) private var defaultFilter: ScanFilter = .documentHD

    /// L'onglet « Scanner » ouvre directement l'appareil photo au lieu d'afficher une page.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { state.tab },
            set: { newValue in
                if newValue == .scan {
                    state.requestScan()
                } else {
                    state.tab = newValue
                }
            }
        )
    }

    private var alertBinding: Binding<Bool> {
        Binding(get: { state.alert != nil }, set: { if !$0 { state.alert = nil } })
    }

    var body: some View {
        TabView(selection: tabSelection) {
            HomeView()
                .tabItem { Label("Accueil", systemImage: "house.fill") }
                .tag(AppTab.home)

            Color.clear
                .tabItem { Label("Scanner", systemImage: "doc.viewfinder") }
                .tag(AppTab.scan)

            HistoryView()
                .tabItem { Label("Documents", systemImage: "folder.fill") }
                .tag(AppTab.documents)
        }
        .fullScreenCover(isPresented: $state.showScanner) {
            DocumentScannerView(
                onFinish: { images in
                    state.showScanner = false
                    state.handleScanned(images, store: store, filter: defaultFilter)
                },
                onCancel: { state.showScanner = false }
            )
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $state.editorSession) { session in
            EditorView(session: session)
                .environmentObject(store)
                .environmentObject(state)
        }
        .overlay {
            if state.isProcessing {
                ProcessingOverlay(text: "Traitement du document…")
            }
        }
        .overlay(alignment: .top) {
            if let toast = state.toast {
                ToastView(text: toast)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert(state.alert?.title ?? "", isPresented: alertBinding, presenting: state.alert) { alert in
            if alert.showsSettingsButton {
                Button("Ouvrir les Réglages") { openAppSettings() }
            }
            Button("OK", role: .cancel) {}
        } message: { alert in
            Text(alert.message)
        }
        .animation(.easeInOut(duration: 0.2), value: state.isProcessing)
    }
}
