import Foundation

/// One line inside a unified diff hunk returned by `ChangeService/GetFileChange`.
public struct DiffLineDto: Equatable, Hashable, Sendable {
    public let kind: DiffLineKindVo
    public let oldNumber: Int32
    public let newNumber: Int32
    public let text: String
    public let noFinalNewline: Bool

    public init(
        kind: DiffLineKindVo,
        oldNumber: Int32,
        newNumber: Int32,
        text: String,
        noFinalNewline: Bool = false
    ) {
        self.kind = kind
        self.oldNumber = oldNumber
        self.newNumber = newNumber
        self.text = text
        self.noFinalNewline = noFinalNewline
    }
}
