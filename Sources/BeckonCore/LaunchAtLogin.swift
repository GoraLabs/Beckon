import Foundation
import Observation
import ServiceManagement
import os

/// Whether the app is registered to open at login.
public enum LoginItemStatus: Hashable, Sendable {
    case notRegistered
    case enabled
    /// Registered, but the user has turned it off in System Settings.
    case requiresApproval
    case notFound
}

/// Registers the app to open at login. The real implementation uses
/// `SMAppService.mainApp`; tests use a fake.
@MainActor
public protocol LoginItemService: AnyObject {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    func openSystemSettings()
}

/// `LoginItemService` for the app itself, through `SMAppService.mainApp`.
@MainActor
public final class MainAppLoginItemService: LoginItemService {
    public init() {}

    public var status: LoginItemStatus {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered: .notRegistered
        case .notFound: .notFound
        @unknown default: .notFound
        }
    }

    public func register() throws { try SMAppService.mainApp.register() }
    public func unregister() throws { try SMAppService.mainApp.unregister() }
    public func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

/// The launch at login switch. Off until the user turns it on.
@MainActor
@Observable
public final class LaunchAtLoginController {
    public private(set) var status: LoginItemStatus
    /// The last error, in plain words, or nil.
    public private(set) var errorMessage: String?

    private let service: any LoginItemService
    @ObservationIgnored
    private let logger = Logger(subsystem: "com.goralabs.Beckon", category: "login")

    public init(service: any LoginItemService) {
        self.service = service
        self.status = service.status
    }

    /// On when registered, including when System Settings is holding it back.
    public var isOn: Bool { status == .enabled || status == .requiresApproval }

    /// A note for the settings window when the system needs the user's approval.
    public var approvalNote: String? {
        status == .requiresApproval
            ? "Beckon is turned off in System Settings. Turn it on under General, Login Items."
            : nil
    }

    /// Reads the status again; the user may have changed it in System Settings.
    public func refresh() {
        status = service.status
    }

    public func setOn(_ on: Bool) {
        errorMessage = nil
        do {
            if on { try service.register() } else { try service.unregister() }
        } catch {
            logger.notice("login item change failed: \(error.localizedDescription, privacy: .public)")
            errorMessage = "Could not turn launch at login \(on ? "on" : "off"): \(error.localizedDescription)"
        }
        refresh()
    }

    public func openSystemSettings() {
        service.openSystemSettings()
    }
}
