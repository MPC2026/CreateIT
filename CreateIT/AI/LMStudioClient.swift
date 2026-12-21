import Foundation

/// Client for any local LLM server that speaks an OpenAI-compatible API.
/// Works with LM Studio, Ollama (`/v1`), llama.cpp server, Jan, LocalAI, and
/// anything else exposing `/models` + `/chat/completions`. LM Studio's native
/// API (`/api/v1`) is also supported and detected automatically.
struct LMStudioClient {

    struct Model: Identifiable, Hashable, Decodable, Encodable {
        let id: String
        let displayName: String
    }

    enum ClientError: LocalizedError {
        case badURL
        case server(String)
        case empty

        var errorDescription: String? {
            switch self {
            case .badURL: return "The server URL is invalid."
            case .server(let msg): return msg
            case .empty: return "The model returned an empty response."
            }
        }
    }

    /// Base URL, e.g. "http://127.0.0.1:1234", "http://localhost:11434",
    /// or any remote OpenAI-compatible endpoint like
    /// "https://api.openai.com/v1" or "https://api.anthropic.com".
    var baseURL: String

    /// Optional API key sent as `Authorization: Bearer <key>`. Blank is fine
    /// for servers that don't require one (LM Studio, Ollama, etc.).
    var apiKey: String = ""

    private func endpoint(_ path: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: trimmed + path) else { throw ClientError.badURL }
        return url
    }

    /// Applies the auth header when an API key is set.
    private func applyAuth(_ request: inout URLRequest) {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    }

    /// Resolves the API base path. Prefers `/v1` (OpenAI-compatible, used by
    /// Ollama and most servers) but keeps LM Studio's native `/api/v1` when
    /// the user already pointed at it.
    private func apiEndpoint(_ path: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var apiBase = trimmed
        if !apiBase.hasSuffix("/v1") && !apiBase.hasSuffix("/api/v1") {
            apiBase = trimmed + "/v1"
        }
        guard let url = URL(string: apiBase + path) else { throw ClientError.badURL }
        return url
    }

    // MARK: Models

    /// Lists models from the server. Tries OpenAI-compatible `/v1/models`
    /// first (`{"data": [...]}`), then falls back to LM Studio's native
    /// `/api/v1/models` (`{"models": [...]}` with loaded instances).
    func listModels() async throws -> [Model] {
        // Try OpenAI-compatible endpoint first.
        if let models = try? await openAIModels(), !models.isEmpty { return models }

        // Fall back to LM Studio native API.
        let url = try lmStudioNativeEndpoint("/models")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        applyAuth(&request)
        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.validate(response, data)

        struct ModelsResponse: Decodable {
            struct Entry: Decodable {
                struct LoadedInstance: Decodable {
                    let id: String
                }

                let key: String
                let display_name: String
                let loaded_instances: [LoadedInstance]
            }
            let models: [Entry]
        }

        do {
            let decoded = try JSONDecoder().decode(ModelsResponse.self, from: data)
            return decoded.models.flatMap { model in
                model.loaded_instances.map {
                    Model(id: $0.id, displayName: model.display_name)
                }
            }
        } catch {
            // If both formats fail, try a generic OpenAI-style decode.
            return (try? await openAIModels()) ?? []
        }
    }

    private func openAIModels() async throws -> [Model]? {
        let url = try apiEndpoint("/models")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        applyAuth(&request)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return nil
        }

        struct ModelsResponse: Decodable {
            struct ModelInfo: Decodable {
                let id: String
                let object: String?
                let created: Int64?
                let owned_by: String?
            }
            let data: [ModelInfo]
        }

        guard let decoded = try? JSONDecoder().decode(ModelsResponse.self, from: data) else {
            return nil
        }

        return decoded.data.map { model in
            Model(id: model.id, displayName: model.id)
        }
    }

    private func lmStudioNativeEndpoint(_ path: String) throws -> URL {
        let trimmed = baseURL.trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var apiBase = trimmed
        if !apiBase.hasSuffix("/api/v1") {
            if apiBase.hasSuffix("/v1") {
                apiBase = String(apiBase.dropLast(3)) + "/api/v1"
            } else {
                apiBase = trimmed + "/api/v1"
            }
        }
        guard let url = URL(string: apiBase + path) else { throw ClientError.badURL }
        return url
    }

    // MARK: Chat

    /// Sends a chat completion request and returns the assistant's text.
    func complete(
        model: String,
        system: String,
        user: String,
        temperature: Double = 0.8,
        maxTokens: Int = 700
    ) async throws -> String {
        let url = try apiEndpoint("/chat/completions")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120
        applyAuth(&request)

        var payload: [String: Any] = [
            "model": model,
            "temperature": temperature,
            "max_tokens": maxTokens,
            "stream": false,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
        ]
        // Reasoning models (DeepSeek-R1, QwQ, etc.) otherwise emit their
        // chain-of-thought as the visible answer. Ask servers that support
        // these switches to keep thinking out of the response; servers that
        // ignore unknown fields are unaffected.
        payload["reasoning_effort"] = "none"
        payload["thinking"] = ["type": "disabled"]
        payload["enable_thinking"] = false
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        try Self.validate(response, data)

        if let text = Self.extractText(from: data)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty
        {
            return text
        }
        throw ClientError.empty
    }

    // MARK: Helpers

    private static func validate(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ClientError.server("Server returned \(http.statusCode). \(body)")
        }
    }

    private static func extractText(from data: Data) -> String? {
        if let plain = String(data: data, encoding: .utf8) {
            let trimmed = plain.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.first != "{", trimmed.first != "[" {
                return trimmed
            }
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            return String(data: data, encoding: .utf8)
        }

        return extractText(from: json)
    }

    private static func extractText(from object: Any) -> String? {
        if let string = object as? String {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        if let array = object as? [Any] {
            for item in array {
                if let text = extractText(from: item) {
                    return text
                }
            }
            return nil
        }

        guard let dict = object as? [String: Any] else { return nil }

        if let choices = dict["choices"] as? [Any] {
            for choice in choices {
                if let text = extractChoiceText(choice) {
                    return text
                }
            }
        }

        if let message = dict["message"] {
            if let text = extractMessageText(message) {
                return text
            }
        }

        if let text = preferredText(in: dict) {
            return text
        }

        return nil
    }

    private static func extractChoiceText(_ object: Any) -> String? {
        guard let dict = object as? [String: Any] else {
            return extractText(from: object)
        }

        if let message = dict["message"], let text = extractMessageText(message) {
            return text
        }

        if let delta = dict["delta"], let text = extractMessageText(delta) {
            return text
        }

        if let text = preferredText(in: dict) {
            return text
        }

        return nil
    }

    private static func extractMessageText(_ object: Any) -> String? {
        guard let dict = object as? [String: Any] else {
            return extractText(from: object)
        }

        if let text = preferredText(in: dict) {
            return text
        }

        return nil
    }

    private static func preferredText(in dict: [String: Any]) -> String? {
        // NOTE: reasoning_content is deliberately NOT used — reasoning
        // models put their chain-of-thought there, and surfacing it made
        // the app return the model's internal monologue instead of the
        // answer. Only real answer fields are accepted.
        let prioritizedKeys = [
            "content",
            "text",
            "output_text",
        ]

        for key in prioritizedKeys {
            if let value = value(for: key, in: dict), let text = extractText(from: value) {
                return text
            }
        }

        for (key, value) in dict {
            let normalized = normalizeKey(key)
            if normalized == "content" || normalized == "text" || normalized == "outputtext"
            {
                if let text = extractText(from: value) {
                    return text
                }
            }
        }

        return nil
    }

    private static func value(for key: String, in dict: [String: Any]) -> Any? {
        if let value = dict[key] { return value }
        let normalized = normalizeKey(key)
        return dict.first(where: { normalizeKey($0.key) == normalized })?.value
    }

    private static func normalizeKey(_ key: String) -> String {
        key
            .lowercased()
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: " ", with: "")
    }
}

// MARK: - Client Protocol (kept for compatibility)

protocol ClientProtocol {
    associatedtype ModelType: Identifiable & Hashable
    var baseURL: String { get }
    func listModels() async throws -> [ModelType]
    func complete(model: String, system: String, user: String, temperature: Double, maxTokens: Int) async throws -> String
}

extension LMStudioClient: ClientProtocol {
    typealias ModelType = LMStudioClient.Model
}