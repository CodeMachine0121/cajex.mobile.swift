import Foundation

/// Kind of a single line inside a unified diff section.
public enum DiffLineKindVo: String, Equatable, Hashable, Sendable {
    case unchanged
    case removed
    case added
    case unknown
}
