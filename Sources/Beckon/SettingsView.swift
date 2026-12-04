import AppKit
import BeckonCore
import SwiftUI

/// The one settings window: the primary device and its hotkey, favourites
/// chosen from every paired device (headphones first, each with an optional
/// hotkey and what it does with the sound settings; other classes folded
/// away), and launch at login.
struct SettingsView: View {
    let coordinator: CallBackCoordinator
    let hotkeys: HotkeyController
    let launchAtLogin: LaunchAtLoginController
    @State private var showsOtherDevices = false
    @State private var recorder = HotkeyRecording()

    private var headphones: [BluetoothDevice] { coordinator.pairedDevices.filter(\.isHeadphone) }
    private var otherDevices: [BluetoothDevice] { coordinator.pairedDevices.filter { !$0.isHeadphone } }
    /// Only a headphone can be called back, so only a favourite headphone can be the primary.
    private var primaryChoices: [CallBackCoordinator.Favourite] { coordinator.favourites.filter(\.device.isHeadphone) }

    var body: some View {
        Form {
            Section {
                Picker("Primary device", selection: primaryBinding) {
                    Text("None").tag(BluetoothDeviceID?.none)
                    ForEach(primaryChoices) { favourite in
                        Text(favourite.device.name).tag(BluetoothDeviceID?.some(favourite.id))
                    }
                }
                .disabled(primaryChoices.isEmpty)
                HotkeyRow(title: "Primary hotkey", target: .primary, hotkeys: hotkeys, recorder: recorder, name: name)
            } header: {
                Text("Primary")
            } footer: {
                Text(primaryChoices.isEmpty
                     ? "Choose a favourite headphone below first."
                     : "The primary hotkey calls back the primary device.")
            }

            Section {
                if headphones.isEmpty {
                    Text("No paired headphones").foregroundStyle(.secondary)
                }
                ForEach(headphones) { device in
                    Toggle(device.name, isOn: favouriteBinding(device.id))
                    if coordinator.isFavourite(device.id) {
                        Group {
                            HotkeyRow(title: "Hotkey", target: .device(device.id), hotkeys: hotkeys, recorder: recorder, name: name)
                            Picker("Sound after connecting", selection: audioRouteBinding(device.id)) {
                                ForEach(AudioRoute.allCases, id: \.self) { route in
                                    Text(Self.title(for: route)).tag(route)
                                }
                            }
                        }
                        .padding(.leading, 16)
                    }
                }
            } header: {
                Text("Favourite headphones")
            } footer: {
                Text("Favourites appear in the menu. A hotkey is optional. Sound after connecting makes the headphone the Mac's input, output or both once Beckon calls it back.")
            }

            if !otherDevices.isEmpty {
                Section {
                    DisclosureGroup("Other paired devices (\(otherDevices.count))", isExpanded: $showsOtherDevices) {
                        ForEach(otherDevices) { device in
                            Toggle(device.name, isOn: favouriteBinding(device.id))
                        }
                    }
                } footer: {
                    Text("These can be favourites to show their state in the menu. Beckon only calls back headphones.")
                }
            }

            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { launchAtLogin.isOn },
                    set: { launchAtLogin.setOn($0) }
                ))
                if let note = launchAtLogin.approvalNote {
                    HStack {
                        Text(note).foregroundStyle(.secondary)
                        Spacer()
                        Button("Open Login Items") { launchAtLogin.openSystemSettings() }
                    }
                }
                if let error = launchAtLogin.errorMessage {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 560)
        .onAppear {
            SettingsWindow.bringToFront()
            coordinator.refresh()
            launchAtLogin.refresh()
        }
        .onDisappear { recorder.stop() }
        // Leaving the window ends a recording, so hotkeys are never left paused.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            recorder.stop()
        }
        // The user may have changed Login Items in System Settings meanwhile.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            launchAtLogin.refresh()
        }
    }

    private var primaryBinding: Binding<BluetoothDeviceID?> {
        Binding(
            get: { coordinator.primary },
            set: { coordinator.setPrimary($0) }
        )
    }

    private func favouriteBinding(_ id: BluetoothDeviceID) -> Binding<Bool> {
        Binding(
            get: { coordinator.isFavourite(id) },
            set: { isOn in
                guard isOn != coordinator.isFavourite(id) else { return }
                coordinator.toggleFavourite(id)
                hotkeys.favouritesChanged()
            }
        )
    }

    private func audioRouteBinding(_ id: BluetoothDeviceID) -> Binding<AudioRoute> {
        Binding(
            get: { coordinator.audioRoute(for: id) },
            set: { coordinator.setAudioRoute($0, for: id) }
        )
    }

    static func title(for route: AudioRoute) -> String {
        switch route {
        case .off: "Leave unchanged"
        case .output: "Use as output"
        case .input: "Use as input"
        case .both: "Use as input and output"
        }
    }

    /// The name for a hotkey target, for "Already used for …" messages.
    private func name(_ target: HotkeyTarget) -> String {
        switch target {
        case .primary:
            "the primary device"
        case .device(let id):
            coordinator.pairedDevices.first { $0.id == id }?.name ?? "another device"
        }
    }
}

enum SettingsWindow {
    /// A menu bar app is not active on its own, and activation is only a
    /// request, so also put the settings window in front of other apps'
    /// windows. Runs on the next turn of the main loop, once the window exists.
    @MainActor
    static func bringToFront() {
        #if DEBUG
        // Opened by the debug launch flag: stay behind and leave focus alone.
        if DebugLaunch.opensSettings {
            Task { @MainActor in
                NSApplication.shared.windows.filter(\.isVisible).forEach { $0.orderBack(nil) }
            }
            return
        }
        #endif
        Task { @MainActor in
            NSApplication.shared.activate()
            let windows = NSApplication.shared.windows.filter { $0.isVisible && $0.canBecomeKey }
            let window = windows.first { $0.identifier?.rawValue.contains("Settings") == true } ?? windows.first
            window?.orderFrontRegardless()
            window?.makeKey()
        }
    }
}

/// A labelled hotkey recorder with its error message underneath.
struct HotkeyRow: View {
    let title: String
    let target: HotkeyTarget
    let hotkeys: HotkeyController
    let recorder: HotkeyRecording
    let name: (HotkeyTarget) -> String

    var body: some View {
        LabeledContent(title) {
            VStack(alignment: .trailing, spacing: 4) {
                HotkeyRecorder(target: target, hotkeys: hotkeys, recorder: recorder)
                if let failure = hotkeys.failures[target] ?? hotkeys.refusals[target] {
                    Text(message(for: failure))
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func message(for failure: HotkeyFailure) -> String {
        if case .usedByBeckon(let other) = failure { return failure.message(otherName: name(other)) }
        return failure.message()
    }
}

/// Click, then type a shortcut. Escape cancels; Delete clears.
struct HotkeyRecorder: View {
    let target: HotkeyTarget
    let hotkeys: HotkeyController
    let recorder: HotkeyRecording

    private var isRecording: Bool { recorder.target == target }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                isRecording ? recorder.stop() : recorder.start(target, hotkeys: hotkeys)
            } label: {
                Text(title)
                    .frame(minWidth: 110)
            }
            if hotkeys.hotkeys[target] != nil && !isRecording {
                Button {
                    hotkeys.set(nil, for: target)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Remove hotkey")
                .accessibilityLabel("Remove hotkey")
            }
        }
        // For example when its favourite is removed while recording.
        .onDisappear { if isRecording { recorder.stop() } }
    }

    private var title: String {
        if isRecording { return "Type a shortcut…" }
        return hotkeys.hotkeys[target].map(KeyNames.display) ?? "Record Hotkey"
    }
}

/// The one recording in progress, if any. Starting another stops this one.
/// While recording, Beckon's own hotkeys are paused so that typing one of them
/// records it instead of starting a call-back.
@MainActor
@Observable
final class HotkeyRecording {
    private(set) var target: HotkeyTarget?
    @ObservationIgnored private var monitor: Any?
    @ObservationIgnored private var hotkeys: HotkeyController?

    func start(_ target: HotkeyTarget, hotkeys: HotkeyController) {
        stop()
        self.target = target
        self.hotkeys = hotkeys
        hotkeys.pause()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated { self?.record(event) }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        target = nil
        hotkeys?.resume()
        hotkeys = nil
    }

    private func record(_ event: NSEvent) {
        guard let target, let hotkeys else { return }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let keyCode = UInt32(event.keyCode)
        if flags.isEmpty && keyCode == 0x35 { // Escape
            stop()
            return
        }
        stop()
        if flags.isEmpty && (keyCode == 0x33 || keyCode == 0x75) { // Delete, Forward Delete
            hotkeys.set(nil, for: target)
            return
        }
        var modifiers: Hotkey.Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        hotkeys.set(Hotkey(keyCode: keyCode, modifiers: modifiers), for: target)
    }
}
