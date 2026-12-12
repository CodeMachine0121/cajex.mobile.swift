import Foundation
import CajexDomain
#if canImport(TailscaleKit)
import TailscaleKit
#endif

/// Embedded userspace Tailscale node built on `github.com/tailscale/libtailscale` (`TailscaleKit`).
///
/// - Node identity and login state persist in `stateDirectoryURL` (`Application Support/tailscale_state`),
///   so the iPhone keeps a stable Tailscale node across restarts.
/// - `makeSession` returns a `URLSession` whose traffic is proxied through the node's loopback SOCKS5 server
///   (`URLSessionConfiguration.tailscaleSession(node)`), so `DaemonProxy` reaches the Mac without the Tailscale app.
/// - Without the TailscaleKit XCFramework (see `Scripts/build-libtailscale-xcframework.sh`) the node reports
///   `.failed` and `makeSession` returns nil; `DaemonProxy` then refuses every non-HTTPS request instead of sending
///   it over the system network.
public actor TailscaleNodeProxy: ITailscaleNodeProxy {
    private let stateDirectoryURL: URL
    private let hostname: String
    private let settleTimeout: TimeInterval
    private var status: TailscaleNodeStatusVo = .stopped

    #if canImport(TailscaleKit)
    private var node: TailscaleNode?
    private var upTask: Task<Void, Never>?
    private var sessions: [String: URLSession] = [:]
    /// The rebuild in flight, shared by concurrent `rebuild()` callers and awaited by every other node operation, so
    /// nothing launches, closes or hands out sessions for a node that is half torn down.
    private var rebuildTask: Task<Void, Never>?
    #endif

    public init(stateDirectoryURL: URL, hostname: String, settleTimeout: TimeInterval = 8) {
        self.stateDirectoryURL = stateDirectoryURL
        self.settleTimeout = settleTimeout
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        let dashed = hostname.lowercased().unicodeScalars.map { allowed.contains($0) ? String($0) : "-" }.joined()
        let trimmed = dashed.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        self.hostname = trimmed.isEmpty ? "cajex-ios" : String(trimmed.prefix(63))
    }

    public func start() async -> TailscaleNodeStatusVo {
        #if canImport(TailscaleKit)
        await waitForPendingRebuild()
        sessions.removeAll()
        if node == nil {
            launchNode()
        }
        return await settledStatus()
        #else
        status = .failed("此版本未內嵌 TailscaleKit（請執行 Scripts/build-libtailscale-xcframework.sh），未經 tailnet 的明文連線將一律拒絕。")
        return status
        #endif
    }

    public func currentStatus() async -> TailscaleNodeStatusVo {
        #if canImport(TailscaleKit)
        await refreshStatus()
        #endif
        return status
    }

    public nonisolated func statusUpdates() -> AsyncStream<TailscaleNodeStatusVo> {
        AsyncStream { continuation in
            let task = Task {
                var lastStatus: TailscaleNodeStatusVo?
                while !Task.isCancelled {
                    let current = await self.currentStatus()
                    if current != lastStatus {
                        continuation.yield(current)
                        lastStatus = current
                    }
                    do {
                        try await Task.sleep(nanoseconds: current.isRunning ? 5_000_000_000 : 1_000_000_000)
                    } catch {
                        break
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func stop() async {
        #if canImport(TailscaleKit)
        await waitForPendingRebuild()
        upTask?.cancel()
        upTask = nil
        sessions.removeAll()
        if let node {
            do {
                try await node.close()
            } catch {
                status = .failed("關閉 Tailscale 節點失敗：\(error.localizedDescription)")
                self.node = nil
                return
            }
        }
        node = nil
        #endif
        status = .stopped
    }

    /// A `URLSession` routed through the embedded node, or nil when the node is not running
    /// (callers must then refuse any request that is not protected by TLS; see `DaemonTransportPolicyDomain`).
    public func makeSession(requestTimeout: TimeInterval, resourceTimeout: TimeInterval) async -> URLSession? {
        #if canImport(TailscaleKit)
        await waitForPendingRebuild()
        guard let node, await currentStatus().isRunning else { return nil }
        let cacheKey = "\(requestTimeout)/\(resourceTimeout)"
        if let cached = sessions[cacheKey] {
            return cached
        }
        do {
            let (configuration, _) = try await URLSessionConfiguration.tailscaleSession(node)
            configuration.timeoutIntervalForRequest = requestTimeout
            configuration.timeoutIntervalForResource = resourceTimeout
            configuration.waitsForConnectivity = false
            // Building the configuration suspends; a rebuild that began meanwhile retired this node, so its session
            // is not cached (it is still returned: the request fails fast and the caller's retry gets the new node).
            let session = URLSession(configuration: configuration)
            if self.node === node {
                sessions[cacheKey] = session
            }
            return session
        } catch {
            status = .failed("無法建立 Tailscale 代理連線：\(error.localizedDescription)")
            return nil
        }
        #else
        return nil
        #endif
    }

    /// tsnet opens the loopback SOCKS5 listener once per node and TailscaleKit caches its address, so after iOS
    /// reclaimed that listener during suspension the only way to a working proxy is a new node. The node identity and
    /// login live in `stateDirectoryURL`, so the new node rejoins the tailnet without asking the user to log in again.
    ///
    /// Only a running node is replaced: `tailscale_close` skips tearing down a node whose `up()` never completed, so
    /// closing one that still waits for login would leave it alive beside its replacement on the same state directory.
    /// Any other node is simply started.
    public func rebuild() async -> TailscaleNodeStatusVo {
        #if canImport(TailscaleKit)
        if await waitForPendingRebuild() {
            return await settledStatus()
        }
        await refreshStatus()
        // `refreshStatus()` suspends, so another caller may have begun a rebuild meanwhile: join it instead.
        if await waitForPendingRebuild() {
            return await settledStatus()
        }
        guard node != nil, status.isRunning else {
            return await start()
        }
        let task = Task { await self.replaceNode() }
        rebuildTask = task
        await task.value
        rebuildTask = nil
        return await settledStatus()
        #else
        return await start()
        #endif
    }

    #if canImport(TailscaleKit)
    /// Returns whether a rebuild was in flight (and has now finished).
    @discardableResult
    private func waitForPendingRebuild() async -> Bool {
        guard let rebuildTask else { return false }
        await rebuildTask.value
        return true
    }

    private func replaceNode() async {
        status = .starting
        upTask?.cancel()
        upTask = nil
        sessions.removeAll()
        let previousNode = node
        node = nil
        // Ignoring a close failure is safe: libtailscale unregisters the handle before closing, so the old node is
        // unusable whatever the outcome, and its error (closing sockets iOS already reclaimed) leaves nothing for the
        // caller to act on. The replacement is launched either way so the user is not left without a tailnet path.
        try? await previousNode?.close()
        launchNode()
    }

    private func launchNode() {
        status = .starting
        do {
            try FileManager.default.createDirectory(
                at: stateDirectoryURL,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
            )
            var directoryValues = URLResourceValues()
            directoryValues.isExcludedFromBackup = true
            var mutableDirectoryURL = stateDirectoryURL
            try mutableDirectoryURL.setResourceValues(directoryValues)

            let configuration = Configuration(
                hostName: hostname,
                path: stateDirectoryURL.path,
                authKey: nil,
                controlURL: kDefaultControlURL,
                ephemeral: false
            )
            let newNode = try TailscaleNode(config: configuration, logger: nil)
            node = newNode
            // `up()` blocks until the tailnet login completes, so it runs in a task owned (and cancelled) by this actor.
            upTask = Task { [weak self] in
                do {
                    try await newNode.up()
                } catch is CancellationError {
                    return
                } catch {
                    // A rebuild cancels this task and then closes the node, which makes `up()` fail; that failure
                    // belongs to the discarded node and must not overwrite the status of its replacement.
                    guard !Task.isCancelled else { return }
                    await self?.recordUpFailure(error)
                }
            }
        } catch {
            node = nil
            status = .failed("無法啟動內嵌 Tailscale：\(error.localizedDescription)")
        }
    }

    private func recordUpFailure(_ error: Error) {
        status = .failed("Tailscale 登入失敗：\(error.localizedDescription)")
    }

    private func refreshStatus() async {
        guard let node else { return }
        if case .failed = status, upTask == nil { return }
        do {
            let data = try await node.statusJSON()
            let wire = try JSONDecoder().decode(TailscaleStatusWire.self, from: data)
            status = wire.toVo()
        } catch {
            status = .failed("無法讀取 Tailscale 節點狀態：\(error.localizedDescription)")
        }
    }

    private func settledStatus() async -> TailscaleNodeStatusVo {
        let deadline = Date().addingTimeInterval(settleTimeout)
        await refreshStatus()
        while case .starting = status, Date() < deadline {
            do {
                try await Task.sleep(nanoseconds: 250_000_000)
            } catch {
                break
            }
            await refreshStatus()
        }
        return status
    }
    #endif
}
