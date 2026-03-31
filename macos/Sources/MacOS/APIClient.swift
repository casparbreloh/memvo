import Foundation

struct Transcription: Codable, Identifiable {
    let id: Int
    let text: String
    let createdAt: String
}

struct Memory: Codable, Identifiable {
    let id: String
    let text: String
    let createdAt: String
    let updatedAt: String
}

struct ListResponse<T: Codable>: Codable {
    let data: [T]
    let total: Int
}

final class APIClient {
    static let shared = APIClient()

    private let baseURL: String = {
        let ws = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String ?? "ws://localhost:8787"
        return ws
            .replacingOccurrences(of: "wss://", with: "https://")
            .replacingOccurrences(of: "ws://", with: "http://")
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

    func transcriptions(query: String = "", limit: Int = 50, offset: Int = 0) async throws -> ListResponse<Transcription> {
        var components = URLComponents(string: "\(baseURL)/transcriptions")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "offset", value: "\(offset)"),
        ]
        if !query.isEmpty {
            components.queryItems?.append(URLQueryItem(name: "q", value: query))
        }
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        return try decoder.decode(ListResponse<Transcription>.self, from: data)
    }

    func deleteTranscription(_ id: Int) async throws {
        var request = URLRequest(url: URL(string: "\(baseURL)/transcriptions/\(id)")!)
        request.httpMethod = "DELETE"
        _ = try await URLSession.shared.data(for: request)
    }

    func memories(query: String = "", limit: Int = 50, offset: Int = 0) async throws -> ListResponse<Memory> {
        var components = URLComponents(string: "\(baseURL)/memories")!
        components.queryItems = [
            URLQueryItem(name: "limit", value: "\(limit)"),
            URLQueryItem(name: "offset", value: "\(offset)"),
        ]
        if !query.isEmpty {
            components.queryItems?.append(URLQueryItem(name: "q", value: query))
        }
        let (data, _) = try await URLSession.shared.data(from: components.url!)
        return try decoder.decode(ListResponse<Memory>.self, from: data)
    }

    func deleteMemory(_ id: String) async throws {
        var request = URLRequest(url: URL(string: "\(baseURL)/memories/\(id)")!)
        request.httpMethod = "DELETE"
        _ = try await URLSession.shared.data(for: request)
    }
}
