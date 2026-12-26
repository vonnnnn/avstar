import SwiftUI

@main
struct CatTVApp: App {
    @StateObject private var store = SourceStore()
    @StateObject private var library = LibraryStore()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(library)
        }
    }
}
