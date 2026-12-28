import SwiftUI

@main struct ExamplesApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate

    var body: some Scene {
        Window("LazyReorder Examples", id: "examples") {
            ExamplesWindow { $0.content }
        }
        // Each page paints its window itself, up to the top edge.
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1_280, height: 800)
        // The window can't be made smaller than what `ExamplesWindow` asks for.
        .windowResizability(.contentMinSize)
        .commands { SidebarCommands() }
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
