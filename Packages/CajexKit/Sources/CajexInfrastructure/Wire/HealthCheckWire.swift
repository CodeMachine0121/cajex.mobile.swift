import Foundation

struct HealthCheckWire: Decodable {
    let status: String?
    let version: String?
    let processId: Int32?
}
