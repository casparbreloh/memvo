import SwiftUI

struct HomeView: View {
    @State private var store = HomeStore()

    var body: some View {
        TabView {
            Tab("Transcriptions", systemImage: "text.bubble") {
                TranscriptionsView(store: store)
            }

            Tab("Memories", systemImage: "brain") {
                MemoriesView(store: store)
            }

            Tab("Settings", systemImage: "gear") {
                SettingsView()
            }
        }
        .tabViewStyle(.tabBarOnly)
    }
}
