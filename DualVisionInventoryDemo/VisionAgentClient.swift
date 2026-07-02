import Foundation
import UIKit

/// Sends a manually-captured photo (items with no barcode/QR) to a
/// multimodal Claude model for identification. Swap the model string
/// and prompt to match your actual inventory schema.
enum VisionAgentClient {

    static func identify(image: UIImage) async throws -> String {
        guard let jpegData = image.jpegData(compressionQuality: 0.7) else {
            throw AnthropicService.ServiceError.badResponse
        }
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

        let content = try await AnthropicService.sendMessages(body: body)
        let text = AnthropicService.joinedText(from: content)
        guard !text.isEmpty else { throw AnthropicService.ServiceError.badResponse }
        return text
    }
}
