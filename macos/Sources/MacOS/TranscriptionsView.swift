import SwiftUI

struct TranscriptionsView: View {
    @Bindable var store: HomeStore
    @State private var expandedId: Int?
    @State private var deleteTarget: Transcription?

    var body: some View {
        VStack(spacing: 0) {
            SearchField(placeholder: "Search transcriptions", text: $store.transcriptionsSearch)

            Divider()
                .padding(.top, 4)

            Group {
                if store.isLoadingTranscriptions && store.transcriptions.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.transcriptions.isEmpty {
                    ContentUnavailableView(
                        store.transcriptionsSearch.isEmpty ? "No transcriptions" : "No results",
                        systemImage: store.transcriptionsSearch.isEmpty ? "text.bubble" : "magnifyingglass",
                        description: Text(store.transcriptionsSearch.isEmpty ? "Your transcriptions will appear here." : "Try a different search term.")
                    )
                } else {
                    List {
                        ForEach(store.transcriptions) { item in
                            TranscriptionRow(
                                item: item,
                                isExpanded: expandedId == item.id,
                                onToggle: {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        expandedId = expandedId == item.id ? nil : item.id
                                    }
                                }
                            )
                            .contextMenu {
                                Button { copyText(item.text) } label: { Label("Copy", systemImage: "doc.on.doc") }
                                Divider()
                                Button(role: .destructive) { deleteTarget = item } label: { Label("Delete", systemImage: "trash") }
                            }
                        }

                        if store.transcriptions.count < store.transcriptionsTotal {
                            Button("Load more") {
                                Task { await store.loadMoreTranscriptions() }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        }
                    }
                    .listStyle(.inset)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: store.transcriptionsSearch) { store.invalidateTranscriptions() }
        .task(id: store.transcriptionsSearch) {
            try? await Task.sleep(for: .milliseconds(300))
            await store.loadTranscriptions()
        }
        .alert("Delete transcription?", isPresented: .init(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let target = deleteTarget else { return }
                Task { await store.deleteTranscription(target) }
            }
        } message: {
            Text("This cannot be undone.")
        }
    }
}

private struct TranscriptionRow: View {
    let item: Transcription
    let isExpanded: Bool
    let onToggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(isExpanded ? item.text : String(item.text.prefix(100)) + (item.text.count > 100 ? "..." : ""))
                .font(.body)
                .lineLimit(isExpanded ? nil : 2)

            Text(formatRelativeTime(item.createdAt))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .padding(.vertical, 2)
    }
}
