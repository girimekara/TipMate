import SwiftUI

@main
struct TipMateApp: App {
    @StateObject private var store = StoreManager()
    @StateObject private var history = HistoryStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(history)
        }
    }
}
