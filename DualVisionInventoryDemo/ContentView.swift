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
                    VStack(alignment: .leading) {
                        Text(item.code ?? item.description ?? "Unknown")
                            .font(.subheadline)
                            .lineLimit(2)
                        Text(item.source.rawValue)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.plain)
        }
        .background(.regularMaterial)
    }
}
