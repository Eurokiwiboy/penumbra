import SwiftUI

@main
struct PenumbraApp: App {
    @StateObject private var shade = Shade()

    var body: some Scene {
        MenuBarExtra("Penumbra", systemImage: "circle.lefthalf.filled") {
            Toggle("Shade on", isOn: $shade.isOn)
            Text("Dim \(Int((shade.level * 100).rounded())) %")
            Slider(value: $shade.level, in: 0...0.9, step: 0.05)
                .frame(width: 180)
                .padding(.horizontal)
            Divider()
            Button("Quit Penumbra") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.window)
    }
}
