import AppKit

@main
@MainActor
struct NookApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        // Like the Windows build (no taskbar button): live in the menu bar, not the Dock.
        application.setActivationPolicy(.accessory)

        // NSApplication's delegate is weak; retain it throughout the run loop.
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
