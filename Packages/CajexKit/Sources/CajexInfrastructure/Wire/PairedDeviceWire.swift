import Foundation
import CajexDomain

struct PairedDeviceWire: Decodable {
    let deviceId: String?
    let name: String?
    let platform: String?
    let pairedAtUnixMilli: ProtoInt64Wire?
    let lastSeenAtUnixMilli: ProtoInt64Wire?
    let revoked: Bool?

    func toDto() -> PairedDeviceDto {
        PairedDeviceDto(
            deviceId: deviceId ?? "",
            name: name ?? "",
            platform: platform ?? "ios",
            pairedAtUnixMilli: pairedAtUnixMilli?.value ?? 0,
            lastSeenAtUnixMilli: lastSeenAtUnixMilli?.value ?? 0,
            revoked: revoked ?? false
        )
    }
}
