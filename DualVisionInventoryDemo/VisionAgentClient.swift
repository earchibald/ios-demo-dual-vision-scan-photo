import Foundation
import UIKit

/// Sends a manually-captured photo (items with no barcode/QR) to a
/// multimodal Claude model for identification. Swap the model string
/// and prompt to match your actual inventory schema.
enum VisionAgentClient {

    enum ClientError: Error {
        case missingAPIKey
        case badResponse
    }

    /// Resolves the key from, in order:
    ///   1. `Secrets.plist` bundled in the app (works when launched by tapping
    ///      the icon on-device — this file is gitignored; copy it from
    ///      `Secrets.example.plist` and fill in your key).
    ///   2. The `ANTHROPIC_API_KEY` environment variable (convenient when
    ///      launching from Xcode via a scheme env var).
    /// For a shipped app, proxy this call through your own backend instead
    /// of embedding a key in the client at all.
    private static var apiKey: String? {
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

    static func identify(image: UIImage) async throws -> String {
        guard let apiKey else { throw ClientError.missingAPIKey }
        guard let jpegData = image.jpegData(compressionQuality: 0.7) else { throw ClientError.badResponse }
        let base64Image = jpegData.base64EncodedString()

        let body: [String: Any] = [
            "model": "claude-sonnet-5",
            "max_tokens": 300,
            "messages": [[
                "role": "user",
                "content": [
                    [
                        "type": "image",
                        "source": [
                            "type": "base64",
                            "media_type": "image/jpeg",
                            "data": base64Image
                        ]
                    ],
                    [
                        "type": "text",
                        "text": """
                        This is a photo of an inventory item with no readable barcode or QR code. \
                        In one short sentence, identify what it is as specifically as you can \
                        (brand, product type, distinguishing features). Respond with only that sentence.
                        """
                    ]
                ]
            ]]
        ]

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, _) = try await URLSession.shared.data(for: request)
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]],
            let text = content.first(where: { $0["type"] as? String == "text" })?["text"] as? String
        else {
            throw ClientError.badResponse
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
