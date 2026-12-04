import BeckonCore
import SwiftUI

/// Everything the app keeps alive: the call-back coordinator with its audio
/// router, the hotkeys and the launch at login switch.
@MainActor
final class AppModel {
    let coordinator: CallBackCoordinator
    let hotkeys: HotkeyController
    let launchAtLogin: LaunchAtLoginController

    init() {
        let store: any PreferencesStore
        let bluetooth: any BluetoothService
        let audio: any AudioService
        #if DEBUG
        if DebugLaunch.isDemo {
            (store, bluetooth, audio) = DebugLaunch.demoServices()
        } else {
            (store, bluetooth, audio) = (UserDefaultsPreferencesStore(), IOBluetoothService(), CoreAudioService())
        }
        #else
        (store, bluetooth, audio) = (UserDefaultsPreferencesStore(), IOBluetoothService(), CoreAudioService())
        #endif
        let coordinator = CallBackCoordinator(
            service: bluetooth,
            store: store,
            router: AudioRouter(service: audio)
        )
        self.coordinator = coordinator
        hotkeys = HotkeyController(service: CarbonHotkeyService(), store: store) { [weak coordinator] id in
            guard let coordinator else { return }
            Task { await coordinator.callBack(id) }
        }
        launchAtLogin = LaunchAtLoginController(service: MainAppLoginItemService())
    }

    private var started = false

    /// Starts the Bluetooth side, then the hotkeys, so a hotkey never fires
    /// before the paired devices are known. The first Bluetooth call blocks the main
    /// thread on the system's permission check: until the user answers the
    /// prompt on first launch, and on the development Mac sometimes for minutes
    /// after a rebuild. The menu bar shows the icon only once the app has
    /// answered the system's handshake for it, so the menu bar label calls this
    /// when it appears and the start waits a moment longer.
    func startBluetooth() async {
        guard !started else { return }
        started = true
        try? await Task.sleep(for: .seconds(1))
        coordinator.start()
        hotkeys.start()
    }
}

/// Opening Beckon again while it runs (from Finder, Spotlight or Launchpad)
/// shows the settings window. Without this a user whose menu bar has no room
/// for the icon would have no way in.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set by the menu bar label, which always exists and can reach SwiftUI's
    /// `openSettings` action.
    static var openSettings: (() -> Void)?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Self.openSettings?()
        SettingsWindow.bringToFront()
        return false
    }
}

@main
struct BeckonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            BeckonMenu(coordinator: model.coordinator, hotkeys: model.hotkeys)
        } label: {
            MenuBarLabel(iconState: model.coordinator.iconState)
                .task { await model.startBluetooth() }
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(
                coordinator: model.coordinator,
                hotkeys: model.hotkeys,
                launchAtLogin: model.launchAtLogin
            )
        }
    }

}

/// The menu bar icon.
struct MenuBarLabel: View {
    let iconState: CallBackCoordinator.IconState
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Image(systemName: Self.symbol(for: iconState))
            .accessibilityLabel(Self.accessibilityLabel(for: iconState))
            .task {
                let openSettings = openSettings
                AppDelegate.openSettings = { openSettings() }
                #if DEBUG
                if DebugLaunch.opensSettings { openSettings() }
                #endif
            }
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

/// The menu: favourites with their state, a note when a hotkey is not
/// working, then Settings and Quit.
struct BeckonMenu: View {
    let coordinator: CallBackCoordinator
    let hotkeys: HotkeyController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Group {
            if coordinator.favourites.isEmpty {
                Text("No favourites yet")
            } else {
                ForEach(coordinator.favourites) { favourite in
                    FavouriteRow(favourite: favourite) {
                        Task { await coordinator.callBack(favourite.id) }
                    }
                    if let message = favourite.failureMessage ?? favourite.routingMessage {
                        Text(message)
                    }
                }
            }
            if !hotkeys.failures.isEmpty {
                Divider()
                Text("A hotkey is not working. Choose another in Settings.")
            }
            Divider()
            Button("Settings…") {
                openSettings()
                SettingsWindow.bringToFront()
            }
            .keyboardShortcut(",")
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
