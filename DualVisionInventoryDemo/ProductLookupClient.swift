import Foundation

/// Turns a scanned UPC/EAN code into structured product details.
///
/// Two-tier strategy:
///  1. **Deterministic** — the free upcitemdb trial endpoint. Fast, no LLM,
///     no cost. Most retail barcodes resolve here.
///  2. **Fallback** — Claude with the server-side web-search tool, seeded from
///     eandata.com. Handles codes upcitemdb doesn't know.
enum ProductLookupClient {

    enum LookupError: Error, LocalizedError {
        case notFound
        case badResponse

        var errorDescription: String? {
            switch self {
            case .notFound:   return "No product found for this code."
            case .badResponse: return "Couldn't parse the product lookup response."
            }
        }
    }

    static func lookup(upc: String) async throws -> ProductDetails {
        if let deterministic = try await upcItemDB(upc: upc) {
            return deterministic
        }
        return try await claudeWebSearch(upc: upc)
    }

    // MARK: - Tier 1: deterministic database

    private static func upcItemDB(upc: String) async throws -> ProductDetails? {
        guard let encoded = upc.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.upcitemdb.com/prod/trial/lookup?upc=\(encoded)")
        else { return nil }

        let (data, response) = try await URLSession.shared.data(from: url)

        // Trial endpoint returns 404 for unknown codes and 429 when rate-limited;
        // treat both as "no deterministic answer" and fall through to Claude.
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            return nil
        }

        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let items = json["items"] as? [[String: Any]],
            let first = items.first
        else { return nil }

        let title = (first["title"] as? String).nonEmpty
        let brand = (first["brand"] as? String).nonEmpty
        let category = (first["category"] as? String).nonEmpty

        guard title != nil || brand != nil else { return nil }
        return ProductDetails(title: title, brand: brand, category: category, source: .upcitemdb)
    }

    // MARK: - Tier 2: Claude web-search fallback

    private static func claudeWebSearch(upc: String) async throws -> ProductDetails {
        let body: [String: Any] = [
            "model": "claude-sonnet-5",
            "max_tokens": 500,
            "tools": [[
                "type": "web_search_20260209",
                "name": "web_search",
                "max_uses": 5
            ]],
            "messages": [[
                "role": "user",
                "content": """
                Identify the retail product with barcode (UPC/EAN) \(upc).
                Start by checking https://eandata.com/lookup/\(upc) and then search the web to confirm.
                Respond with ONLY a JSON object and nothing else, in this exact shape:
                {"title": <string or null>, "brand": <string or null>, "category": <string or null>}
                Use null for any field you cannot determine. Do not include markdown fences or commentary.
                """
            ]]
        ]

        let content = try await AnthropicService.sendMessages(body: body)
        let text = AnthropicService.joinedText(from: content)

        guard let parsed = parseJSONObject(from: text) else {
            throw LookupError.badResponse
        }

        let title = (parsed["title"] as? String).nonEmpty
        let brand = (parsed["brand"] as? String).nonEmpty
        let category = (parsed["category"] as? String).nonEmpty

        guard title != nil || brand != nil else { throw LookupError.notFound }
        return ProductDetails(title: title, brand: brand, category: category, source: .claude)
    }

    /// Extracts the first `{ ... }` object from free text (Claude may wrap the
    /// JSON in prose or fences despite instructions) and parses it.
    private static func parseJSONObject(from text: String) -> [String: Any]? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end
        else { return nil }
        let slice = String(text[start...end])
        guard let data = slice.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}

private extension Optional where Wrapped == String {
    /// Collapses `nil`, empty, and whitespace-only strings to `nil`.
    var nonEmpty: String? {
        guard let self, !self.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return self
    }
}
