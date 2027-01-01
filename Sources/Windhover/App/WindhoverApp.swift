import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var openControl: (() -> Void)?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        Self.openControl?()
        sender.activate(ignoringOtherApps: true)
        return false
    }
}

private struct MenuBarIcon: View {
    let isShowing: Bool
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(systemName: isShowing ? "eyeglasses" : "eyeglasses.slash")
            .onAppear { AppDelegate.openControl = { openWindow(id: "control") } }
    }
}

struct WindhoverApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel()

    var body: some Scene {
        Window("Windhover", id: "control") {
            ControlWindow(model: model)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 780, height: 640)

        MenuBarExtra {
            MenuPanel(model: model)
        } label: {
            MenuBarIcon(isShowing: model.isShowing)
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
