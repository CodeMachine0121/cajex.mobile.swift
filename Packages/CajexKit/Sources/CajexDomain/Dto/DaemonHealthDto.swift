import Foundation

public struct DaemonHealthDto: Equatable, Sendable {
    public let serving: Bool
    public let version: String
    public let processId: Int32

    public init(serving: Bool, version: String, processId: Int32) {
        self.serving = serving
        self.version = version
        self.processId = processId
    }
}
