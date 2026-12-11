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
                allAgentsViewModel: compositionRoot.allAgentsViewModel,
                agentsViewModelFactory: { project in
                    compositionRoot.makeAgentsViewModel(for: project)
                },
                changesViewModelFactory: { project in
                    compositionRoot.makeChangesViewModel(for: project)
                }
            )
        }
    }
}
