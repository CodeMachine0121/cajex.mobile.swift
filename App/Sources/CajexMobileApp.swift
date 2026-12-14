import SwiftUI
import CajexFeatures

@main
struct CajexMobileApp: App {
    @State private var compositionRoot = AppCompositionRoot()

    var body: some Scene {
        WindowGroup {
            MainTabView(
                connectionViewModel: compositionRoot.connectionViewModel,
                addConnectionViewModelFactory: {
                    compositionRoot.makeAddConnectionViewModel()
                },
                projectsViewModel: compositionRoot.projectsViewModel,
                agentsViewModel: compositionRoot.agentsViewModel,
                changesViewModel: compositionRoot.changesViewModel,
                incomingDeepLink: compositionRoot.pendingDeepLink,
                onConsumeIncomingDeepLink: {
                    compositionRoot.consumePendingDeepLink()
                }
            )
        }
    }
}
