import SwiftUI

/// Écran Historique : tous les documents numérisés.
struct HistoryView: View {
    @EnvironmentObject private var store: DocumentStore
    @EnvironmentObject private var state: AppState
    @State private var search = ""

    private var filtered: [ScanDocument] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return store.documents }
        return store.documents.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.documents.isEmpty {
                    ContentUnavailableView {
                        Label("Aucun document", systemImage: "doc.viewfinder")
                    } description: {
                        Text("Vos documents numérisés apparaîtront ici.")
                    } actions: {
                        Button("Scanner un document") { state.requestScan() }
                            .buttonStyle(.borderedProminent)
                            .buttonBorderShape(.capsule)
                    }
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                } else {
                    List {
                        Section {
                            ForEach(filtered) { document in
                                DocumentRow(document: document)
                            }
                        } footer: {
                            Text("Balayez vers la gauche pour partager ou supprimer.")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("Documents")
            .searchable(text: $search, prompt: "Rechercher un document")
        }
    }
}
