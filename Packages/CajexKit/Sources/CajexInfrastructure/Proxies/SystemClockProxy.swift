import Foundation
import CajexDomain

/// System wall clock implementing `IClockProxy`.
public struct SystemClockProxy: IClockProxy {
    public init() {}

    public func now() -> Date {
        Date()
    }
}
