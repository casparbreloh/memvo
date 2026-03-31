import Foundation

@Observable
final class HomeStore {
    var transcriptions: [Transcription] = []
    var transcriptionsTotal = 0
    var transcriptionsSearch = ""
    var isLoadingTranscriptions = false

    var memories: [Memory] = []
    var memoriesTotal = 0
    var memoriesSearch = ""
    var isLoadingMemories = false

    func loadTranscriptions() async {
        isLoadingTranscriptions = true
        do {
            let response = try await APIClient.shared.transcriptions(query: transcriptionsSearch)
            transcriptions = response.data
            transcriptionsTotal = response.total
        } catch {}
        isLoadingTranscriptions = false
    }

    func loadMoreTranscriptions() async {
        do {
            let response = try await APIClient.shared.transcriptions(
                query: transcriptionsSearch, offset: transcriptions.count
            )
            transcriptions.append(contentsOf: response.data)
        } catch {}
    }

    func deleteTranscription(_ item: Transcription) async {
        do {
            try await APIClient.shared.deleteTranscription(item.id)
            transcriptions.removeAll { $0.id == item.id }
            transcriptionsTotal -= 1
        } catch {}
    }

    func invalidateTranscriptions() {
        transcriptions = []
        transcriptionsTotal = 0
    }

    func loadMemories() async {
        isLoadingMemories = true
        do {
            let response = try await APIClient.shared.memories(query: memoriesSearch)
            memories = response.data
            memoriesTotal = response.total
        } catch {}
        isLoadingMemories = false
    }

    func loadMoreMemories() async {
        do {
            let response = try await APIClient.shared.memories(
                query: memoriesSearch, offset: memories.count
            )
            memories.append(contentsOf: response.data)
        } catch {}
    }

    func deleteMemory(_ item: Memory) async {
        do {
            try await APIClient.shared.deleteMemory(item.id)
            memories.removeAll { $0.id == item.id }
            memoriesTotal -= 1
        } catch {}
    }

    func invalidateMemories() {
        memories = []
        memoriesTotal = 0
    }
}
