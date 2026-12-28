import SwiftUI

/// The window to drag in by hand.
struct DemoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate
    @State private var session = DemoSession()

    var body: some Scene {
        Window("LazyReorder", id: "demo") { DemoWindow(session: session) }
            .defaultSize(width: 1_040, height: 760)
            .commands {
                SidebarCommands()
                CommandMenu("Case") {
                    Button("Start Over") { session.startOver() }.keyboardShortcut("r")
                }
            }
    }

    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationDidFinishLaunching(_ notification: Notification) {
            // Started from a terminal there is no app bundle that says this is an app with windows.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
        }

        func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    }
}
