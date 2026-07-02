import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: InventoryStore
    @State private var isIdentifying = false
    @State private var lastError: String?

    var body: some View {
        VStack(spacing: 0) {
            ScannerView(
                onCodeRecognized: { payload, source in
                    store.addBarcode(payload, source: source)
                },
                onManualCapture: { photo in
                    Task { await identify(photo) }
                }
            )
            .overlay(alignment: .top) {
                if isIdentifying {
                    Label("Asking vision agent…", systemImage: "sparkles")
                        .padding(8)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.top, 8)
                }
            }
            .frame(maxHeight: .infinity)

            InventoryListView()
                .frame(height: 240)
        }
        .alert("Vision agent error", isPresented: .constant(lastError != nil), actions: {
            Button("OK") { lastError = nil }
        }, message: {
            Text(lastError ?? "")
        })
    }

    private func identify(_ photo: UIImage) async {
        isIdentifying = true
        defer { isIdentifying = false }
        do {
            let description = try await VisionAgentClient.identify(image: photo)
            store.addVisionAgentResult(description: description, thumbnail: photo)
        } catch {
            lastError = "\(error)"
        }
    }
}

private struct InventoryListView: View {
    @EnvironmentObject private var store: InventoryStore

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Scanned items (\(store.items.count))")
                    .font(.headline)
                Spacer()
                Button("Clear") { store.clear() }
                    .font(.footnote)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            List(store.items) { item in
                ItemRow(item: item)
                    .contentShape(Rectangle())
                    .onTapGesture { store.enrich(item) }
            }
            .listStyle(.plain)
        }
        .background(.regularMaterial)
    }
}

/// A single scanned-item row. Barcode/QR rows are tappable to fetch product
/// details; the enrichment state (loading / loaded / failed) renders inline.
private struct ItemRow: View {
    let item: InventoryItem

    private var isCoded: Bool { item.code != nil }

    var body: some View {
        HStack(spacing: 12) {
            if let thumbnail = item.thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                Image(systemName: item.source == .qr ? "qrcode" : "barcode")
                    .frame(width: 40, height: 40)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.product?.title ?? item.code ?? item.description ?? "Unknown")
                    .font(.subheadline)
                    .lineLimit(2)

                if let product = item.product {
                    Text(productSubtitle(product))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(item.source.rawValue)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()
            trailingAccessory
        }
    }

    @ViewBuilder
    private var trailingAccessory: some View {
        switch item.lookupState {
        case .loading:
            ProgressView()
        case .failed(let message):
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
                .help(message)
        case .loaded:
            EmptyView()
        case .idle:
            if isCoded {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func productSubtitle(_ product: ProductDetails) -> String {
        var parts: [String] = []
        if let brand = product.brand { parts.append(brand) }
        if let category = product.category { parts.append(category) }
        parts.append("via \(product.source.rawValue)")
        return parts.joined(separator: " · ")
    }
}
