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

@MainActor
@Suite struct SpikeMenuModelTests {
    @Test func listsOnlyHeadphonesWithConnectedState() {
        let service = FakeBluetoothService(devices: [
            Fixtures.device("Keyboard", Fixtures.keyboard, connected: true),
            Fixtures.device("B", Fixtures.headphones, connected: true),
            Fixtures.device("A", Fixtures.headset),
            Fixtures.device("Mouse", Fixtures.mouse, connected: true),
        ])
        let model = SpikeMenuModel(service: service)
        model.refresh()

        #expect(model.rows.map(\.device.name) == ["A", "B"])
        #expect(model.rows.map(\.state) == [.notConnected, .connected])
    }

    @Test func clickingDisconnectedHeadphoneConnectsIt() async {
        let headphone = Fixtures.device("A", Fixtures.headphones)
        let service = FakeBluetoothService(devices: [headphone], outcome: .connected(after: .milliseconds(2300)))
        let model = SpikeMenuModel(service: service)
        model.refresh()

        await model.select(headphone.id)

        #expect(service.connectCalls == [headphone.id])
        #expect(model.rows.first?.state == .connectedAfter(.milliseconds(2300)))
    }

    @Test func unreachableHeadphoneEndsInFailure() async {
        let headphone = Fixtures.device("A", Fixtures.headphones)
        let service = FakeBluetoothService(devices: [headphone], outcome: .failed(.unreachable))
        let model = SpikeMenuModel(service: service)
        model.refresh()

        await model.select(headphone.id)

        #expect(model.rows.first?.state == .failed(.unreachable))
    }

    @Test func clickingConnectedHeadphoneDoesNothing() async {
        let headphone = Fixtures.device("A", Fixtures.headphones, connected: true)
        let service = FakeBluetoothService(devices: [headphone])
        let model = SpikeMenuModel(service: service)
        model.refresh()

        await model.select(headphone.id)

        #expect(service.connectCalls.isEmpty)
        #expect(model.rows.first?.state == .connected)
    }

    @Test func neverConnectsNonHeadphones() async {
        let keyboard = Fixtures.device("Keyboard", Fixtures.keyboard)
        let service = FakeBluetoothService(devices: [keyboard])
        let model = SpikeMenuModel(service: service)
        model.refresh()

        await model.select(keyboard.id)

        #expect(service.connectCalls.isEmpty)
    }

    @Test func failedHeadphoneCanBeRetried() async {
        let headphone = Fixtures.device("A", Fixtures.headphones)
        let service = FakeBluetoothService(devices: [headphone], outcome: .failed(.timedOut))
        let model = SpikeMenuModel(service: service)
        model.refresh()

        await model.select(headphone.id)
        service.outcome = .connected(after: .seconds(1))
        await model.select(headphone.id)

        #expect(service.connectCalls.count == 2)
        #expect(model.rows.first?.state == .connectedAfter(.seconds(1)))
    }
}
