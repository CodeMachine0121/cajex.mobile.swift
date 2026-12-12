import Foundation

struct FreezeProjectsRequestWire: Encodable {
    let project: String?
    let all: Bool?
}
