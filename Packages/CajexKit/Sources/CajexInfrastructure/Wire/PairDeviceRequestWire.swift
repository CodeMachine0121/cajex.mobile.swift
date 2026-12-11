import Foundation

struct PairDeviceRequestWire: Encodable {
    let code: String
    let deviceName: String
    let devicePlatform: String
}
