import Foundation

struct PetPointerTracker {
    struct Release {
        let wasDrag: Bool
        let velocity: CGVector
    }

    private struct Sample {
        let position: CGPoint
        let time: TimeInterval
    }

    static let dragThreshold: CGFloat = 5
    static let sampleWindow: TimeInterval = 0.12
    private(set) var isPressed = false
    private(set) var isDragging = false
    private(set) var startPoint: CGPoint = .zero
    private(set) var startOrigin: CGPoint = .zero
    private var samples: [Sample] = []

    mutating func begin(at point: CGPoint, origin: CGPoint, time: TimeInterval) {
        reset()
        guard Self.isValid(point), time.isFinite else { return }
        isPressed = true
        startPoint = point
        startOrigin = origin
        samples = [Sample(position: point, time: time)]
    }

    mutating func update(at point: CGPoint, time: TimeInterval) {
        guard isPressed, Self.isValid(point), time.isFinite,
              time >= (samples.last?.time ?? time) else { return }
        let delta = CGPoint(x: point.x - startPoint.x, y: point.y - startPoint.y)
        if hypot(delta.x, delta.y) >= Self.dragThreshold { isDragging = true }
        if samples.last?.time == time { samples.removeLast() }
        samples.append(Sample(position: point, time: time))
        // Keep one anchor before the time window for coalesced mouse events.
        while samples.count > 2 && samples[1].time < time - Self.sampleWindow {
            samples.removeFirst()
        }
    }

    var velocity: CGVector {
        guard let first = samples.first, let last = samples.last,
              last.time - first.time > 0.001 else { return .zero }
        let startTime = max(first.time, last.time - Self.sampleWindow)
        var startPosition = first.position
        if startTime > first.time, samples.count >= 2 {
            let next = samples[1]
            let interval = next.time - first.time
            if interval > 0 {
                let fraction = min(1, (startTime - first.time) / interval)
                startPosition = CGPoint(
                    x: first.position.x + (next.position.x - first.position.x) * fraction,
                    y: first.position.y + (next.position.y - first.position.y) * fraction
                )
            }
        }
        let duration = last.time - startTime
        guard duration > 0.001 else { return .zero }
        return CGVector(
            dx: (last.position.x - startPosition.x) / duration,
            dy: (last.position.y - startPosition.y) / duration
        )
    }

    func proposedOrigin(at point: CGPoint) -> CGPoint {
        CGPoint(x: startOrigin.x + point.x - startPoint.x, y: startOrigin.y + point.y - startPoint.y)
    }

    mutating func end(at point: CGPoint, time: TimeInterval) -> Release? {
        guard isPressed else { return nil }
        update(at: point, time: time)
        let release = Release(wasDrag: isDragging, velocity: velocity)
        reset()
        return release
    }

    mutating func reset() {
        isPressed = false
        isDragging = false
        samples.removeAll(keepingCapacity: true)
    }

    private static func isValid(_ point: CGPoint) -> Bool {
        point.x.isFinite && point.y.isFinite
    }
}
