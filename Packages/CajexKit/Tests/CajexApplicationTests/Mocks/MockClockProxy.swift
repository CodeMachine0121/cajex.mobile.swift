import Foundation
import os
import CajexDomain

/// 極簡 Mock：回放測試設定的時間；測試可改設下一個時間點（例如模擬在背景停留多久）。
final class MockClockProxy: IClockProxy, Sendable {
    private let currentDate: OSAllocatedUnfairLock<Date>

    init(currentDate: Date) {
        self.currentDate = OSAllocatedUnfairLock(initialState: currentDate)
    }

    func set(now date: Date) {
        currentDate.withLock { $0 = date }
    }

    func now() -> Date { currentDate.withLock { $0 } }
}
