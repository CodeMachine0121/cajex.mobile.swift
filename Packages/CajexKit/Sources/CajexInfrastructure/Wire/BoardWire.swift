import Foundation
import CajexDomain

struct BoardWire: Decodable {
    let boardId: String?
    let projectId: String?
    let name: String?
    let createdAtUnixMilli: ProtoInt64Wire?
    let closedAtUnixMilli: ProtoInt64Wire?

    func toDto() -> BoardDto {
        BoardDto(
            boardId: boardId ?? "",
            projectId: projectId ?? "",
            name: name ?? "",
            createdAtUnixMilli: createdAtUnixMilli?.value ?? 0,
            closedAtUnixMilli: closedAtUnixMilli?.value ?? 0
        )
    }
}
