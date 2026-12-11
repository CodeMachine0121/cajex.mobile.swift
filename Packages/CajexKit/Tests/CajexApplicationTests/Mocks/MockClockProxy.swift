import Foundation
import CajexDomain

/// 極簡 Mock：回放固定時間。
struct MockClockProxy: IClockProxy {
    let currentDate: Date

    func now() -> Date { currentDate }
}
