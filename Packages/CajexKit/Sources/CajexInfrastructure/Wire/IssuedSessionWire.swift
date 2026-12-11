import Foundation
import CajexDomain

struct IssuedSessionWire: Decodable {
    let device: PairedDeviceWire?
    let accessToken: String?
    let accessTokenExpiresAtUnixMilli: ProtoInt64Wire?
    let refreshToken: String?
    let refreshTokenExpiresAtUnixMilli: ProtoInt64Wire?

    func toDto() -> IssuedSessionDto {
        IssuedSessionDto(
            device: device?.toDto() ?? PairedDeviceDto(
                deviceId: "", name: "iPhone", platform: "ios",
                pairedAtUnixMilli: 0, lastSeenAtUnixMilli: 0, revoked: false
            ),
            accessToken: accessToken ?? "",
            accessTokenExpiresAtUnixMilli: accessTokenExpiresAtUnixMilli?.value ?? 0,
            refreshToken: refreshToken ?? "",
            refreshTokenExpiresAtUnixMilli: refreshTokenExpiresAtUnixMilli?.value ?? 0
        )
    }
}
