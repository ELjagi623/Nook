import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let initialCharacter = CharacterCatalog.initial
    private var petWindowController: PetWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let mainMenu = NSMenu()
        let applicationMenuItem = NSMenuItem()
        let applicationMenu = NSMenu()
        applicationMenu.addItem(
            withTitle: "退出 Nook",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        applicationMenuItem.submenu = applicationMenu
        mainMenu.addItem(applicationMenuItem)
        NSApplication.shared.mainMenu = mainMenu

        let controller = PetWindowController(character: Self.initialCharacter)
        petWindowController = controller
        controller.show()
    }

    func applicationWillTerminate(_ notification: Notification) {
        petWindowController?.shutdown()
    }
}
