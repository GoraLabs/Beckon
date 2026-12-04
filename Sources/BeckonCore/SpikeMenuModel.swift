import Foundation
import Observation

/// Temporary model for the Stage 1 spike menu: lists paired headphones and
/// connects the one clicked. Stage 2 replaces it with the call-back coordinator.
@MainActor
@Observable
public final class SpikeMenuModel {
    public enum RowState: Hashable, Sendable {
        case connected
        case notConnected
        case connecting
        case connectedAfter(Duration)
        case failed(ConnectFailure)
    }

    public struct Row: Hashable, Sendable, Identifiable {
        public let device: BluetoothDevice
        public let state: RowState
        public var id: BluetoothDeviceID { device.id }
    }

    public private(set) var rows: [Row] = []

    private let service: any BluetoothService
    /// Outcome of the last attempt per device, kept until the next refresh shows a change.
    private var attempts: [BluetoothDeviceID: RowState] = [:]

    public init(service: any BluetoothService) {
        self.service = service
    }

    /// Reloads the paired devices. Only headphones are listed.
    public func refresh() {
        let headphones = service.pairedDevices()
            .filter(\.isHeadphone)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        rows = headphones.map { device in
            Row(device: device, state: state(for: device))
        }
    }

    /// Connects the headphone in this row. Does nothing for a connected device
    /// or one already connecting.
    public func select(_ id: BluetoothDeviceID) async {
        guard let row = rows.first(where: { $0.id == id }), row.device.isHeadphone else { return }
        switch row.state {
        case .connected, .connectedAfter, .connecting:
            return
        case .notConnected, .failed:
            break
        }
        attempts[id] = .connecting
        refresh()

        switch await service.connect(id) {
        case .connected(let elapsed):
            attempts[id] = .connectedAfter(elapsed)
        case .alreadyConnected:
            attempts[id] = nil
        case .failed(let failure):
            attempts[id] = .failed(failure)
        }
        refresh()
    }

    private func state(for device: BluetoothDevice) -> RowState {
        switch (attempts[device.id], device.isConnected) {
        case (.connecting?, _):
            return .connecting
        case (.connectedAfter(let elapsed)?, true):
            return .connectedAfter(elapsed)
        case (.failed(let failure)?, false):
            return .failed(failure)
        case (_, true):
            return .connected
        case (_, false):
            return .notConnected
        }
    }
}
