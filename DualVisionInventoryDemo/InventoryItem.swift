import Foundation
import UIKit

enum ScanSource: String {
    case barcode   // UPC / EAN / etc via DataScannerViewController live detection
    case qr        // QR code via DataScannerViewController live detection
    case visionAgent // No machine-readable code — identified by the vision agent
}

struct InventoryItem: Identifiable {
    let id = UUID()
    let timestamp = Date()
    let source: ScanSource
    let code: String?          // populated for .barcode / .qr
    let description: String?   // populated for .visionAgent (and optionally enriched later for barcodes)
    let thumbnail: UIImage?    // populated for .visionAgent captures
}

@MainActor
final class InventoryStore: ObservableObject {
    @Published private(set) var items: [InventoryItem] = []

    /// Simple de-dupe window so a code sitting in frame for a few seconds
    /// doesn't spam the list with repeat detections.
    private var recentCodes: [String: Date] = [:]
    private let dedupeWindow: TimeInterval = 5

    func addBarcode(_ payload: String, source: ScanSource) {
        let now = Date()
        if let last = recentCodes[payload], now.timeIntervalSince(last) < dedupeWindow {
            return
        }
        recentCodes[payload] = now
        items.insert(InventoryItem(source: source, code: payload, description: nil, thumbnail: nil), at: 0)
    }

    func addVisionAgentResult(description: String, thumbnail: UIImage?) {
        items.insert(InventoryItem(source: .visionAgent, code: nil, description: description, thumbnail: thumbnail), at: 0)
    }

    func clear() {
        items.removeAll()
        recentCodes.removeAll()
    }
}
