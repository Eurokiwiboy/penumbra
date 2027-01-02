import SwiftUI

/// The settings window: schedule, open at login, and a reminder of the shortcuts.
struct SettingsView: View {
    @ObservedObject var shade: Shade
    @ObservedObject var login: LoginItem

    static let shortcuts = [("Dimmer", "⌃⌥⌘↓"), ("Brighter", "⌃⌥⌘↑"), ("On or off", "⌃⌥⌘S"), ("Clear the shade", "⌃⌥⌘0"), ("Show the panel", "⌃⌥⌘P")]

    var body: some View {
        Form {
            Section("Schedule") {
                Toggle("Turn the shade on and off by time", isOn: $shade.schedule.enabled)
                if shade.schedule.enabled {
                    DatePicker("From", selection: time(\.start), displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: time(\.end), displayedComponents: .hourAndMinute)
                    if !shade.schedule.isUsable { Text("Choose two different times.").foregroundStyle(.secondary) }
                }
            }
            Section("General") {
                Toggle("Open at login", isOn: Binding(get: { login.enabled }, set: { login.set($0) }))
                if let e = login.lastError { Text(e).foregroundStyle(.red) }
            }
            Section {
                ForEach(Self.shortcuts, id: \.0) { name, keys in LabeledContent(name, value: keys) }
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("Hold Control, Option and Command, then press the last key. Lampdown \(Self.version) has no network code and collects no data.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .tint(.orange)
        .frame(width: 420, height: 560)
    }

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    /// A minute of the day as the date the picker needs.
    private func time(_ path: WritableKeyPath<Schedule, Int>) -> Binding<Date> {
        Binding(get: {
            let m = shade.schedule[keyPath: path]
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        }, set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            shade.schedule[keyPath: path] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        })
    }
}
