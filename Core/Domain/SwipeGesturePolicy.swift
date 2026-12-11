import Foundation

public enum SwipeDecision: String, Codable, Sendable { case pass, like }

/// Native gesture policy, independent of server composition or account state.
public enum SwipeGesturePolicy {
    public static func isHorizontal(x: Double, y: Double) -> Bool {
        x.isFinite && y.isFinite && abs(x) > abs(y) * 1.5
    }

    public static func threshold(width: Double) -> Double { min(140, max(80, width * 0.28)) }

    public static func decision(x: Double, y: Double, velocityX: Double, width: Double) -> SwipeDecision? {
        guard width.isFinite, width > 0, velocityX.isFinite, isHorizontal(x: x, y: y) else { return nil }
        let distance = abs(x) >= threshold(width: width)
        // A flick must have deliberate travel and continue in the same direction.
        let flick = abs(x) >= 24 && abs(velocityX) >= 800 && x * velocityX > 0
        guard distance || flick else { return nil }
        return x > 0 ? .like : .pass
    }

    public static func progress(x: Double, width: Double) -> Double {
        guard x.isFinite, width.isFinite, width > 0 else { return 0 }
        return min(1, abs(x) / threshold(width: width))
    }
}
