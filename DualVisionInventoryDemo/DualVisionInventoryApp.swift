import SwiftUI

@main
struct DualVisionInventoryApp: App {
    @StateObject private var store = InventoryStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
