import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif
import CajexDomain
import CajexApplication
import CajexInfrastructure
import CajexFeatures

/// Composition Root: the single place in the iOS app that knows concrete Infrastructure implementations
/// and wires Infrastructure -> Application UseCases -> SwiftUI Features.
@MainActor
@Observable
public final class AppCompositionRoot {
    public let connectionViewModel: ConnectionViewModel
    public let projectsViewModel: ProjectsViewModel
    public let agentsViewModel: AgentsViewModel
    public let changesViewModel: ChangesViewModel
    public private(set) var pendingDeepLink: AppDeepLinkVo?

    private let agentUseCase: AgentControlUseCase
    private let workspaceUseCase: ProjectWorkspaceUseCase
    private let connectionUseCase: ConnectionUseCase
    #if canImport(UserNotifications)
    private var notificationDelegate: NotificationDeepLinkDelegate?
    #endif

    public init() {
        #if canImport(UIKit)
        let defaultName = UIDevice.current.name
        #else
        let defaultName = "iPhone"
        #endif

        // The embedded Tailscale node persists its identity under Application Support/tailscale_state.
        let tailscaleStateDirectory = URL.applicationSupportDirectory
            .appending(path: "tailscale_state", directoryHint: .isDirectory)
        let tailscaleNodeProxy = TailscaleNodeProxy(
            stateDirectoryURL: tailscaleStateDirectory,
            hostname: "cajex-ios-\(defaultName)"
        )
        let daemonProxy = DaemonProxy(tailscaleNodeProxy: tailscaleNodeProxy)
        let credentialRepository = CredentialRepository()
        let networkPathMonitor = NetworkPathMonitor()
        let clockProxy = SystemClockProxy()

        let connectionUseCase = ConnectionUseCase(
            daemonProxy: daemonProxy,
            credentialRepository: credentialRepository,
            clockProxy: clockProxy,
            tailscaleNodeProxy: tailscaleNodeProxy
        )
        let workspaceUseCase = ProjectWorkspaceUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemonProxy
        )
        let agentUseCase = AgentControlUseCase(
            connectionUseCase: connectionUseCase,
            daemonProxy: daemonProxy
        )

        let connectionVM = ConnectionViewModel(
            connectionUseCase: connectionUseCase,
            workspaceUseCase: workspaceUseCase,
            tailscaleNodeUseCase: TailscaleNodeUseCase(tailscaleNodeProxy: tailscaleNodeProxy),
            networkPathMonitor: networkPathMonitor,
            defaultDeviceName: defaultName
        )

        self.connectionUseCase = connectionUseCase
        self.agentUseCase = agentUseCase
        self.workspaceUseCase = workspaceUseCase
        self.connectionViewModel = connectionVM
        self.projectsViewModel = ProjectsViewModel(
            workspaceUseCase: workspaceUseCase,
            connectionViewModel: connectionVM
        )
        self.agentsViewModel = AgentsViewModel(
            agentUseCase: agentUseCase,
            connectionViewModel: connectionVM
        )
        self.changesViewModel = ChangesViewModel(
            workspaceUseCase: workspaceUseCase,
            connectionViewModel: connectionVM
        )
        #if canImport(UserNotifications)
        let delegate = NotificationDeepLinkDelegate { [weak self] link in
            Task { @MainActor in
                self?.pendingDeepLink = link
            }
        }
        self.notificationDelegate = delegate
        UNUserNotificationCenter.current().delegate = delegate
        #endif
    }

    public func consumePendingDeepLink() {
        pendingDeepLink = nil
    }

    public func makeAddConnectionViewModel() -> AddConnectionViewModel {
        AddConnectionViewModel(
            connectionUseCase: connectionUseCase,
            connectionViewModel: connectionViewModel
        )
    }
}

#if canImport(UserNotifications)
private final class NotificationDeepLinkDelegate: NSObject, UNUserNotificationCenterDelegate {
    private let onDeepLink: @Sendable (AppDeepLinkVo) -> Void

    init(onDeepLink: @escaping @Sendable (AppDeepLinkVo) -> Void) {
        self.onDeepLink = onDeepLink
        super.init()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let rawAgentId = (userInfo["agent_id"] as? String) ?? (userInfo["agentId"] as? String)
        if let deepLink = AppDeepLinkVo(agentId: rawAgentId) {
            onDeepLink(deepLink)
        } else if let urlString = userInfo["url"] as? String,
                  let url = URL(string: urlString),
                  let deepLink = AppDeepLinkVo(url: url)
        {
            onDeepLink(deepLink)
        }
        completionHandler()
    }
}
#endif
