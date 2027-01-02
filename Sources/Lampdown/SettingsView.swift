import SwiftUI

/// The settings window: schedule, quiet apps, open at login, and a reminder of the shortcuts.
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
                    Toggle("Turn red late at night", isOn: $shade.schedule.lateOn)
                    if shade.schedule.lateOn {
                        DatePicker("Red from", selection: time(\.late), displayedComponents: .hourAndMinute)
                        if !shade.schedule.lateFits { Text("Choose a time between From and Until.").foregroundStyle(.secondary) }
                    }
                }
            }
            Section {
                ForEach(shade.quietApps.sorted { $0.value < $1.value }, id: \.key) { id, name in
                    LabeledContent(name) {
                        Button("Remove") { shade.quietApps[id] = nil }.accessibilityLabel("Remove \(name)")
                    }
                }
                Menu("Add an open app") {
                    ForEach(Self.openApps(except: shade.quietApps), id: \.id) { app in
                        Button(app.name) { shade.quietApps[app.id] = app.name }
                    }
                }
            } header: {
                Text("Pause in these apps")
            } footer: {
                Text("The shade leaves every screen while one of these apps is in front. macOS can hide the App Store\u{2019}s purchase button under a shade, so it starts on the list.")
                    .foregroundStyle(.secondary)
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
        .frame(width: 420, height: 640)
    }

    /// Apps with a Dock icon that are open now, without Lampdown and those already listed.
    static func openApps(except listed: [String: String]) -> [(id: String, name: String)] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, app != .current, let id = app.bundleIdentifier, listed[id] == nil,
                  let name = app.localizedName else { return nil }
            return (id, name)
        }.sorted { $0.name < $1.name }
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
