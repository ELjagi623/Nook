import AppKit
import SwiftUI

@main
@MainActor
struct NookRuntimeChecks {
    static func main() {
        let application = NSApplication.shared
        let delegate = RuntimeCheckDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class RuntimeCheckDelegate: NSObject, NSApplicationDelegate {
    private var controller: PetWindowController?
    private var timer: Timer?
    private var eventMonitor: Any?
    private var lastState = ""
    private var capturedActivities: Set<String> = []
    private var auditIndex = -1
    private var auditTime: TimeInterval = 0
    private var directionAuditIndex = -1
    private var directionTarget: CGPoint?
    private var directionArrival: CGPoint?
    private var capturedDirection = false
    private let started = ProcessInfo.processInfo.systemUptime
    private let directory = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("runtime-checks-v07")

    func applicationDidFinishLaunching(_ notification: Notification) {
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let mainMenu = NSMenu()
        let item = NSMenuItem()
        let submenu = NSMenu()
        submenu.addItem(withTitle: "退出 Nook", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.submenu = submenu
        mainMenu.addItem(item)
        NSApplication.shared.mainMenu = mainMenu

        let defaults = UserDefaults(suiteName: "com.nook.runtime.checks.v07")!
        let controller = PetWindowController(character: AppDelegate.initialCharacter, defaults: defaults)
        self.controller = controller
        controller.show()
        if FileManager.default.fileExists(atPath: directory.appendingPathComponent("directions.done").path) {
            directionAuditIndex = PetMovementDirection.compass.count
        }
        if (try? String(contentsOf: directory.appendingPathComponent("audit.done"), encoding: .utf8)) == String(controller.animator.availablePoses.count) {
            auditIndex = controller.animator.availablePoses.count
        } else {
            controller.setPaused(true)
            log("POSE AUDIT begin count=\(controller.animator.availablePoses.count)")
        }
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] event in
            let time = event.timestamp
            let location = event.locationInWindow
            let type = event.type.rawValue
            MainActor.assumeIsolated {
                self?.log("INPUT type=\(type) timestamp=\(time) location=\(location)")
            }
            return event
        }
        log("LAUNCH origin=\(controller.panel.frame.origin) paused=\(controller.isPaused) visibleWindows=\(NSApplication.shared.windows.filter { $0.isVisible }.count)")
        let panel = controller.panel
        log("WINDOW size=\(panel.frame.size) level=\(panel.level.rawValue) opaque=\(panel.isOpaque) backgroundAlpha=\(panel.backgroundColor.alphaComponent) shadow=\(panel.hasShadow) titled=\(panel.styleMask.contains(.titled))")

        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.observe() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func advanceDirectionAudit() {
        guard let controller, directionAuditIndex < PetMovementDirection.compass.count else { return }
        if directionAuditIndex >= 0 {
            let direction = PetMovementDirection.compass[directionAuditIndex]
            if controller.locomotion.isActive {
                if !capturedDirection && controller.animator.activityElapsed >= 0.2 {
                    capture(activity: "direction-\(direction.rawValue)-moving", panel: controller.panel)
                    capturedDirection = true
                }
                if controller.locomotion.direction != direction { log("FAIL direction mismatch \(direction)") }
                return
            }
            if directionArrival == nil { directionArrival = controller.locomotion.position }
            guard !controller.sequencePlayer.isActive && controller.animator.transitionProgress == 1 else { return }
            let point = directionArrival!
            let target = directionTarget!
            let valid = hypot(point.x-target.x,point.y-target.y) <= 1.5 && controller.actionCategory == .idle &&
                controller.locomotion.velocity == .zero && controller.locomotion.targetPoint == nil
            log("\(valid ? "PASS" : "FAIL") DIRECTION \(direction.rawValue) arrived=\(point) target=\(target) idle=\(controller.animator.currentPose?.id ?? "fallback")")
            capture(activity: "direction-\(direction.rawValue)-idle", panel: controller.panel)
        }
        directionAuditIndex += 1
        if directionAuditIndex == PetMovementDirection.compass.count {
            try! Data("8".utf8).write(to: directory.appendingPathComponent("directions.done"))
            log("DIRECTION AUDIT end; normal scheduling resumed")
            return
        }
        let range = PetScreenBounds(visibleFrame: controller.panel.screen!.visibleFrame, windowSize: controller.panel.frame.size,
                                    safeInset: PetLocomotion.safeInset).originRange
        controller.setPaused(false)
        controller.panel.setFrameOrigin(CGPoint(x: range.midX,y:range.midY))
        controller.beginIdle()
        let direction = PetMovementDirection.compass[directionAuditIndex]
        let started = controller.beginLocomotion(direction: direction, manual: true, speedUnit: 0.5)
        if !started { log("FAIL DIRECTION start \(direction.rawValue)"); directionAuditIndex = PetMovementDirection.compass.count; return }
        directionTarget = controller.locomotion.targetPoint
        directionArrival = nil
        capturedDirection = false
        log("DIRECTION AUDIT start \(direction.rawValue) target=\(String(describing: directionTarget)) velocity=\(controller.locomotion.velocity) pose=\(controller.animator.currentPose?.id ?? "fallback") mirrored=\(controller.locomotionMatch?.mirrored ?? false)")
    }

    private func observe() {
        guard let controller else { return }
        let panel = controller.panel
        let now = ProcessInfo.processInfo.systemUptime
        if auditIndex < controller.animator.availablePoses.count {
            if now - auditTime >= 0.3 {
                if auditIndex >= 0 { capture(activity: "audit-\(controller.animator.currentPose!.id)", panel: panel) }
                auditIndex += 1
                auditTime = now
                if auditIndex < controller.animator.availablePoses.count {
                    controller.animator.showPose(controller.animator.availablePoses[auditIndex])
                    controller.animator.setActivity(.idle)
                } else {
                    controller.beginIdle()
                    controller.setPaused(false)
                    let range = PetScreenBounds(visibleFrame: panel.screen!.visibleFrame, windowSize: panel.frame.size,
                                                safeInset: PetLocomotion.safeInset).originRange
                    panel.setFrameOrigin(CGPoint(x: range.midX, y: range.midY))
                    controller.beginIdle()
                    try! Data(String(controller.animator.availablePoses.count).utf8).write(to: directory.appendingPathComponent("audit.done"))
                    log("POSE AUDIT end; normal scheduling resumed")
                }
            }
        }
        if auditIndex >= controller.animator.availablePoses.count { advanceDirectionAudit() }
        if let previous = controller.animator.previousSprite,
           controller.animator.transitionProgress > 0 && controller.animator.transitionProgress < 1 {
            let key = "fade-\(previous.resourceName)-\(controller.animator.sprite.resourceName)"
            if !capturedActivities.contains(key) {
                capture(activity: key, panel: panel)
                capturedActivities.insert(key)
            }
        }
        let activity = String(describing: controller.animator.activity)
        let point = panel.frame.origin
        let poseID = controller.animator.currentPose?.id ?? "fallback"
        let motion = controller.locomotion
        let match = controller.locomotionMatch
        let target = motion.targetPoint.map { "(\(Int($0.x.rounded())),\(Int($0.y.rounded())))" } ?? "none"
        let velocity = "(\(String(format: "%.2f", motion.velocity.dx)),\(String(format: "%.2f", motion.velocity.dy)))"
        let state = "pose=\(poseID) category=\(controller.actionCategory) activity=\(activity) facing=\(controller.animator.facing) paused=\(controller.isPaused) physics=\(controller.physics.isActive) origin=(\(Int(point.x.rounded())),\(Int(point.y.rounded()))) target=\(target) velocity=\(velocity) angle=\(atan2(motion.velocity.dy,motion.velocity.dx)) direction=\(motion.direction.rawValue) mirrored=\(match?.mirrored ?? false) type=\(motion.type.rawValue) match=\(match?.reason.rawValue ?? "none") cooldown=\(String(format: "%.2f",controller.recoveryCooldown))"
        if state != lastState {
            log(state)
            lastState = state
        }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: -0.5, dy: -0.5).contains(panel.frame) }) {
            log("FAIL outside visibleFrame: \(panel.frame)")
        }
        let renderID = "\(poseID)-\(activity)"
        if !capturedActivities.contains(renderID), controller.animator.activityElapsed >= 0.04, controller.animator.transitionProgress == 1 {
            capture(activity: renderID, panel: panel)
            capturedActivities.insert(renderID)
        }
    }

    private func capture(activity: String, panel: NSPanel) {
        guard let view = panel.contentView,
              let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            log("FAIL cannot render \(activity)")
            return
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        guard bitmap.hasAlpha, !bitmap.isPlanar, bitmap.bitsPerSample == 8,
              let data = bitmap.bitmapData else {
            log("FAIL unsupported alpha bitmap for \(activity)")
            return
        }
        let alphaOffset = bitmap.bitmapFormat.contains(.alphaFirst) ? 0 : bitmap.samplesPerPixel - 1
        let alpha = Double(data[alphaOffset]) / 255
        var clear = 0
        var visible = 0
        var minX = bitmap.pixelsWide, minY = bitmap.pixelsHigh, maxX = 0, maxY = 0
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let index = y * bitmap.bytesPerRow + x * bitmap.samplesPerPixel + alphaOffset
                if data[index] == 0 { clear += 1 } else {
                    visible += 1
                    minX = min(minX,x); minY = min(minY,y); maxX = max(maxX,x); maxY = max(maxY,y)
                }
            }
        }
        let corners = [(0,0),(bitmap.pixelsWide-1,0),(0,bitmap.pixelsHigh-1),(bitmap.pixelsWide-1,bitmap.pixelsHigh-1)]
        let cornersClear = corners.allSatisfy { x,y in data[y * bitmap.bytesPerRow + x * bitmap.samplesPerPixel + alphaOffset] == 0 }
        let result = cornersClear && visible > 0 && clear > 0 ? "PASS" : "FAIL"
        log("\(result) RENDER \(activity) cornerAlpha=\(alpha) clear=\(clear) visible=\(visible) bounds=(\(minX),\(minY),\(maxX),\(maxY)) poseY=\(controller!.animator.pose.scaleY)")
        try! bitmap.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent("\(activity).png"))
    }

    private func log(_ message: String) {
        let path = directory.appendingPathComponent("events.log")
        if !FileManager.default.fileExists(atPath: path.path) {
            FileManager.default.createFile(atPath: path.path, contents: nil)
        }
        let handle = try! FileHandle(forWritingTo: path)
        try! handle.seekToEnd()
        let time = String(format: "%.2f", ProcessInfo.processInfo.systemUptime - started)
        try! handle.write(contentsOf: Data("\(time) \(message)\n".utf8))
        try! handle.close()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let controller {
            log("QUIT origin=\(controller.panel.frame.origin) paused=\(controller.isPaused)")
            controller.shutdown()
        }
        timer?.invalidate()
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
    }
}
