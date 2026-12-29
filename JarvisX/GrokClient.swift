import Foundation

enum GrokError: LocalizedError {
    case missingKey
    case keychain
    case badStatus(Int)
    case empty
    case playback
    case mic

    var errorDescription: String? {
        switch self {
        case .missingKey: "Add your xAI key in Settings."
        case .keychain: "The key could not be saved on this iPhone."
        case .badStatus(let code): "Grok didn't answer (\(code))."
        case .empty: "Grok returned an empty reply."
        case .playback: "The voice came back, but it would not play."
        case .mic: "The microphone is not available."
        }
    }
}

enum GrokClient {
    private static let model = "grok-4.5"
    private static let chatURL = URL(string: "https://api.x.ai/v1/chat/completions")!
    private static let ttsURL = URL(string: "https://api.x.ai/v1/tts")!

    static func complete(apiKey: String, system: String, history: [Turn], image: Data?) async throws -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GrokError.missingKey }

        var prior = history.filter { $0.role == .user || $0.role == .assistant }
        if prior.last?.role != .user {
            prior.append(Turn(role: .user, text: "Go on."))
        }
        let last = prior.removeLast()
        let question = String(last.text.prefix(2000))

        var messages: [[String: Any]] = [
            ["role": "system", "content": String(system.prefix(8000))]
        ]
        for turn in prior.suffix(8) {
            messages.append([
                "role": turn.role == .assistant ? "assistant" : "user",
                "content": String(turn.text.prefix(2000))
            ])
        }
        if let image, !image.isEmpty {
            let b64 = image.base64EncodedString()
            messages.append([
                "role": "user",
                "content": [
                    ["type": "text", "text": question],
                    ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(b64)"]]
                ]
            ])
        } else {
            messages.append(["role": "user", "content": question])
        }

        let body: [String: Any] = [
            "model": model,
            "messages": messages,
            "max_tokens": 280,
            "temperature": 0.6
        ]
        let data = try await send(url: chatURL, key: key, body: body, timeout: 30)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = json?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        let text = textFrom(message?["content"]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GrokError.empty }
        return text
    }

    static func cue(apiKey: String, system: String, topic: String, said: [String]) async throws -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GrokError.missingKey }
        let prior = said.suffix(8).map { "- \($0)" }.joined(separator: "\n")
        let avoid = prior.isEmpty ? "None yet." : prior
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": String(system.prefix(4000))],
                ["role": "user", "content": "Topic: \(topic)\nAlready said, do not repeat:\n\(avoid)\nGive the next spoken cue. One or two short sentences. No markdown."]
            ],
            "max_tokens": 80,
            "temperature": 0.8
        ]
        let data = try await send(url: chatURL, key: key, body: body, timeout: 25)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = json?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        let text = textFrom(message?["content"]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw GrokError.empty }
        return text
    }

    static func speak(apiKey: String, text: String, voiceID: String, speed: Double) async throws -> Data {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GrokError.missingKey }
        let spoken = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spoken.isEmpty else { throw GrokError.empty }
        let rate = min(1.4, max(0.75, speed))
        let body: [String: Any] = [
            "text": String(spoken.prefix(500)),
            "voice_id": voiceID,
            "language": "en",
            "speed": rate,
            "text_normalization": true
        ]
        let data = try await send(url: ttsURL, key: key, body: body, timeout: 25)
        guard !data.isEmpty else { throw GrokError.empty }
        return data
    }

    static func ping(apiKey: String) async throws {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw GrokError.missingKey }
        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": "Reply with exactly: Online."],
                ["role": "user", "content": "Status."]
            ],
            "max_tokens": 16,
            "temperature": 0
        ]
        _ = try await send(url: chatURL, key: key, body: body, timeout: 20)
    }

    private static func send(url: URL, key: String, body: [String: Any], timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200...299).contains(code) else { throw GrokError.badStatus(code) }
        return data
    }

    private static func textFrom(_ content: Any?) -> String {
        if let text = content as? String { return text }
        if let parts = content as? [[String: Any]] {
            return parts.compactMap { $0["text"] as? String }.joined()
        }
        return ""
    }
}
