import Foundation
import CajexDomain

struct WorktreeWire: Decodable {
    let worktreeId: String?
    let projectId: String?
    let ownerName: String?
    let branch: String?
    let baseBranch: String?
    let checkoutPath: String?
    let repositoryPlace: String?

    func toDto() -> WorktreeDto {
        WorktreeDto(
            worktreeId: worktreeId ?? "",
            projectId: projectId ?? "",
            ownerName: ownerName ?? "",
            branch: branch ?? "",
            baseBranch: baseBranch ?? "",
            checkoutPath: checkoutPath ?? "",
            repositoryPlace: repositoryPlace ?? "."
        )
    }
}
