import SwiftUI

@main
struct KurdEditApp: App {
    @StateObject private var draftStore = DraftStore.shared

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(draftStore)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.906, green: 0.957, blue: 0.420))
        }
    }
}
