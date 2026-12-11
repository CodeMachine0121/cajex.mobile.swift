import Foundation

public enum ChangeKindVo: String, Equatable, Sendable {
    case added
    case modified
    case deleted
    case renamed
    case unknown
}
