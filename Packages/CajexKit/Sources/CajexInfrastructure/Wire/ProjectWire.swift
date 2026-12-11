import Foundation
import CajexDomain

struct ProjectWire: Decodable {
    let projectId: String?
    let name: String?
    let rootPath: String?
    let open: Bool?
    let currentBranch: String?

    func toDto() -> ProjectDto {
        ProjectDto(
            projectId: projectId ?? "",
            name: name ?? "",
            rootPath: rootPath ?? "",
            isOpen: open ?? false,
            currentBranch: currentBranch ?? ""
        )
    }
}
