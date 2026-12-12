import Foundation
import CajexDomain

struct MockFeatureClockProxy: IClockProxy, Sendable {
    let currentDate: Date
    func now() -> Date { currentDate }
}
