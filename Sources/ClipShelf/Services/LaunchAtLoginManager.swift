import AppKit
import Foundation
import ServiceManagement

enum LaunchAtLoginStatus: Equatable {
    case disabled
    case enabledLoginItem
    case enabledLaunchAgent
    case requiresApproval

    var isEnabled: Bool {
        switch self {
        case .enabledLoginItem, .enabledLaunchAgent:
            return true
        case .disabled, .requiresApproval:
            return false
        }
    }

    var descriptionText: String {
        switch self {
        case .disabled:
            return "Off — ClipShelf starts only when you open it."
        case .enabledLoginItem:
            return "On — starts automatically via macOS Login Items."
        case .enabledLaunchAgent:
            return "On — starts automatically via your user LaunchAgent."
        case .requiresApproval:
            return "Pending — approve ClipShelf in System Settings → Login Items."
        }
    }
}

enum LaunchAtLoginManager {
    private static let label = "com.clipshelf.app"

    private static var launchAgentsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }

    static var launchAgentURL: URL {
        launchAgentsDirectory.appendingPathComponent("\(label).plist")
    }

    private static var isInstalledInApplications: Bool {
        let path = Bundle.main.bundleURL.standardizedFileURL.path
        let userApps = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
            .standardizedFileURL.path
        return path.hasPrefix("/Applications/") || path.hasPrefix(userApps + "/")
    }

    static var status: LaunchAtLoginStatus {
        let smStatus = SMAppService.mainApp.status
        switch smStatus {
        case .enabled:
            return .enabledLoginItem
        case .requiresApproval:
            return .requiresApproval
        default:
            break
        }

        if FileManager.default.fileExists(atPath: launchAgentURL.path) {
            return .enabledLaunchAgent
        }
        return .disabled
    }

    static var isEnabled: Bool {
        status.isEnabled
    }

    @discardableResult
    static func setEnabled(_ enabled: Bool) -> (success: Bool, status: LaunchAtLoginStatus, errorMessage: String?) {
        if enabled {
            return enable()
        } else {
            return disable()
        }
    }

    private static func enable() -> (Bool, LaunchAtLoginStatus, String?) {
        // Prefer Apple's native SMAppService when installed in Applications
        if isInstalledInApplications {
            do {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
                let current = SMAppService.mainApp.status
                if current == .enabled {
                    try? removeLaunchAgent()
                    return (true, .enabledLoginItem, nil)
                }
                if current == .requiresApproval {
                    try? removeLaunchAgent()
                    return (true, .requiresApproval, nil)
                }
            } catch {
                // Fall back to user-level LaunchAgent for ad-hoc signed builds
            }
        }

        do {
            try writeLaunchAgent()
            return (true, .enabledLaunchAgent, nil)
        } catch {
            return (false, status, "Couldn't enable autostart: \(error.localizedDescription)")
        }
    }

    private static func disable() -> (Bool, LaunchAtLoginStatus, String?) {
        var firstError: String?

        let smStatus = SMAppService.mainApp.status
        if smStatus == .enabled || smStatus == .requiresApproval {
            do {
                try SMAppService.mainApp.unregister()
            } catch {
                firstError = error.localizedDescription
            }
        }

        do {
            try removeLaunchAgent()
        } catch {
            if firstError == nil {
                firstError = error.localizedDescription
            }
        }

        let current = status
        if let firstError, current.isEnabled {
            return (false, current, "Couldn't disable autostart: \(firstError)")
        }
        return (true, current, nil)
    }

    private static func writeLaunchAgent() throws {
        let fm = FileManager.default
        try fm.createDirectory(at: launchAgentsDirectory, withIntermediateDirectories: true)

        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension == "app" else {
            throw NSError(
                domain: label,
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Run ClipShelf.app (not the raw binary) to enable autostart."]
            )
        }

        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": ["/usr/bin/open", "-a", bundleURL.path],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "LimitLoadToSessionType": "Aqua"
        ]

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: launchAgentURL, options: .atomic)
    }

    private static func removeLaunchAgent() throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: launchAgentURL.path) {
            try fm.removeItem(at: launchAgentURL)
        }
    }

    static func openLoginItemsSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }
}
