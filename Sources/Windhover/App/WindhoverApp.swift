import AppKit
import SwiftUI

struct WindhoverApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Windhover", id: "control") {
            ControlWindow(model: model)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 780, height: 640)

        MenuBarExtra("Windhover", systemImage: model.isShowing ? "eyeglasses" : "eyeglasses.slash") {
            MenuPanel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--selftest") {
            exit(SelfTest.run() ? 0 : 1)
        }
        WindhoverApp.main()
    }
}
