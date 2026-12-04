import Foundation
import Testing
@testable import BeckonCore

@Suite struct AudioDeviceMatchingTests {
    let id = BluetoothDeviceID(AudioFixtures.addressA)

    @Test func matchesItsBluetoothAudioDevicesIgnoringCaseAndSeparators() {
        #expect(AudioFixtures.input(AudioFixtures.addressA, id: 10).belongs(to: id))
        #expect(AudioFixtures.output(AudioFixtures.addressA, id: 11).belongs(to: id))
        let colons = AudioDevice(id: 12, uid: "0A:00:00:00:00:01", isBluetooth: true, hasInput: false, hasOutput: true)
        #expect(!colons.belongs(to: id), "only the part before the first colon is the address")
        let bare = AudioDevice(id: 13, uid: "0A0000000001:output", isBluetooth: true, hasInput: false, hasOutput: true)
        #expect(bare.belongs(to: id))
    }

    @Test func ignoresOtherDevices() {
        #expect(!AudioFixtures.output(AudioFixtures.addressB, id: 10).belongs(to: id))
        #expect(!AudioFixtures.builtInSpeakers.belongs(to: id))
        let notBluetooth = AudioDevice(id: 10, uid: AudioFixtures.addressA + ":output", isBluetooth: false, hasInput: false, hasOutput: true)
        #expect(!notBluetooth.belongs(to: id), "a USB device with a lookalike UID is not the headphone")
        #expect(!AudioFixtures.output(AudioFixtures.addressA, id: 10).belongs(to: BluetoothDeviceID("id-A")))
    }

    @Test func routesListTheirSides() {
        #expect(AudioRoute.off.sides.isEmpty)
        #expect(AudioRoute.output.sides == [.output])
        #expect(AudioRoute.input.sides == [.input])
        #expect(AudioRoute.both.sides == [.input, .output])
    }
}

@MainActor
@Suite struct AudioRouterTests {
    let id = BluetoothDeviceID(AudioFixtures.addressA)
    let input = AudioFixtures.input(AudioFixtures.addressA, id: 10)
    let output = AudioFixtures.output(AudioFixtures.addressA, id: 11)

    func make(
        _ devices: [AudioDevice],
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) -> (AudioRouter, FakeAudioService) {
        let service = FakeAudioService(
            devices: [AudioFixtures.builtInMic, AudioFixtures.builtInSpeakers] + devices,
            defaults: [.input: AudioFixtures.builtInMic.id, .output: AudioFixtures.builtInSpeakers.id]
        )
        return (AudioRouter(service: service, timeout: .seconds(10), sleep: sleep), service)
    }

    @Test func bothMakesTheHeadphoneTheDefaultInputAndOutput() async {
        let (router, service) = make([input, output])

        let failure = await router.route(id, .both)

        #expect(failure == nil)
        #expect(service.defaults == [.input: input.id, .output: output.id])
    }

    @Test func outputOnlyLeavesTheInputAlone() async {
        let (router, service) = make([input, output])

        #expect(await router.route(id, .output) == nil)
        #expect(service.defaults == [.input: AudioFixtures.builtInMic.id, .output: output.id])
    }

    @Test func inputOnlyLeavesTheOutputAlone() async {
        let (router, service) = make([input, output])

        #expect(await router.route(id, .input) == nil)
        #expect(service.defaults == [.input: input.id, .output: AudioFixtures.builtInSpeakers.id])
    }

    @Test func offChangesNothing() async {
        let (router, service) = make([input, output])

        #expect(await router.route(id, .off) == nil)
        #expect(service.setCalls.isEmpty)
        #expect(service.observerCount == 0)
    }

    @Test func oneDeviceWithBothSidesServesBoth() async {
        let combined = AudioDevice(id: 20, uid: AudioFixtures.addressA, isBluetooth: true, hasInput: true, hasOutput: true)
        let (router, service) = make([combined])

        #expect(await router.route(id, .both) == nil)
        #expect(service.defaults == [.input: 20, .output: 20])
    }

    @Test func waitsForTheAudioDeviceToAppear() async {
        let (router, service) = make([], sleep: { _ in await Task.sleep(forever: ()) })

        let task = Task { await router.route(id, .both) }
        await waitUntil { service.observerCount == 1 }
        #expect(service.setCalls.isEmpty)

        service.publish([output])
        await Task.yield()
        #expect(service.setCalls.isEmpty, "still waiting for the microphone")

        service.publish([input])
        #expect(await task.value == nil)
        #expect(service.defaults == [.input: input.id, .output: output.id])
    }

    @Test func anotherDeviceAppearingDoesNotEndTheWait() async {
        let (router, service) = make([], sleep: { _ in await Task.sleep(forever: ()) })

        let task = Task { await router.route(id, .output) }
        await waitUntil { service.observerCount == 1 }
        service.publish([AudioFixtures.output(AudioFixtures.addressB, id: 30)])
        await Task.yield()
        #expect(service.setCalls.isEmpty)

        service.publish([output])
        #expect(await task.value == nil)
        #expect(service.defaults[.output] == output.id)
    }

    @Test func timesOutWhenTheAudioDeviceNeverAppears() async {
        var sleeps: [Duration] = []
        let (router, service) = make([], sleep: { sleeps.append($0); await Task.yield() })

        let failure = await router.route(id, .both)

        #expect(failure == .didNotAppear([.input, .output]))
        #expect(sleeps == [.seconds(10)])
        #expect(service.setCalls.isEmpty)
        #expect(service.defaults == [.input: AudioFixtures.builtInMic.id, .output: AudioFixtures.builtInSpeakers.id])
    }

    @Test func onTimeoutUsesTheSideThatDidAppear() async {
        let (router, service) = make([output], sleep: { _ in await Task.yield() })

        let failure = await router.route(id, .both)

        #expect(failure == .didNotAppear([.input]))
        #expect(service.defaults == [.input: AudioFixtures.builtInMic.id, .output: output.id])
    }

    @Test func aRefusalIsReportedWithTheSide() async {
        let (router, service) = make([input, output])
        service.statuses[.input] = -50

        let failure = await router.route(id, .both)

        #expect(failure == .refused(.input, status: -50))
        #expect(service.defaults[.output] == output.id, "the output still switches")
    }

    @Test func listensForDeviceChangesOnlyOnce() async {
        let (router, service) = make([input, output])
        router.start()
        router.start()
        _ = await router.route(id, .both)
        #expect(service.observerCount == 1)
    }
}

/// Call-backs with an audio route.
@MainActor
@Suite struct CallBackAudioRoutingTests {
    let headphone = BluetoothDevice(
        id: BluetoothDeviceID(AudioFixtures.addressA), name: "A",
        deviceClass: Fixtures.headphones, isConnected: false
    )
    let input = AudioFixtures.input(AudioFixtures.addressA, id: 10)
    let output = AudioFixtures.output(AudioFixtures.addressA, id: 11)

    func make(
        route: AudioRoute?,
        audio: [AudioDevice] = [],
        behaviours: [FakeBluetoothService.Behaviour] = [.answer(.connected(after: .seconds(2)))],
        routerSleep: @escaping @MainActor (Duration) async -> Void = { _ in await Task.yield() }
    ) -> (CallBackCoordinator, FakeBluetoothService, FakeAudioService, InMemoryPreferencesStore) {
        let bluetooth = FakeBluetoothService(devices: [headphone], behaviours: behaviours)
        let audioService = FakeAudioService(
            devices: [AudioFixtures.builtInMic, AudioFixtures.builtInSpeakers] + audio,
            defaults: [.input: AudioFixtures.builtInMic.id, .output: AudioFixtures.builtInSpeakers.id]
        )
        let store = InMemoryPreferencesStore(favourites: [headphone.id])
        if let route { store.audioRoutes[headphone.id] = route }
        let router = AudioRouter(service: audioService, timeout: .seconds(10), sleep: routerSleep)
        let coordinator = CallBackCoordinator(service: bluetooth, store: store, router: router, timeout: .seconds(20))
        coordinator.start()
        return (coordinator, bluetooth, audioService, store)
    }

    @Test func withTheOptionOnACallBackMakesTheHeadphoneTheDefaultInputAndOutput() async {
        let (coordinator, _, audio, _) = make(route: .both, audio: [input, output])

        await coordinator.callBack(headphone.id)

        #expect(audio.defaults == [.input: input.id, .output: output.id])
        #expect(coordinator.favourites.first?.state == .connected)
        #expect(coordinator.favourites.first?.routingMessage == nil)
    }

    @Test func withTheOptionOffTheSoundSettingsAreLeftAlone() async {
        let (coordinator, _, audio, _) = make(route: nil, audio: [input, output])

        await coordinator.callBack(headphone.id)

        #expect(audio.setCalls.isEmpty)
        #expect(coordinator.favourites.first?.state == .connected)
    }

    @Test func aFailedConnectionDoesNotTouchTheSoundSettings() async {
        let (coordinator, _, audio, _) = make(route: .both, audio: [input, output], behaviours: [.answer(.failed(.unreachable))])

        await coordinator.callBack(headphone.id)

        #expect(audio.setCalls.isEmpty)
        #expect(coordinator.favourites.first?.state == .failed(.unreachable))
    }

    @Test func showsConnectingUntilTheRouteIsApplied() async {
        let (coordinator, bluetooth, audio, _) = make(route: .both, routerSleep: { _ in await Task.sleep(forever: ()) })

        let task = Task { await coordinator.callBack(headphone.id) }
        await waitUntil { bluetooth.connectCalls.count == 1 && audio.reads > 0 }
        #expect(coordinator.favourites.first?.state == .connecting)

        audio.publish([input, output])
        await task.value
        #expect(coordinator.favourites.first?.state == .connected)
        #expect(audio.defaults == [.input: input.id, .output: output.id])
    }

    @Test func aMicrophoneThatNeverAppearsEndsConnectedWithAPlainNote() async {
        let (coordinator, _, audio, _) = make(route: .both, audio: [output])

        await coordinator.callBack(headphone.id)

        let favourite = coordinator.favourites.first
        #expect(favourite?.state == .connected)
        #expect(favourite?.routingMessage == "A connected, but its microphone did not appear. The input was not changed.")
        #expect(coordinator.iconState == .connected)
        #expect(audio.defaults == [.input: AudioFixtures.builtInMic.id, .output: output.id])
    }

    @Test func theNoteGoesAwayWhenTheHeadphoneDisconnects() async {
        let (coordinator, bluetooth, _, _) = make(route: .both)

        await coordinator.callBack(headphone.id)
        #expect(coordinator.favourites.first?.routingFailure == .didNotAppear([.input, .output]))

        bluetooth.simulateChange(headphone.id, connected: false)
        #expect(coordinator.favourites.first?.routingFailure == nil)
    }

    @Test func theOptionIsStoredPerFavouriteAndGoesWithIt() {
        let (coordinator, _, _, store) = make(route: nil)
        #expect(coordinator.audioRoute(for: headphone.id) == .off)

        coordinator.setAudioRoute(.input, for: headphone.id)
        #expect(store.audioRoutes == [headphone.id: .input])
        #expect(coordinator.audioRoute(for: headphone.id) == .input)

        coordinator.setAudioRoute(.off, for: headphone.id)
        #expect(store.audioRoutes.isEmpty)

        coordinator.setAudioRoute(.both, for: headphone.id)
        coordinator.toggleFavourite(headphone.id)
        #expect(store.audioRoutes.isEmpty)

        coordinator.setAudioRoute(.both, for: headphone.id)
        #expect(store.audioRoutes.isEmpty, "only a favourite has an option")
    }

    @Test func messagesForEachRoutingFailure() {
        func message(_ failure: AudioRoutingFailure) -> String {
            CallBackCoordinator.message(for: failure, deviceName: "A")
        }
        #expect(message(.didNotAppear([.input, .output])) == "A connected, but macOS did not offer it for sound. Sound settings were not changed.")
        #expect(message(.didNotAppear([.output])) == "A connected, but its sound output did not appear. The output was not changed.")
        #expect(message(.refused(.input, status: -50)) == "A connected, but macOS did not let Beckon make it the input.")
        #expect(message(.refused(.output, status: -50)) == "A connected, but macOS did not let Beckon make it the output.")
    }
}

@MainActor
@Suite struct AudioRoutePreferencesTests {
    @Test func userDefaultsStoreKeepsAudioRoutes() throws {
        let suite = "BeckonTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = UserDefaultsPreferencesStore(defaults: defaults)
        #expect(store.audioRoutes.isEmpty)

        store.audioRoutes = [BluetoothDeviceID("a"): .both, BluetoothDeviceID("b"): .input, BluetoothDeviceID("c"): .off]
        #expect(UserDefaultsPreferencesStore(defaults: defaults).audioRoutes == [BluetoothDeviceID("a"): .both, BluetoothDeviceID("b"): .input])

        defaults.set(["a": "louder"], forKey: "audioRoutes")
        #expect(UserDefaultsPreferencesStore(defaults: defaults).audioRoutes.isEmpty)
    }
}

/// The real Core Audio service, reading only. These never change a default device.
@MainActor
@Suite struct CoreAudioServiceTests {
    @Test func readsTheDeviceListWithoutChangingAnything() {
        let service = CoreAudioService()
        let devices = service.devices()
        // A Mac has at least one audio device, and every device has a UID.
        #expect(!devices.isEmpty)
        #expect(devices.allSatisfy { !$0.uid.isEmpty })
    }

    @Test func timesOutCleanlyWhenAHeadphonesAudioNeverAppears() async {
        let router = AudioRouter(service: CoreAudioService(), timeout: .milliseconds(300))
        // A placeholder address no device has.
        let failure = await router.route(BluetoothDeviceID("0a-00-00-00-00-ff"), .both)
        #expect(failure == .didNotAppear([.input, .output]))
    }
}

private extension Task where Success == Never, Failure == Never {
    /// Suspends until the task is cancelled, for a time limit that should not fire.
    static func sleep(forever: Void) async {
        try? await Task.sleep(for: .seconds(3600))
    }
}
