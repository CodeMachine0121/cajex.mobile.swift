import Foundation

/// Encapsulates Device Token expiry evaluation and refresh decisions.
public struct DeviceCredentialDomain: Equatable, Sendable {
    public let entity: DeviceCredential

    /// Refresh slightly ahead of expiry so mobile requests do not hit avoidable 401s.
    private let proactiveRefreshSkewSeconds: TimeInterval = 120

    public init(entity: DeviceCredential) {
        self.entity = entity
    }

    public func isAccessTokenUsable(at now: Date) -> Bool {
        let expiresAt = Date(timeIntervalSince1970: TimeInterval(entity.accessTokenExpiresAtUnixMilli) / 1000.0)
        return !entity.accessToken.isEmpty && now.addingTimeInterval(proactiveRefreshSkewSeconds) < expiresAt
    }

    public func isRefreshTokenUsable(at now: Date) -> Bool {
        let expiresAt = Date(timeIntervalSince1970: TimeInterval(entity.refreshTokenExpiresAtUnixMilli) / 1000.0)
        return !entity.refreshToken.isEmpty && now < expiresAt
    }

    public func endpoint() throws -> DaemonEndpointVo {
        try DaemonEndpointVo(rawInput: entity.endpointURLString)
    }

    public func toEntity() -> DeviceCredential {
        entity
    }
}

/// Parses either a scanned `cajex://pair?endpoint=...&code=...` QR URI or manual host + pairing code inputs.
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
        guard stripped.count >= 6 else {
            throw DomainError.invalidPairingPayload("請輸入有效的一次性配對碼")
        }
        if stripped.count == 8 {
            self.normalizedCode = "\(stripped.prefix(4))-\(stripped.suffix(4))"
        } else {
            self.normalizedCode = stripped
        }
    }
}

/// Bounded output buffer and status rules for viewing an Agent's focused output on mobile.
public struct AgentSessionDomain: Equatable, Sendable {
    public private(set) var outputText: String
    private let maxCharacters: Int

    public init(initialOutput: String = "", maxCharacters: Int = 32_000) {
        self.maxCharacters = max(1_024, maxCharacters)
        self.outputText = ""
        append(chunk: initialOutput)
    }

    public mutating func append(chunk: String) {
        guard !chunk.isEmpty else { return }
        outputText.append(chunk)
        if outputText.count > maxCharacters {
            let overflow = outputText.count - maxCharacters
            let dropIndex = outputText.index(outputText.startIndex, offsetBy: overflow)
            outputText = String(outputText[dropIndex...])
        }
    }

    public mutating func resetForReconnect() {
        outputText = ""
    }
}

/// Guards non-idempotent side-effecting operations (sending input bytes, starting agents, merging/removing worktrees,
/// stopping daemon) against blind automatic retries or accidental duplicate taps on unstable mobile networks.
public struct NonIdempotentGuardDomain: Equatable, Sendable {
    private var inFlightKeys: Set<String>

    public init(inFlightKeys: Set<String> = []) {
        self.inFlightKeys = inFlightKeys
    }

    public mutating func begin(operationKey: String, label: String) throws {
        if inFlightKeys.contains(operationKey) {
            throw DomainError.duplicateOperationInFlight(label)
        }
        inFlightKeys.insert(operationKey)
    }

    public mutating func finish(operationKey: String) {
        inFlightKeys.remove(operationKey)
    }

    public func isInFlight(operationKey: String) -> Bool {
        inFlightKeys.contains(operationKey)
    }
}
