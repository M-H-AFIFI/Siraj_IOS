import Foundation

public enum AutoScrollPace {
    public static let steps: [Int] = [20, 30, 40, 50, 60, 75, 90, 105, 120, 150, 180, 240, 300]
    public static let defaultSeconds: Int = 90
    private static let scrollHold: Double = 0.12

    public static func nearest(_ seconds: Int) -> Int {
        steps.min { abs($0 - seconds) < abs($1 - seconds) } ?? defaultSeconds
    }

    public static func indexOf(_ seconds: Int) -> Int {
        steps.firstIndex(of: nearest(seconds)) ?? 6
    }

    public static func longer(_ seconds: Int) -> Int {
        let next = min(steps.count - 1, indexOf(seconds) + 1)
        return steps[next]
    }

    public static func shorter(_ seconds: Int) -> Int {
        let prev = max(0, indexOf(seconds) - 1)
        return steps[prev]
    }

    public static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    public static func scrollFraction(_ progress: Double) -> Double {
        let denom = 1.0 - 2.0 * scrollHold
        guard denom > 0 else { return 0 }
        return min(1.0, max(0.0, (progress - scrollHold) / denom))
    }

    public static func progressAt(_ fraction: Double) -> Double {
        let clamped = min(1.0, max(0.0, fraction))
        return scrollHold + clamped * (1.0 - 2.0 * scrollHold)
    }
}
