import Foundation
import Testing
@testable import BeckonCore

@MainActor
final class FakeHotkeyService: HotkeyService {
    private(set) var registered: [HotkeyTarget: Hotkey] = [:]
    /// Hotkeys the fake refuses, and why.
    var refusals: [Hotkey: HotkeyFailure] = [:]
    private var onPress: (@MainActor (HotkeyTarget) -> Void)?

    func setPressHandler(_ handler: @escaping @MainActor (HotkeyTarget) -> Void) {
        onPress = handler
    }

    func register(_ hotkey: Hotkey, for target: HotkeyTarget) -> HotkeyFailure? {
        if let refusal = refusals[hotkey] { return refusal }
        registered[target] = hotkey
        return nil
    }

    func unregisterAll() {
        registered = [:]
    }

    /// Simulates the user pressing a registered hotkey.
    func press(_ hotkey: Hotkey) {
        guard let target = registered.first(where: { $0.value == hotkey })?.key else { return }
        onPress?(target)
    }
}

@MainActor
@Suite struct HotkeyControllerTests {
    let a = BluetoothDeviceID("id-A")
    let b = BluetoothDeviceID("id-B")
    let ctrlOptB = Hotkey(keyCode: 0x0B, modifiers: [.control, .option])
    let cmdShiftA = Hotkey(keyCode: 0x00, modifiers: [.command, .shift])

    func make(
        favourites: [BluetoothDeviceID],
        primary: BluetoothDeviceID? = nil,
        hotkeys: [HotkeyTarget: Hotkey] = [:]
    ) -> (HotkeyController, FakeHotkeyService, InMemoryPreferencesStore, CallBackLog) {
        let service = FakeHotkeyService()
        let store = InMemoryPreferencesStore(favourites: favourites, primary: primary)
        store.hotkeys = hotkeys
        let log = CallBackLog()
        let controller = HotkeyController(service: service, store: store) { log.ids.append($0) }
        return (controller, service, store, log)
    }

    @Test func noHotkeyIsRegisteredByDefault() {
        let (controller, service, _, _) = make(favourites: [a], primary: a)
        controller.start()
        #expect(service.registered.isEmpty)
        #expect(controller.hotkeys.isEmpty)
    }

    @Test func primaryHotkeyCallsBackWhicheverDeviceIsPrimary() {
        let (controller, service, store, log) = make(favourites: [a, b], primary: a)
        controller.start()
        controller.set(ctrlOptB, for: .primary)

        service.press(ctrlOptB)
        store.primary = b
        service.press(ctrlOptB)

        #expect(log.ids == [a, b])
        #expect(store.hotkeys == [.primary: ctrlOptB])
    }

    @Test func primaryHotkeyDoesNothingWithoutAPrimary() {
        let (controller, service, _, log) = make(favourites: [a], hotkeys: [.primary: ctrlOptB])
        controller.start()
        service.press(ctrlOptB)
        #expect(log.ids.isEmpty)
    }

    @Test func favouriteHotkeyCallsBackThatFavourite() {
        let (controller, service, _, log) = make(favourites: [a, b], primary: a)
        controller.start()
        controller.set(cmdShiftA, for: .device(b))
        service.press(cmdShiftA)
        #expect(log.ids == [b])
    }

    @Test func storedHotkeysAreRegisteredAtStart() {
        let (controller, service, _, _) = make(
            favourites: [a], primary: a,
            hotkeys: [.primary: ctrlOptB, .device(a): cmdShiftA]
        )
        controller.start()
        #expect(service.registered == [.primary: ctrlOptB, .device(a): cmdShiftA])
    }

    @Test func aHotkeyTheSystemRefusesShowsWhyAndStaysSaved() {
        let (controller, service, store, _) = make(favourites: [a], primary: a)
        service.refusals[ctrlOptB] = .inUseByAnotherApp
        controller.start()

        controller.set(ctrlOptB, for: .primary)

        #expect(controller.failures == [.primary: .inUseByAnotherApp])
        #expect(service.registered.isEmpty)
        #expect(store.hotkeys == [.primary: ctrlOptB])
    }

    @Test func aHotkeyRefusedAtLaunchShowsWhy() {
        let (controller, service, _, _) = make(favourites: [a], primary: a, hotkeys: [.primary: ctrlOptB])
        service.refusals[ctrlOptB] = .reservedBySystem
        controller.start()
        #expect(controller.failures == [.primary: .reservedBySystem])
    }

    @Test func aHotkeyBeckonAlreadyUsesIsRefusedAndNotSaved() {
        let (controller, _, store, _) = make(favourites: [a, b], primary: a, hotkeys: [.primary: ctrlOptB])
        controller.start()

        controller.set(ctrlOptB, for: .device(b))

        #expect(controller.refusals == [.device(b): .usedByBeckon(.primary)])
        #expect(controller.failures.isEmpty)
        #expect(store.hotkeys == [.primary: ctrlOptB])
    }

    @Test func aShortcutWithoutCommandOptionOrControlIsRefused() {
        let (controller, service, store, _) = make(favourites: [a], primary: a)
        controller.start()

        controller.set(Hotkey(keyCode: 0x0B, modifiers: [.shift]), for: .primary)

        #expect(controller.refusals == [.primary: .needsModifier])
        #expect(service.registered.isEmpty)
        #expect(store.hotkeys.isEmpty)
    }

    @Test func twoSavedFavouritesWithTheSameHotkeyLeaveTheLaterOneNotWorking() {
        let (controller, service, _, _) = make(
            favourites: [a, b],
            hotkeys: [.device(a): cmdShiftA, .device(b): cmdShiftA]
        )
        controller.start()
        #expect(service.registered == [.device(a): cmdShiftA])
        #expect(controller.failures == [.device(b): .usedByBeckon(.device(a))])
    }

    @Test func aFunctionKeyAloneIsAllowed() {
        let f5 = Hotkey(keyCode: 0x60, modifiers: [])
        #expect(f5.isAllowed)
        #expect(!Hotkey(keyCode: 0x0B, modifiers: []).isAllowed)
    }

    @Test func clearingAHotkeyUnregistersIt() {
        let (controller, service, store, _) = make(favourites: [a], primary: a, hotkeys: [.primary: ctrlOptB])
        controller.start()

        controller.set(nil, for: .primary)

        #expect(service.registered.isEmpty)
        #expect(store.hotkeys.isEmpty)
    }

    @Test func removingAFavouriteDropsItsHotkey() {
        let (controller, service, store, _) = make(favourites: [a, b], hotkeys: [.device(b): cmdShiftA])
        controller.start()

        store.favourites = [a]
        controller.favouritesChanged()

        #expect(service.registered.isEmpty)
        #expect(store.hotkeys.isEmpty)
    }

    @Test func pausingForRecordingUnregistersEverythingUntilResumed() {
        let (controller, service, _, log) = make(favourites: [a], primary: a, hotkeys: [.primary: ctrlOptB])
        controller.start()

        controller.pause()
        service.press(ctrlOptB)
        #expect(service.registered.isEmpty)
        #expect(log.ids.isEmpty)

        controller.resume()
        #expect(service.registered == [.primary: ctrlOptB])
    }

    @Test func failureMessagesArePlain() {
        #expect(HotkeyFailure.reservedBySystem.message() == "macOS already uses this shortcut. Choose another.")
        #expect(HotkeyFailure.inUseByAnotherApp.message() == "Another app already uses this shortcut. Choose another.")
        #expect(HotkeyFailure.usedByBeckon(.primary).message(otherName: "the primary device")
            == "Already used for the primary device. Choose another.")
    }

    @Test func storedHotkeysSurviveAUserDefaultsRoundTrip() throws {
        let suite = "BeckonTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = UserDefaultsPreferencesStore(defaults: defaults)

        store.hotkeys = [.primary: ctrlOptB, .device(a): cmdShiftA]

        #expect(UserDefaultsPreferencesStore(defaults: defaults).hotkeys == [.primary: ctrlOptB, .device(a): cmdShiftA])
    }
}

@MainActor
final class CallBackLog {
    var ids: [BluetoothDeviceID] = []
}
