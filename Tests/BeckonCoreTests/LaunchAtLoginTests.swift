import Foundation
import Testing
@testable import BeckonCore

@MainActor
final class FakeLoginItemService: LoginItemService {
    var status: LoginItemStatus = .notRegistered
    var error: Error?
    private(set) var openedSettings = false

    func register() throws {
        if let error { throw error }
        status = .enabled
    }

    func unregister() throws {
        if let error { throw error }
        status = .notRegistered
    }

    func openSystemSettings() { openedSettings = true }
}

@MainActor
@Suite struct LaunchAtLoginTests {
    @Test func offByDefault() {
        let controller = LaunchAtLoginController(service: FakeLoginItemService())
        #expect(!controller.isOn)
        #expect(controller.approvalNote == nil)
    }

    @Test func turningItOnAndOffRegistersAndUnregisters() {
        let service = FakeLoginItemService()
        let controller = LaunchAtLoginController(service: service)

        controller.setOn(true)
        #expect(service.status == .enabled)
        #expect(controller.isOn)

        controller.setOn(false)
        #expect(service.status == .notRegistered)
        #expect(!controller.isOn)
    }

    @Test func aRegistrationHeldBackBySystemSettingsSaysWhereToApprove() {
        let service = FakeLoginItemService()
        service.status = .requiresApproval
        let controller = LaunchAtLoginController(service: service)

        #expect(controller.isOn)
        #expect(controller.approvalNote != nil)
        controller.openSystemSettings()
        #expect(service.openedSettings)
    }

    @Test func aFailureIsShownInPlainWords() {
        let service = FakeLoginItemService()
        service.error = NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not allowed."])
        let controller = LaunchAtLoginController(service: service)

        controller.setOn(true)

        #expect(!controller.isOn)
        #expect(controller.errorMessage == "Could not turn launch at login on: Not allowed.")
    }
}
