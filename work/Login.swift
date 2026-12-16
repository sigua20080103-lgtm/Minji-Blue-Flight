import Foundation
import ServiceManagement

/// Always read the system's setting, including changes made in System Settings.
enum Login {
    static var enabled: Bool { SMAppService.mainApp.status == .enabled }
    static var pending: Bool { SMAppService.mainApp.status == .requiresApproval }

    private enum LoginError: LocalizedError {
        case approval, unavailable
        var errorDescription: String? {
            switch self {
            case .approval:
                return "请在「系统设置 → 通用 → 登录项与扩展」中允许 Minji 登录时启动。"
            case .unavailable:
                return "macOS 尚未确认登录项变更。请检查 Minji 的安装位置和登录项设置。"
            }
        }
    }

    static func set(_ enable: Bool) throws {
        let service = SMAppService.mainApp
        if enable {
            if service.status == .enabled { return }
            if service.status == .requiresApproval { throw LoginError.approval }
            do {
                try service.register()
            } catch {
                if service.status == .requiresApproval { throw LoginError.approval }
                throw error
            }
            if service.status == .requiresApproval { throw LoginError.approval }
            guard service.status == .enabled else { throw LoginError.unavailable }
        } else {
            guard service.status == .enabled || service.status == .requiresApproval else { return }
            try service.unregister()
            guard service.status != .enabled else { throw LoginError.unavailable }
        }
    }

    private static var statusName: String {
        switch SMAppService.mainApp.status {
        case .enabled: return "enabled"
        case .requiresApproval: return "requiresApproval"
        case .notRegistered: return "notRegistered"
        case .notFound: return "notFound"
        @unknown default: return "unknown"
        }
    }

    /// Invoke before creating NSApplication. Normal launches never change registration.
    static func handleCommand() {
        let args = CommandLine.arguments.dropFirst()
        guard args.count == 1, let command = args.first,
              command == "--login-status" || command == "--enable-login" else { return }
        do {
            if command == "--enable-login" { try set(true) }
            print("login=\(statusName)")
            exit(EXIT_SUCCESS)
        } catch {
            print("login=\(statusName)")
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(pending ? 2 : EXIT_FAILURE)
        }
    }
}
