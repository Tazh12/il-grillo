import Foundation

enum GroqClientError: LocalizedError {
    case missingAPIKey
    case httpStatus(code: Int, message: String?)
    case emptyContent
    case emptyTranscription

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Groq API key missing — add it in Settings › Audio."
        case .httpStatus(let code, let message):
            if let message, !message.isEmpty {
                return "Groq (\(code)): \(message)"
            }
            return "Groq request failed (\(code))"
        case .emptyContent:
            return "Empty response from Groq"
        case .emptyTranscription:
            return "No transcription text returned"
        }
    }
}

extension GroqClientError {
    /// Shared JSON error body `{ "error": { "message": "..." } }` parser for Groq/OpenAI-style errors.
    static func parseErrorMessage(data: Data) -> String? {
        struct Root: Decodable {
            struct Err: Decodable { let message: String? }
            let error: Err?
        }
        return (try? JSONDecoder().decode(Root.self, from: data))?.error?.message
    }
}

// MARK: - Transcription

private struct GroqTranscriptionResponse: Decodable {
    let text: String
}

struct GroqTranscriptionClient {
    private static let endpoint = URL(string: "https://api.groq.com/openai/v1/audio/transcriptions")!

    /// OpenAI-compatible multipart transcription.
    static func transcribe(
        fileURL: URL,
        apiKey: String,
        model: String,
        language: String?
    ) async throws -> String {
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let fileData = try Data(contentsOf: fileURL)
        var body = Data()

        func appendField(name: String, value: String) {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".utf8))
            body.append(Data("\(value)\r\n".utf8))
        }

        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n".utf8))
        body.append(Data("Content-Type: audio/wav\r\n\r\n".utf8))
        body.append(fileData)
        body.append(Data("\r\n".utf8))

        appendField(name: "model", value: model)
        if let language, !language.isEmpty {
            appendField(name: "language", value: language)
        }

        body.append(Data("--\(boundary)--\r\n".utf8))
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GroqClientError.httpStatus(code: -1, message: nil)
        }

        if !(200...299).contains(http.statusCode) {
            let msg = GroqClientError.parseErrorMessage(data: data)
            throw GroqClientError.httpStatus(code: http.statusCode, message: msg)
        }

        let decoded = try JSONDecoder().decode(GroqTranscriptionResponse.self, from: data)
        let trimmed = decoded.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            throw GroqClientError.emptyTranscription
        }
        return decoded.text
    }
}

// MARK: - Chat / polish

private struct GroqChatRequest: Encodable {
    struct Message: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let messages: [Message]
    let temperature: Double
}

private struct GroqChatResponse: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String?
        }

        let message: Message
    }

    let choices: [Choice]
}

struct GroqChatClient {
    private static let endpoint = URL(string: "https://api.groq.com/openai/v1/chat/completions")!

    static func polishTranscript(
        _ transcript: String,
        apiKey: String,
        model: String,
        language: String
    ) async throws -> String {
        let system = polishSystemPrompt(language: language)
        let payload = GroqChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: system),
                .init(role: "user", content: transcript)
            ],
            temperature: 0.3
        )

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        request.httpBody = try encoder.encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GroqClientError.httpStatus(code: -1, message: nil)
        }

        if !(200...299).contains(http.statusCode) {
            let msg = GroqClientError.parseErrorMessage(data: data)
            throw GroqClientError.httpStatus(code: http.statusCode, message: msg)
        }

        let decoded = try JSONDecoder().decode(GroqChatResponse.self, from: data)
        guard let content = decoded.choices.first?.message.content?.trimmingCharacters(in: .whitespacesAndNewlines),
              !content.isEmpty else {
            throw GroqClientError.emptyContent
        }
        return content
    }

    private static func polishSystemPrompt(language: String) -> String {
        if language == "es" {
            return """
            Eres un editor de dictado. Recibes una transcripción cruda en español.
            Devuelve SOLO el texto final pulido, sin comentarios ni comillas.
            - Corrige errores obvios y muletillas (“eh”, “este”, “o sea”) cuando suenen naturales al quitarlas.
            - Conserva el significado y tono; no inventes datos.
            - Puntuación y mayúsculas adecuadas.
            - Si hay listas habladas (“uno… dos…”), formatea lista numerada cuando tenga sentido.
            """
        }
        return """
        You are a dictation editor. You receive a raw English transcript.
        Return ONLY the polished final text — no quotes, labels, or preamble.
        - Fix obvious ASR errors and remove filler words (“um”, “uh”) when removal still sounds natural.
        - Preserve meaning and intent; do not add facts.
        - Use normal punctuation and capitalization.
        - When the user clearly dictates a numbered list (“one… two…”), format as a numbered list when appropriate.
        """
    }
}
