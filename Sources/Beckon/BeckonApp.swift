import BeckonCore
import SwiftUI

@main
struct BeckonApp: App {
    @State private var model = SpikeMenuModel(service: IOBluetoothService())

    var body: some Scene {
        MenuBarExtra("Beckon", systemImage: "headphones") {
            SpikeMenu(model: model)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// Temporary Stage 1 menu: paired headphones, click one to connect it.
struct SpikeMenu: View {
    let model: SpikeMenuModel

    var body: some View {
        Group {
            if model.rows.isEmpty {
                Text("No paired headphones")
            } else {
                ForEach(model.rows) { row in
                    Button {
                        Task { await model.select(row.id) }
                    } label: {
                        Text(Self.label(for: row))
                    }
                }
            }
            Divider()
            Button("Refresh") { model.refresh() }
            Button("Quit Beckon") { NSApplication.shared.terminate(nil) }
                .keyboardShortcut("q")
        }
        .onAppear { model.refresh() }
    }

    static func label(for row: SpikeMenuModel.Row) -> String {
        let name = row.device.name
        switch row.state {
        case .connected:
            return "✓ \(name)"
        case .notConnected:
            return "\(name)"
        case .connecting:
            return "\(name) — connecting…"
        case .connectedAfter(let elapsed):
            let seconds = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            return "✓ \(name) — connected in \(String(format: "%.1f", seconds)) s"
        case .failed(let failure):
            return "\(name) — \(failure.message)"
        }
    }
}
