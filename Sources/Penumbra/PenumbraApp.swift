import SwiftUI

@main
struct PenumbraApp: App {
    var body: some Scene {
        MenuBarExtra("Penumbra", systemImage: "circle.lefthalf.filled") {
            Button("Quit Penumbra") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
    }
}
