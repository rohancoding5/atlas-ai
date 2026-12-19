import Foundation

enum OllamaError: Error, LocalizedError {
    case unreachable
    case badResponse(Int)

    var errorDescription: String? {
        switch self {
        case .unreachable:
            return "Ollama isn't running. Open the Ollama app, or run setup from the menu bar icon."
        case .badResponse(let code):
            return "Ollama returned an error (HTTP \(code)). The model may not be installed yet."
        }
    }
}

struct ChatTurn: Codable {
    let role: String
    let content: String
    var imageBase64: String? = nil
}

struct PullProgress {
    let status: String
    let digest: String?
    let total: Int64?
    let completed: Int64?
}

struct OllamaClient {
    static let baseURL = URL(string: "http://127.0.0.1:11434")!

    static var options: [String: Any] { ["num_ctx": ModelCatalog.context] }

    static func streamChat(model: String, history: [ChatTurn], systemPrompt: String? = nil) -> AsyncThrowingStream<String, Error> {
        var messages: [[String: Any]] = history.map { turn in
            var m: [String: Any] = ["role": turn.role, "content": turn.content]
            if let img = turn.imageBase64 { m["images"] = [img] }
            return m
        }
        if let systemPrompt {
            messages.insert(["role": "system", "content": systemPrompt], at: 0)
        }
        let body: [String: Any] = ["model": model, "messages": messages, "stream": true, "keep_alive": "30m", "options": options]
        return stream(path: "api/chat", body: body) { (chunk: ChatChunk) in
            (chunk.message?.content ?? "", chunk.done ?? false)
        }
    }

    static func streamGenerate(model: String, prompt: String, imageBase64: String? = nil) -> AsyncThrowingStream<String, Error> {
        var body: [String: Any] = ["model": model, "prompt": prompt, "stream": true, "keep_alive": "30m", "options": options]
        if let imageBase64 { body["images"] = [imageBase64] }
        return stream(path: "api/generate", body: body) { (chunk: GenerateChunk) in
            (chunk.response ?? "", chunk.done ?? false)
        }
    }

    static func chat(model: String, history: [ChatTurn], systemPrompt: String? = nil) async throws -> String {
        var result = ""
        for try await piece in streamChat(model: model, history: history, systemPrompt: systemPrompt) {
            result += piece
        }
        return result
    }

    static func preload(model: String) async {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/generate"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 600
        request.httpBody = try? JSONSerialization.data(withJSONObject: [
            "model": model, "prompt": "", "stream": false, "keep_alive": "30m", "options": options,
        ])
        _ = try? await URLSession.shared.data(for: request)
    }

    static func json(model: String, system: String, prompt: String) async throws -> [String: Any] {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/generate"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60
        var opts = options
        opts["temperature"] = 0
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model, "system": system, "prompt": prompt, "format": "json",
            "stream": false, "keep_alive": "30m", "options": opts,
        ] as [String: Any])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw OllamaError.unreachable }
        guard http.statusCode == 200 else { throw OllamaError.badResponse(http.statusCode) }
        guard let outer = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = outer["response"] as? String,
              let inner = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return [:] }
        return inner
    }

    static func runningOnCPU() async -> Bool {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/ps"))
        request.timeoutInterval = 2.5
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let models = obj["models"] as? [[String: Any]] else { return false }
        return models.contains { ($0["size_vram"] as? Int ?? 1) == 0 }
    }

    static func installedModels() async -> [String]? {
        var request = URLRequest(url: baseURL.appendingPathComponent("api/tags"))
        request.timeoutInterval = 2.5
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let decoded = try? JSONDecoder().decode(TagsResponse.self, from: data) else {
            return nil
        }
        return decoded.models.map { $0.name }
    }

    static func hasModel(_ wanted: String, in installed: [String]) -> Bool {
        let normalized = wanted.contains(":") ? wanted : wanted + ":latest"
        return installed.contains { $0 == normalized || $0 == wanted }
    }

    static func pull(model: String) -> AsyncThrowingStream<PullProgress, Error> {
        let body: [String: Any] = ["model": model, "stream": true]
        return stream(path: "api/pull", body: body) { (chunk: PullChunk) in
            PullProgress(status: chunk.status ?? "", digest: chunk.digest, total: chunk.total, completed: chunk.completed)
        } isDone: { $0.status == "success" }
    }

    private static func stream<Chunk: Decodable, Output>(
        path: String,
        body: [String: Any],
        extract: @escaping (Chunk) -> Output,
        isDone: @escaping (Output) -> Bool
    ) -> AsyncThrowingStream<Output, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: baseURL.appendingPathComponent(path))
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

                    request.timeoutInterval = 900
                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else { throw OllamaError.unreachable }
                    guard http.statusCode == 200 else { throw OllamaError.badResponse(http.statusCode) }

                    let decoder = JSONDecoder()
                    for try await line in bytes.lines {
                        guard let data = line.data(using: .utf8), !data.isEmpty,
                              let chunk = try? decoder.decode(Chunk.self, from: data) else { continue }
                        let output = extract(chunk)
                        continuation.yield(output)
                        if isDone(output) { break }
                    }
                    continuation.finish()
                } catch let error as URLError where error.code == .cannotConnectToHost || error.code == .networkConnectionLost {
                    continuation.finish(throwing: OllamaError.unreachable)
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func stream<Chunk: Decodable>(
        path: String,
        body: [String: Any],
        extract: @escaping (Chunk) -> (String, Bool)
    ) -> AsyncThrowingStream<String, Error> {
        let raw: AsyncThrowingStream<(String, Bool), Error> = stream(path: path, body: body, extract: extract, isDone: { $0.1 })
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await (text, _) in raw where !text.isEmpty { continuation.yield(text) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

private struct ChatChunk: Decodable {
    struct Message: Decodable { let content: String? }
    let message: Message?
    let done: Bool?
}

private struct GenerateChunk: Decodable {
    let response: String?
    let done: Bool?
}

private struct PullChunk: Decodable {
    let status: String?
    let digest: String?
    let total: Int64?
    let completed: Int64?
}

private struct TagsResponse: Decodable {
    struct Model: Decodable { let name: String }
    let models: [Model]
}
