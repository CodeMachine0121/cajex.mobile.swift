import Foundation

/// Parses either a scanned `cajex://pair?endpoint=...&code=...` QR URI or manual host + pairing code inputs.
/// Pairing codes are the short `NNN-NNN` 6-digit codes shown by the Cajex TUI Remote pop-up (8-char codes are also accepted).
public struct PairingPayloadDomain: Equatable, Sendable {
    public let endpoint: DaemonEndpointVo
    public let normalizedCode: String

    public init(qrURIString: String) throws {
        let trimmed = qrURIString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "cajex",
              components.host?.lowercased() == "pair"
        else {
            throw DomainError.invalidPairingPayload("QR 碼格式必須為 cajex://pair?endpoint=...&code=...")
        }
        let items = components.queryItems ?? []
        let endpointRaw = items.first(where: { $0.name == "endpoint" })?.value ?? ""
        let codeRaw = items.first(where: { $0.name == "code" })?.value ?? ""
        try self.init(endpointRaw: endpointRaw, codeRaw: codeRaw)
    }

    public init(endpointRaw: String, codeRaw: String) throws {
        self.endpoint = try DaemonEndpointVo(rawInput: endpointRaw)
        let stripped = codeRaw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: " ", with: "")
            .uppercased()
        if stripped.count == 6, stripped.allSatisfy(\.isNumber) {
            self.normalizedCode = "\(stripped.prefix(3))-\(stripped.suffix(3))"
        } else if stripped.count == 8, stripped.allSatisfy({ $0.isLetter || $0.isNumber }) {
            self.normalizedCode = "\(stripped.prefix(4))-\(stripped.suffix(4))"
        } else {
            throw DomainError.invalidPairingPayload("請輸入主機顯示的 6 位數配對碼（例：123-456），或 8 碼配對碼")
        }
    }

    /// What the user must see and confirm before a scanned QR code is redeemed. The pairing code is left out.
    public func toPreviewDto() -> PairingPreviewDto {
        PairingPreviewDto(host: endpoint.host, endpoint: endpoint.baseURL.absoluteString)
    }
}
