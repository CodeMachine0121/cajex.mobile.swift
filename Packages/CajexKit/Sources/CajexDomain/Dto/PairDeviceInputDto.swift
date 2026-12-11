import Foundation

public struct PairDeviceInputDto: Equatable, Sendable {
    public let endpointRaw: String
    public let pairingCode: String
    public let deviceName: String
    public let devicePlatform: String

    public init(endpointRaw: String, pairingCode: String, deviceName: String, devicePlatform: String = "ios") {
        self.endpointRaw = endpointRaw
        self.pairingCode = pairingCode
        self.deviceName = deviceName
        self.devicePlatform = devicePlatform
    }
}
