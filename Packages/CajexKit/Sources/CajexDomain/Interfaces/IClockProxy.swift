import Foundation

/// Deterministic clock capability for domain expiry checks and testing.
public protocol IClockProxy: Sendable {
    func now() -> Date
}
