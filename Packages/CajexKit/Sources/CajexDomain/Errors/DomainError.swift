import Foundation

/// Typed domain errors crossing infrastructure -> application -> features without leaking transport details.
public enum DomainError: Error, Equatable, Sendable {
    case tailscaleUnavailable(String)
    /// A request would have left the phone in cleartext outside the tailnet, so it was never sent.
    case insecureTransportRefused(String)
    /// The request could not get through the embedded node's local tailnet proxy (refused, dropped or timed out while
    /// the node reported running), which usually means iOS reclaimed the node's sockets during suspension.
    case tailnetProxyUnreachable(String)
    case invalidEndpoint(String)
    case invalidPairingPayload(String)
    case invalidArgument(String)
    case pairingCodeInvalid
    case unauthenticated(String)
    case permissionDenied(String)
    case notFound(String)
    case alreadyExists(String)
    case failedPrecondition(String)
    case duplicateOperationInFlight(String)
    case networkTimeout(String)
    case storageFailure(String)
    case serverError(String)

    public var userMessage: String {
        switch self {
        case .tailscaleUnavailable(let detail):
            return "Tailscale 網路未就緒或無法連上 Daemon：\(detail)"
        case .insecureTransportRefused(let detail):
            return "為保護裝置憑證與終端機內容，已拒絕在 Tailscale 網路之外以明文連線至 Daemon：\(detail)"
        case .tailnetProxyUnreachable(let detail):
            return "內嵌 Tailscale 的本機連線已失效，已嘗試重建節點；非等冪操作不會自動重送：\(detail)"
        case .invalidEndpoint(let detail):
            return "Daemon 位址格式無效：\(detail)"
        case .invalidPairingPayload(let detail):
            return "配對資訊無效：\(detail)"
        case .invalidArgument(let detail):
            return "請求參數無效：\(detail)"
        case .pairingCodeInvalid:
            return "配對碼無效、已過期或已使用，請在本機重新產生。"
        case .unauthenticated(let detail):
            return "裝置憑證已失效或已撤銷，請重新配對（\(detail)）。"
        case .permissionDenied(let detail):
            return "操作權限不足：\(detail)"
        case .notFound(let detail):
            return "找不到目標資源：\(detail)"
        case .alreadyExists(let detail):
            return "資源已存在：\(detail)"
        case .failedPrecondition(let detail):
            return "目前狀態無法執行此操作：\(detail)"
        case .duplicateOperationInFlight(let operation):
            return "「\(operation)」已在執行中，為避免重複副作用已攔截重送。"
        case .networkTimeout(let detail):
            return "行動網路逾時（未自動重送非等冪操作）：\(detail)"
        case .storageFailure(let detail):
            return "Keychain 安全儲存存取失敗：\(detail)"
        case .serverError(let detail):
            return "Daemon 發生錯誤：\(detail)"
        }
    }
}
