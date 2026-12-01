import AppKit
import Darwin

@main
@MainActor
struct NookSoakChecks {
    static func main() {
        let app = NSApplication.shared
        let delegate = SoakDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class SoakDelegate: NSObject, NSApplicationDelegate {
    private var controller: PetWindowController?
    private var observer: Timer?
    private var began: TimeInterval = 0
    private var cpuStart: Double = 0
    private var rssStart: Int64 = 0
    private var lastState = ""
    private var progressTime: TimeInterval = 0
    private var previousRemaining: TimeInterval = .infinity
    private var samples = 0
    private var violations: [String] = []
    private var occupancy: [String:Int] = [:]
    private var sequenceStarts: [String:Int] = [:]
    private var previousSequence: String?
    private var maxCPU: Double = 0
    private var previousCPU: Double = 0
    private var previousWall: Double = 0
    private var maxRSS: Int64 = 0
    private var transitions = 0
    private let directory = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("soak-v07")

    private func usage() -> (Double,Int64) {
        var data = rusage()
        getrusage(RUSAGE_SELF, &data)
        let cpu = Double(data.ru_utime.tv_sec + data.ru_stime.tv_sec) + Double(data.ru_utime.tv_usec + data.ru_stime.tv_usec)/1_000_000
        return (cpu,Int64(data.ru_maxrss))
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        try! FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
        let defaults=UserDefaults(suiteName:"com.nook.soak.v07")!
        defaults.removePersistentDomain(forName:"com.nook.soak.v07")
        let c=PetWindowController(character:AppDelegate.initialCharacter,defaults:defaults)
        controller=c;c.show()
        began=ProcessInfo.processInfo.systemUptime;progressTime=began
        (cpuStart,rssStart)=usage();previousCPU=cpuStart;previousWall=began
        log("START duration=600s visibleWindows=\(NSApp.windows.filter(\.isVisible).count) timerCount=\(c.updateTimerCount) alpha=\(c.panel.backgroundColor.alphaComponent)")
        observer=Timer(timeInterval:1,repeats:true) { [weak self] _ in MainActor.assumeIsolated {self?.sample()} }
        RunLoop.main.add(observer!,forMode:.common)
    }
    private func sample() {
        guard let c=controller else {return}
        let now=ProcessInfo.processInfo.systemUptime, elapsed=now-began
        let (cpu,rss)=usage()
        maxRSS=max(maxRSS,rss)
        maxCPU=max(maxCPU,(cpu-previousCPU)/max(0.001,now-previousWall)*100)
        previousCPU=cpu;previousWall=now;samples += 1
        let id=c.activeSequenceID?.rawValue ?? "idle"
        let state="\(id):\(c.sequencePlayer.index):\(c.animator.currentPose?.id ?? "fallback")"
        if id != previousSequence {sequenceStarts[id,default:0] += 1;previousSequence=id}
        let bucket = c.physics.isActive ? "impulse/physics" : c.wallClimb != nil ? "wall-climb" : c.locomotion.isActive ? "locomotion" : c.actionCategory.rawValue
        occupancy[bucket,default:0] += 1
        if state != lastState {
            transitions += 1;progressTime=now;lastState=state
            log("STATE t=\(String(format:"%.2f",elapsed)) sequence=\(id) step=\(c.sequencePlayer.index) generation=\(c.sequencePlayer.generation) pose=\(c.animator.currentPose?.id ?? "fallback") category=\(c.actionCategory.rawValue) origin=\(c.panel.frame.origin)")
        }
        if c.sequencePlayer.remaining != previousRemaining { progressTime=now }
        previousRemaining=c.sequencePlayer.remaining
        if !c.isPaused && now-progressTime>65 && c.sequencePlayer.isActive {fail("stuck sequence \(state)")}
        if c.updateTimerCount != 1 {fail("production timer count \(c.updateTimerCount)")}
        if c.locomotion.isActive && c.physics.isActive {fail("movement ownership conflict")}
        if c.actionCategory == .sleep && (c.locomotion.isActive || c.wallClimb != nil) {fail("sleep movement")}
        if c.animator.sprite.image == nil {fail("blank image")}
        let silhouette=c.animator.visibleRect(in:c.panel.frame.size,animated:true).offsetBy(dx:c.panel.frame.minX,dy:c.panel.frame.minY)
        if let screen=c.panel.screen, !screen.visibleFrame.insetBy(dx:-1,dy:-1).contains(silhouette) {fail("visible silhouette outside visibleFrame")}
        if Int(elapsed)%60 == 0 {log("SAMPLE t=\(Int(elapsed)) cpu=\((cpu-cpuStart)/max(1,elapsed)*100) maxRSS=\(rss) transitions=\(transitions)")}
        if elapsed>=600 {
            let report:[String:Any] = ["wallSeconds":elapsed,"samples":samples,"violations":violations,"occupancySeconds":occupancy,
                "sequenceStarts":sequenceStarts,"transitions":transitions,"cpuSeconds":cpu-cpuStart,"meanCPUPercent":(cpu-cpuStart)/elapsed*100,
                "maxOneSecondCPUPercent":maxCPU,"initialPeakRSSBytes":rssStart,"finalPeakRSSBytes":maxRSS,"productionTimers":c.updateTimerCount,
                "observerTimers":1,"result":violations.isEmpty ? "passed" : "failed"]
            try! JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:directory.appendingPathComponent("result.json"))
            log("DONE wallSeconds=\(elapsed) violations=\(violations.count)")
            observer?.invalidate();observer=nil;c.shutdown();NSApp.terminate(nil)
        }
    }
    private func fail(_ message:String) {if !violations.contains(message) {violations.append(message);log("FAIL \(message)")}}
    private func log(_ text:String) {
        let url=directory.appendingPathComponent("events.log")
        if !FileManager.default.fileExists(atPath:url.path) {FileManager.default.createFile(atPath:url.path,contents:nil)}
        if let file=try? FileHandle(forWritingTo:url) {_ = try? file.seekToEnd();try? file.write(contentsOf:Data((text+"\n").utf8));try? file.close()}
    }
}
