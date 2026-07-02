import Foundation
import UIKit

enum ScanSource: String {
    case barcode   // UPC / EAN / etc via DataScannerViewController live detection
    case qr        // QR code via DataScannerViewController live detection
    case visionAgent // No machine-readable code — identified by the vision agent
}

/// Where a set of product details came from, so the UI can show provenance.
enum LookupSource: String {
    case upcitemdb   // deterministic UPC/EAN database lookup
    case claude      // Claude vision/web-search fallback
}

/// Structured product identification resolved from a scanned code.
struct ProductDetails {
    let title: String?
    let brand: String?
    let category: String?
    let source: LookupSource
}

/// Tracks the async product-lookup lifecycle for a single item.
enum LookupState: Equatable {
    case idle
    case loading
    case loaded
    case failed(String)
}

struct InventoryItem: Identifiable {
    let id = UUID()
    let timestamp = Date()
    let source: ScanSource
    let code: String?          // populated for .barcode / .qr
    let description: String?   // populated for .visionAgent (and optionally enriched later for barcodes)
    let thumbnail: UIImage?    // populated for .visionAgent captures
    var product: ProductDetails? = nil   // populated once a barcode/QR is enriched
    var lookupState: LookupState = .idle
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

    /// Resolves product details for a scanned code on demand (tap-to-enrich).
    /// Deterministic UPC lookup first, Claude web-search fallback second —
    /// see `ProductLookupClient`.
    func enrich(_ item: InventoryItem) {
        guard let code = item.code,
              let index = items.firstIndex(where: { $0.id == item.id }),
              items[index].lookupState != .loading,
              items[index].product == nil
        else { return }

        items[index].lookupState = .loading
        let id = item.id

        Task { @MainActor in
            do {
                let details = try await ProductLookupClient.lookup(upc: code)
                guard let i = items.firstIndex(where: { $0.id == id }) else { return }
                items[i].product = details
                items[i].lookupState = .loaded
            } catch {
                guard let i = items.firstIndex(where: { $0.id == id }) else { return }
                items[i].lookupState = .failed(error.localizedDescription)
            }
        }
    }
}
