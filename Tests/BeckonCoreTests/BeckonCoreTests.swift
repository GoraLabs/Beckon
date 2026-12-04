import Foundation
import Testing
@testable import BeckonCore

@Suite struct DeviceClassTests {
    @Test func headphonesAndHeadsetsAreHeadphones() {
        #expect(Fixtures.headphones.isHeadphone)
        #expect(Fixtures.headset.isHeadphone)
    }

    @Test func handsFreeIsNotAHeadphoneBecauseCarKitsUseIt() {
        #expect(!BluetoothDeviceClass(major: 0x04, minor: 0x02).isHeadphone)
        #expect(ConnectPolicy.refusal(for: Fixtures.device("Car", BluetoothDeviceClass(major: 0x04, minor: 0x02))) == .notAHeadphone)
    }

    @Test func inputDevicesAndOthersAreNotHeadphones() {
        #expect(!Fixtures.keyboard.isHeadphone)
        #expect(!Fixtures.mouse.isHeadphone)
        #expect(!Fixtures.phone.isHeadphone)
        #expect(!Fixtures.speaker.isHeadphone)
    }
}

@Suite struct ConnectPolicyTests {
    @Test func refusesEverythingButHeadphones() {
        #expect(ConnectPolicy.refusal(for: nil) == .notPaired)
        #expect(ConnectPolicy.refusal(for: Fixtures.device("K", Fixtures.keyboard)) == .notAHeadphone)
        #expect(ConnectPolicy.refusal(for: Fixtures.device("M", Fixtures.mouse)) == .notAHeadphone)
        #expect(ConnectPolicy.refusal(for: Fixtures.device("H", Fixtures.headphones)) == nil)
    }
}

@Suite struct RetryTests {
    @Test func onlyFailuresThatMightPassAreRetried() {
        #expect(ConnectFailure.unreachable.isWorthRetrying)
        #expect(ConnectFailure.timedOut.isWorthRetrying)
        #expect(ConnectFailure.system(status: 10).isWorthRetrying)
        #expect(!ConnectFailure.notPaired.isWorthRetrying)
        #expect(!ConnectFailure.notAHeadphone.isWorthRetrying)
    }
}

@MainActor
@Suite struct PreferencesStoreTests {
    @Test func userDefaultsStoreKeepsFavouritesInOrderAndThePrimary() throws {
        let suite = "BeckonTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        #expect(store.favourites.isEmpty)
        #expect(store.primary == nil)

        store.favourites = [BluetoothDeviceID("b"), BluetoothDeviceID("a")]
        store.primary = BluetoothDeviceID("a")

        let reloaded = UserDefaultsPreferencesStore(defaults: defaults)
        #expect(reloaded.favourites == [BluetoothDeviceID("b"), BluetoothDeviceID("a")])
        #expect(reloaded.primary == BluetoothDeviceID("a"))

        reloaded.primary = nil
        #expect(UserDefaultsPreferencesStore(defaults: defaults).primary == nil)
    }
}
