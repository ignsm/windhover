import AppKit
import SwiftUI

struct LumaAnchorApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("LumaAnchor", id: "main") {
            MenuPanel(model: model)
        }
        .windowResizability(.contentSize)

        MenuBarExtra("LumaAnchor", systemImage: model.isShowing ? "eyeglasses" : "eyeglasses.slash") {
            MenuPanel(model: model)
        }
        .menuBarExtraStyle(.window)

        Window("Advanced Settings", id: "advanced") {
            AdvancedSettingsView(model: model)
        }
        .windowResizability(.contentSize)

        Window("Diagnostics", id: "diagnostics") {
            DiagnosticsView(model: model)
        }
        .windowResizability(.contentSize)
    }
}

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--selftest") {
            exit(SelfTest.run() ? 0 : 1)
        }
        LumaAnchorApp.main()
    }
}
