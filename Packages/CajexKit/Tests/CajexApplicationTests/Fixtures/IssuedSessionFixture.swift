import Foundation
import CajexDomain

func makeIssuedSession(
    deviceId: String = "dev-new",
    deviceName: String = "James iPhone",
    accessToken: String = "cjx_at_issued",
    refreshToken: String = "cjx_rt_issued"
) -> IssuedSessionDto {
    IssuedSessionDto(
        device: PairedDeviceDto(
            deviceId: deviceId, name: deviceName, platform: "ios",
            pairedAtUnixMilli: 1_700_000_000_000, lastSeenAtUnixMilli: 1_700_000_000_000, revoked: false
        ),
        accessToken: accessToken,
        accessTokenExpiresAtUnixMilli: Int64((fixtureNow.timeIntervalSince1970 + 3600) * 1000),
        refreshToken: refreshToken,
        refreshTokenExpiresAtUnixMilli: Int64((fixtureNow.timeIntervalSince1970 + 86_400) * 1000)
    )
}
