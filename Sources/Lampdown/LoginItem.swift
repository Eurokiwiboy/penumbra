import ServiceManagement

/// Launch at login through SMAppService. The system shows it under Login Items.
@MainActor
final class LoginItem: ObservableObject {
    @Published private(set) var enabled = SMAppService.mainApp.status == .enabled
    @Published private(set) var lastError: String?

    /// The user can change this in System Settings, so read it again when the settings window opens.
    func refresh() { enabled = SMAppService.mainApp.status == .enabled }

    func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            lastError = nil
        } catch {
            // requiresApproval means macOS wants the user to switch it on in System Settings, Login Items.
            let st = SMAppService.mainApp.status
            lastError = st == .requiresApproval
                ? "Allow Lampdown in System Settings, General, Login Items."
                : "\(error.localizedDescription) (status \(st.rawValue))"
            if st == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        }
        enabled = SMAppService.mainApp.status == .enabled
    }
}
