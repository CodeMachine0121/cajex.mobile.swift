import Foundation

struct ListBoardsRequestWire: Encodable {
    let projectId: String
    let includeClosed: Bool
}
