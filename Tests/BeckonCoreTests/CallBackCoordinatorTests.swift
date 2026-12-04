import Testing
@testable import BeckonCore

@MainActor
@Suite struct CallBackCoordinatorTests {
    let a = Fixtures.device("A", Fixtures.headphones)
    let b = Fixtures.device("B", Fixtures.headset, connected: true)
    let keyboard = Fixtures.device("Keyboard", Fixtures.keyboard, connected: true)

    func make(
        _ devices: [BluetoothDevice],
        favourites: [BluetoothDevice],
        primary: BluetoothDevice? = nil,
        behaviours: [FakeBluetoothService.Behaviour] = [.answer(.connected(after: .seconds(2)))],
        timeout: Duration = .seconds(20),
        sleep: @escaping @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) -> (CallBackCoordinator, FakeBluetoothService, InMemoryPreferencesStore) {
        let service = FakeBluetoothService(devices: devices, behaviours: behaviours)
        let store = InMemoryPreferencesStore(favourites: favourites.map(\.id), primary: primary?.id)
        let coordinator = CallBackCoordinator(service: service, store: store, timeout: timeout, sleep: sleep)
        coordinator.start()
        return (coordinator, service, store)
    }

    // MARK: Listing

    @Test func listsOnlyFavouritesWithTheirStatePrimaryFirst() {
        let (coordinator, _, _) = make([keyboard, a, b], favourites: [a, b], primary: b)

        #expect(coordinator.favourites.map(\.device.name) == ["B", "A"])
        #expect(coordinator.favourites.map(\.state) == [.connected, .notConnected])
        #expect(coordinator.favourites.map(\.isPrimary) == [true, false])
        #expect(coordinator.iconState == .connected)
    }

    @Test func iconIsIdleWithNothingConnected() {
        let (coordinator, _, _) = make([a], favourites: [a])
        #expect(coordinator.iconState == .idle)
    }

    @Test func favouritesThatAreNoLongerPairedAreLeftOut() {
        let (coordinator, _, _) = make([a], favourites: [b, a])
        #expect(coordinator.favourites.map(\.device.name) == ["A"])
    }

    @Test func settingsOfferEveryPairedDeviceByName() {
        let (coordinator, _, _) = make([keyboard, b, a], favourites: [])
        #expect(coordinator.pairedDevices.map(\.name) == ["A", "B", "Keyboard"])
    }

    // MARK: Call-back

    @Test func callingBackADisconnectedFavouriteConnectsIt() async {
        let (coordinator, service, _) = make([a], favourites: [a])

        await coordinator.callBack(a.id)

        #expect(service.connectCalls == [a.id])
        #expect(coordinator.favourites.first?.state == .connected)
        #expect(coordinator.iconState == .connected)
    }

    @Test func clickingAConnectedFavouriteDoesNothing() async {
        let (coordinator, service, _) = make([b], favourites: [b])

        await coordinator.callBack(b.id)

        #expect(service.connectCalls.isEmpty)
        #expect(coordinator.favourites.first?.state == .connected)
    }

    @Test func showsConnectingWhileTheAttemptRuns() async {
        let (coordinator, service, _) = make([a], favourites: [a], behaviours: [.hang])

        let task = Task { await coordinator.callBack(a.id) }
        await waitUntil { service.connectCalls.count == 1 }

        #expect(coordinator.favourites.first?.state == .connecting)
        #expect(coordinator.iconState == .connecting)

        // A second click while connecting does not start another attempt.
        await coordinator.callBack(a.id)
        #expect(service.connectCalls.count == 1)

        service.simulateChange(a.id, connected: true)
        await task.value
        #expect(coordinator.favourites.first?.state == .connected)
        service.answerHanging(.connected(after: .seconds(1)))
    }

    @Test func unreachableIsRetriedOnceThenFailsWithAPlainMessage() async {
        let (coordinator, service, _) = make([a], favourites: [a], behaviours: [.answer(.failed(.unreachable))])

        await coordinator.callBack(a.id)

        #expect(service.connectCalls == [a.id, a.id])
        #expect(coordinator.favourites.first?.state == .failed(.unreachable))
        #expect(coordinator.favourites.first?.failureMessage == "Could not reach A. Are they in range and out of the case?")
        #expect(coordinator.iconState == .failed)
    }

    @Test func systemErrorGetsTheSamePlainMessage() async {
        let (coordinator, _, _) = make([a], favourites: [a], behaviours: [.answer(.failed(.system(status: 10)))])

        await coordinator.callBack(a.id)

        #expect(coordinator.favourites.first?.failureMessage == "Could not reach A. Are they in range and out of the case?")
    }

    @Test func aRetryThatWorksEndsConnected() async {
        let (coordinator, service, _) = make([a], favourites: [a], behaviours: [
            .answer(.failed(.unreachable)),
            .answer(.connected(after: .seconds(3))),
        ])

        await coordinator.callBack(a.id)

        #expect(service.connectCalls.count == 2)
        #expect(coordinator.favourites.first?.state == .connected)
        #expect(coordinator.iconState == .connected)
    }

    @Test func noAnswerTimesOutTriesOnceMoreThenFails() async {
        var sleeps: [Duration] = []
        let (coordinator, service, _) = make(
            [a], favourites: [a], behaviours: [.hang], timeout: .seconds(20),
            sleep: { sleeps.append($0); await Task.yield() }
        )

        await coordinator.callBack(a.id)

        #expect(service.connectCalls.count == 2)
        #expect(sleeps == [.seconds(20), .seconds(20)])
        #expect(coordinator.favourites.first?.state == .failed(.timedOut))
        #expect(coordinator.iconState == .failed)
        service.answerHanging(.failed(.unreachable))
    }

    @Test func aLateAnswerAfterTheTimeLimitIsIgnored() async {
        let (coordinator, service, _) = make(
            [a], favourites: [a], behaviours: [.hang], sleep: { _ in await Task.yield() }
        )
        await coordinator.callBack(a.id)

        service.answerHanging(.connected(after: .seconds(25)))
        await Task.yield()

        #expect(coordinator.favourites.first?.state == .failed(.timedOut))
    }

    @Test func notPairedIsNotRetried() async {
        let (coordinator, service, _) = make([a], favourites: [a], behaviours: [.answer(.failed(.notPaired))])

        await coordinator.callBack(a.id)

        #expect(service.connectCalls.count == 1)
        #expect(coordinator.favourites.first?.failureMessage == "A is no longer paired with this Mac.")
    }

    @Test func neverAsksTheServiceToConnectAnythingButHeadphones() async {
        let mouse = Fixtures.device("Mouse", Fixtures.mouse)
        let (coordinator, service, _) = make([mouse], favourites: [mouse])

        await coordinator.callBack(mouse.id)

        #expect(service.connectCalls.isEmpty)
        #expect(coordinator.favourites.first?.failureMessage == "Beckon only connects headphones.")
    }

    @Test func aFailedFavouriteCanBeCalledAgain() async {
        let (coordinator, service, _) = make([a], favourites: [a], behaviours: [
            .answer(.failed(.unreachable)),
            .answer(.failed(.unreachable)),
            .answer(.connected(after: .seconds(1))),
        ])

        await coordinator.callBack(a.id)
        await coordinator.callBack(a.id)

        #expect(service.connectCalls.count == 3)
        #expect(coordinator.favourites.first?.state == .connected)
    }

    // MARK: Notifications

    @Test func stateFollowsConnectsAndDisconnectsMadeOutsideBeckon() {
        let (coordinator, service, _) = make([a, b], favourites: [a, b])
        #expect(coordinator.favourites.map(\.state) == [.notConnected, .connected])

        service.simulateChange(a.id, connected: true)
        service.simulateChange(b.id, connected: false)

        #expect(coordinator.favourites.map(\.state) == [.connected, .notConnected])
    }

    @Test func connectingOutsideBeckonClearsAFailure() async {
        let (coordinator, service, _) = make([a], favourites: [a], behaviours: [.answer(.failed(.unreachable))])
        await coordinator.callBack(a.id)
        #expect(coordinator.iconState == .failed)

        service.simulateChange(a.id, connected: true)
        #expect(coordinator.favourites.first?.state == .connected)
        #expect(coordinator.iconState == .connected)

        service.simulateChange(a.id, connected: false)
        #expect(coordinator.favourites.first?.state == .notConnected)
        #expect(coordinator.iconState == .idle)
    }

    // MARK: Favourites

    @Test func togglingFavouritesIsStoredAndRemovingThePrimaryClearsIt() {
        let (coordinator, _, store) = make([a, b], favourites: [])

        coordinator.toggleFavourite(a.id)
        coordinator.toggleFavourite(b.id)
        coordinator.setPrimary(b.id)
        #expect(store.favourites == [a.id, b.id])
        #expect(store.primary == b.id)
        #expect(coordinator.favourites.map(\.device.name) == ["B", "A"])

        coordinator.toggleFavourite(b.id)
        #expect(store.favourites == [a.id])
        #expect(store.primary == nil)
    }

    @Test func onlyAFavouriteCanBeThePrimary() {
        let (coordinator, _, store) = make([a, b], favourites: [a])

        coordinator.setPrimary(b.id)
        #expect(store.primary == nil)

        coordinator.setPrimary(a.id)
        #expect(store.primary == a.id)
        coordinator.setPrimary(nil)
        #expect(store.primary == nil)
    }
}

/// Lets other main-actor tasks run until the condition holds.
@MainActor
func waitUntil(_ condition: () -> Bool) async {
    for _ in 0..<1000 where !condition() {
        await Task.yield()
    }
}
