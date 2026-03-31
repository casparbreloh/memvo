import SwiftUI

struct MemoriesView: View {
    @Bindable var store: HomeStore
    @State private var deleteTarget: Memory?

    var body: some View {
        VStack(spacing: 0) {
            SearchField(placeholder: "Search memories", text: $store.memoriesSearch)

            Divider()
                .padding(.top, 4)

            Group {
                if store.isLoadingMemories && store.memories.isEmpty {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.memories.isEmpty {
                    ContentUnavailableView(
                        store.memoriesSearch.isEmpty ? "No memories" : "No results",
                        systemImage: store.memoriesSearch.isEmpty ? "brain" : "magnifyingglass",
                        description: Text(store.memoriesSearch.isEmpty ? "Facts extracted from your transcriptions will appear here." : "Try a different search term.")
                    )
                } else {
                    List {
                        ForEach(store.memories) { item in
                            MemoryRow(item: item)
                                .contextMenu {
                                    Button { copyText(item.text) } label: { Label("Copy", systemImage: "doc.on.doc") }
                                    Divider()
                                    Button(role: .destructive) { deleteTarget = item } label: { Label("Delete", systemImage: "trash") }
                                }
                        }

                        if store.memories.count < store.memoriesTotal {
                            Button("Load more") {
                                Task { await store.loadMoreMemories() }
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
        .onChange(of: store.memoriesSearch) { store.invalidateMemories() }
        .task(id: store.memoriesSearch) {
            try? await Task.sleep(for: .milliseconds(300))
            await store.loadMemories()
        }
        .alert("Delete memory?", isPresented: .init(
            get: { deleteTarget != nil },
            set: { if !$0 { deleteTarget = nil } }
        )) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                guard let target = deleteTarget else { return }
                Task { await store.deleteMemory(target) }
            }
        } message: {
            Text("This cannot be undone.")
        }
    }
}

private struct MemoryRow: View {
    let item: Memory

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.text)
                .font(.body)

            Text(formatRelativeTime(item.updatedAt))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 2)
    }
}
