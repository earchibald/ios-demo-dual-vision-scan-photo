import Foundation

/// Shared plumbing for the Anthropic Messages API: key resolution, the POST,
/// and content-block helpers. Used by both `VisionAgentClient` (image → text)
/// and `ProductLookupClient` (UPC → structured details via web search).
enum AnthropicService {

    enum ServiceError: Error, LocalizedError {
        case missingAPIKey
        case badResponse
        case httpError(status: Int, body: String)

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                return "No Anthropic API key. Fill ANTHROPIC_API_KEY in Secrets.plist."
            case .badResponse:
                return "Unexpected response from the Anthropic API."
            case .httpError(let status, let body):
                return "Anthropic API error \(status): \(body)"
            }
        }
    }

    /// Resolves the key from `Secrets.plist` (bundled, gitignored) first, then
    /// the `ANTHROPIC_API_KEY` environment variable (Xcode scheme runs).
    static var apiKey: String? {
        if let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
           let dict = NSDictionary(contentsOf: url),
           let key = dict["ANTHROPIC_API_KEY"] as? String,
           !key.isEmpty {
            return key
        }
        if let key = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !key.isEmpty {
            return key
        }
        return nil
    }

    /// Sends a Messages API request body and returns the `content` block array.
    static func sendMessages(body: [String: Any]) async throws -> [[String: Any]] {
        guard let apiKey else { throw ServiceError.missingAPIKey }

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let bodyText = String(data: data, encoding: .utf8) ?? ""
            throw ServiceError.httpError(status: http.statusCode, body: bodyText)
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]]
        else {
            throw ServiceError.badResponse
        }
        return content
    }

    /// Concatenates all `text` blocks from a `content` array.
    static func joinedText(from content: [[String: Any]]) -> String {
        content
            .filter { $0["type"] as? String == "text" }
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
