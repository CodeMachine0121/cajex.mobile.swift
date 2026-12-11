import Foundation
import CajexDomain

let fixtureNow = Date(timeIntervalSince1970: 1_700_000_000)

func makeCredential(
    endpoint: String = "http://100.64.0.10:41643",
    deviceId: String = "dev-1",
    deviceName: String = "iPhone",
    accessToken: String = "cjx_at_valid",
    accessTokenValidFor: TimeInterval = 3600,
    refreshToken: String = "cjx_rt_valid",
    refreshTokenValidFor: TimeInterval = 86_400
) -> DeviceCredential {
    DeviceCredential(
        endpointURLString: endpoint,
        deviceId: deviceId,
        deviceName: deviceName,
        devicePlatform: "ios",
        accessToken: accessToken,
        accessTokenExpiresAtUnixMilli: Int64((fixtureNow.timeIntervalSince1970 + accessTokenValidFor) * 1000),
        refreshToken: refreshToken,
        refreshTokenExpiresAtUnixMilli: Int64((fixtureNow.timeIntervalSince1970 + refreshTokenValidFor) * 1000),
        pairedAtUnixMilli: Int64(fixtureNow.timeIntervalSince1970 * 1000)
    )
}
