import AppKit
import SwiftUI

struct LumaAnchorApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("LumaAnchor", id: "control") {
            MenuPanel(model: model)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 440, height: (NSScreen.main?.visibleFrame.height ?? 1100) / 2)

        MenuBarExtra("LumaAnchor", systemImage: model.isShowing ? "eyeglasses" : "eyeglasses.slash") {
            MenuPanel(model: model, fixedHeight: 640)
        }
        .menuBarExtraStyle(.window)

        Window("Settings", id: "settings") {
            SettingsView(model: model)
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
