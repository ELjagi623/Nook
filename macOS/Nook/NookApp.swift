import AppKit

@main
@MainActor
struct NookApp {
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)

        // NSApplication's delegate is weak; retain it throughout the run loop.
        withExtendedLifetime(delegate) {
            application.run()
        }
    }
}
