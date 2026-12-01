import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let initialCharacter = CharacterCatalog.initial
    private var petWindowController: PetWindowController?
    private var statusItem: PetStatusItem?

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
        statusItem = PetStatusItem(controller: controller)
    }

    func applicationWillTerminate(_ notification: Notification) {
        statusItem?.remove()
        petWindowController?.shutdown()
    }
}

// Menu bar counterpart of the Windows notification area icon.
@MainActor
final class PetStatusItem: NSObject, NSMenuDelegate {
    private let controller: PetWindowController
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu = NSMenu()

    init(controller: PetWindowController) {
        self.controller = controller
        super.init()
        item.button?.image = Self.avatar(from: controller.animator)
        item.button?.toolTip = "Nook 桌宠"
        item.button?.setAccessibilityLabel("Nook 桌宠")
        menu.autoenablesItems = false
        menu.delegate = self
        rebuild()
        item.menu = menu
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(item)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild()
    }

    private func rebuild() {
        menu.removeAllItems()
        add(controller.isHidden ? "显示小黑" : "隐藏小黑", #selector(toggleVisibility))
        add(controller.pauseMenuTitle, #selector(togglePause))
        add("召回到主屏", #selector(recall))
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 Nook", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        quit.target = NSApplication.shared
        menu.addItem(quit)
    }

    private func add(_ title: String, _ action: Selector) {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        menu.addItem(entry)
    }

    @objc private func toggleVisibility() { controller.toggleVisibility() }
    @objc private func togglePause() {
        controller.catchUpHiddenClock()
        controller.togglePause()
    }
    @objc private func recall() { controller.recall() }

    // The same bust on a mint disc as the Windows tray icon.
    static func avatar(from animator: PetAnimator, edge: CGFloat = 18) -> NSImage {
        let pose = animator.availablePoses.first { $0.id == "look_up_bust_01" }
        let sprite = animator.sprite(for: pose)
        let icon = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { canvas in
            NSColor(srgbRed: 196.0 / 255, green: 235.0 / 255, blue: 225.0 / 255, alpha: 1).setFill()
            NSBezierPath(ovalIn: canvas.insetBy(dx: canvas.width * 0.02, dy: canvas.height * 0.02)).fill()
            guard let image = sprite.image else { return true }
            let alpha = sprite.alphaBounds, size = image.size
            // alphaBounds is measured from the top; NSImage source rects start at the bottom.
            let crop = NSRect(x: alpha.minX * size.width, y: (1 - alpha.maxY) * size.height,
                              width: alpha.width * size.width, height: alpha.height * size.height)
            guard crop.width > 0, crop.height > 0 else { return true }
            let scale = 0.84 * min(canvas.width / crop.width, canvas.height / crop.height)
            let target = NSRect(x: canvas.midX - crop.width * scale / 2, y: canvas.midY - crop.height * scale / 2,
                                width: crop.width * scale, height: crop.height * scale)
            image.draw(in: target, from: crop, operation: .sourceOver, fraction: 1)
            return true
        }
        icon.isTemplate = false
        return icon
    }
}
