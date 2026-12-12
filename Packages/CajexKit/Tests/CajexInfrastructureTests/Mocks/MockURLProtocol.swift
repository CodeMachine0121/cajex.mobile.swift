import Foundation
import os

/// Foundation 標準接縫：只回放預設的 HTTP 回應（或傳輸錯誤）並記錄請求，不含任何業務邏輯。
/// 以主機名稱為鍵，讓各測試使用各自獨立的假主機，可平行執行。
final class MockURLProtocol: URLProtocol {
    enum Stub: Sendable {
        case response(statusCode: Int, body: Data)
        case transportError(URLError.Code)
    }

    struct RecordedRequest: Sendable {
        /// Label of the session that carried the request (see `makeSession(route:)`).
        let route: String?
        let path: String
        let authorization: String?
        let body: Data?
    }

    private struct Registry {
        var stubs: [String: Stub] = [:]
        var requests: [String: [RecordedRequest]] = [:]
    }

    private static let routeHeader = "X-Test-Route"

    private static let registry = OSAllocatedUnfairLock(initialState: Registry())

    static func register(host: String, stub: Stub) {
        registry.withLock { $0.stubs[host] = stub }
    }

    static func recordedRequests(host: String) -> [RecordedRequest] {
        registry.withLock { $0.requests[host] ?? [] }
    }

    /// `route` is sent as a header so a test can tell which session (tailnet / system network) carried a request.
    static func makeSession(route: String) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MockURLProtocol.self]
        configuration.httpAdditionalHeaders = [routeHeader: route]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let host = url.host else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let recorded = RecordedRequest(
            route: request.value(forHTTPHeaderField: Self.routeHeader),
            path: url.path,
            authorization: request.value(forHTTPHeaderField: "Authorization"),
            body: request.httpBody ?? request.httpBodyStream.map { stream in
                // URLSession hands the body to protocols as a stream; read it back as-is.
                stream.open()
                defer { stream.close() }
                var collected = Data()
                var buffer = [UInt8](repeating: 0, count: 4_096)
                while stream.hasBytesAvailable {
                    let count = stream.read(&buffer, maxLength: buffer.count)
                    if count <= 0 { break }
                    collected.append(buffer, count: count)
                }
                return collected
            }
        )
        let stub = Self.registry.withLock { registry -> Stub? in
            registry.requests[host, default: []].append(recorded)
            return registry.stubs[host]
        }

        switch stub {
        case .response(let statusCode, let body):
            guard let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: "HTTP/1.1", headerFields: nil) else {
                client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
                return
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        case .transportError(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case nil:
            client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
        }
    }

    override func stopLoading() {}
}
