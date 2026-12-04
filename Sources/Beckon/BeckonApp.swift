import BeckonCore
import SwiftUI

@main
struct BeckonApp: App {
    @State private var coordinator: CallBackCoordinator = {
        let coordinator = CallBackCoordinator(
            service: IOBluetoothService(),
            store: UserDefaultsPreferencesStore()
        )
        coordinator.start()
        return coordinator
    }()

    var body: some Scene {
        MenuBarExtra {
            BeckonMenu(coordinator: coordinator)
        } label: {
            Image(systemName: Self.symbol(for: coordinator.iconState))
                .accessibilityLabel(Self.accessibilityLabel(for: coordinator.iconState))
        }
        .menuBarExtraStyle(.menu)
    }

    static func symbol(for state: CallBackCoordinator.IconState) -> String {
        switch state {
        case .idle: "headphones"
        case .connecting: "arrow.triangle.2.circlepath"
        case .connected: "headphones.circle.fill"
        case .failed: "exclamationmark.triangle"
        }
    }

    static func accessibilityLabel(for state: CallBackCoordinator.IconState) -> String {
        switch state {
        case .idle: "Beckon"
        case .connecting: "Beckon, connecting"
        case .connected: "Beckon, connected"
        case .failed: "Beckon, could not connect"
        }
    }
}

/// The menu: favourites with their state, then the temporary favourites
/// chooser, then Quit.
struct BeckonMenu: View {
    let coordinator: CallBackCoordinator

    var body: some View {
        Group {
            if coordinator.favourites.isEmpty {
                Text("No favourites yet")
            } else {
                ForEach(coordinator.favourites) { favourite in
                    FavouriteRow(favourite: favourite) {
                        Task { await coordinator.callBack(favourite.id) }
                    }
                    if let message = favourite.failureMessage {
                        Text(message)
                    }
                }
            }
            Divider()
            FavouritesChooser(coordinator: coordinator)
            Divider()
            Button("Quit Beckon") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .onAppear { coordinator.refresh() }
    }
}

/// One favourite. A connected device shows a tick and does nothing when clicked.
struct FavouriteRow: View {
    let favourite: CallBackCoordinator.Favourite
    let callBack: () -> Void

    var body: some View {
        Toggle(isOn: Binding(
            get: { favourite.state == .connected },
            set: { _ in
                // Decision 10: clicking a connected device does nothing.
                if favourite.state != .connected { callBack() }
            }
        )) {
            Text(label)
        }
    }

    private var label: String {
        switch favourite.state {
        case .connecting: "\(favourite.device.name) — Connecting…"
        case .notConnected, .connected, .failed: favourite.device.name
        }
    }
}

/// Temporary way to choose favourites and the primary until the settings
/// window arrives in Stage 3. Offers paired headphones only.
struct FavouritesChooser: View {
    let coordinator: CallBackCoordinator

    var body: some View {
        Menu("Choose Favourites") {
            if coordinator.pairedHeadphones.isEmpty {
                Text("No paired headphones")
            }
            ForEach(coordinator.pairedHeadphones) { device in
                Toggle(device.name, isOn: Binding(
                    get: { coordinator.isFavourite(device.id) },
                    set: { _ in coordinator.toggleFavourite(device.id) }
                ))
            }
            if !coordinator.favourites.isEmpty {
                Divider()
                Text("Primary")
                ForEach(coordinator.favourites) { favourite in
                    Toggle(favourite.device.name, isOn: Binding(
                        get: { favourite.isPrimary },
                        set: { isOn in coordinator.setPrimary(isOn ? favourite.id : nil) }
                    ))
                }
            }
        }
    }
}
