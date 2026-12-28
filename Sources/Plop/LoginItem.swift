import ServiceManagement

/// Whether Plop opens at login, as shown in System Settings > General > Login Items.
/// macOS keeps the setting, so it's always read from there rather than stored.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func setEnabled(_ isEnabled: Bool) throws {
        // Registering fails when it was switched off in System Settings, which is where it has to go back on.
        let result = Result {
            if isEnabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        }
        if isEnabled, SMAppService.mainApp.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        } else {
            try result.get()
        }
    }
}
