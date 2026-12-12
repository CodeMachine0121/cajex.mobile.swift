import SwiftUI
import CajexDomain

/// Project switcher: search, then one list; tap a row to switch, "•••" for open/close and freeze/thaw.
struct ProjectSwitcherSheet: View {
    let projectsViewModel: ProjectsViewModel
    let agentsViewModel: AgentsViewModel
    let onDismiss: () -> Void

    private let palette = CajexPalette()
    @State private var searchQuery = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let errorMessage = projectsViewModel.errorMessage ?? agentsViewModel.errorMessage {
                        errorCallout(errorMessage)
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.textMuted)
                        TextField("搜尋專案", text: $searchQuery)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .foregroundStyle(palette.textPrimary)
                    }
                    .font(.body)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(palette.inputBackground)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                    if filteredProjects.isEmpty {
                        Text("沒有符合的專案")
                            .font(.subheadline)
                            .foregroundStyle(palette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(24)
                    } else {
                        CajexListGroup {
                            ForEach(Array(filteredProjects.enumerated()), id: \.element.id) { index, project in
                                if index > 0 {
                                    CajexRowDivider(leadingInset: 44)
                                }
                                ProjectRowView(
                                    project: project,
                                    isActive: projectsViewModel.activeProject?.projectId == project.projectId,
                                    isFrozen: agentsViewModel.isProjectFrozen(project.projectId),
                                    isMutating: projectsViewModel.isMutating || agentsViewModel.isMutating,
                                    onSelect: {
                                        projectsViewModel.selectProject(projectId: project.projectId)
                                        onDismiss()
                                    },
                                    onToggleOpen: {
                                        Task {
                                            if project.isOpen {
                                                await projectsViewModel.closeProject(projectId: project.projectId)
                                            } else {
                                                await projectsViewModel.openProject(projectId: project.projectId)
                                            }
                                        }
                                    },
                                    onToggleFreeze: {
                                        Task {
                                            if agentsViewModel.isProjectFrozen(project.projectId) {
                                                await agentsViewModel.thawProject(projectId: project.projectId)
                                            } else {
                                                await agentsViewModel.freezeProject(projectId: project.projectId)
                                            }
                                        }
                                    }
                                )
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("切換專案")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.barBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成", action: onDismiss)
                        .foregroundStyle(palette.amber)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func errorCallout(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(palette.rose)
            Text(message)
                .font(.caption)
                .foregroundStyle(palette.textPrimary)
            Spacer()
            Button {
                projectsViewModel.clearFeedback()
                agentsViewModel.clearFeedback()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(palette.textMuted)
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel("關閉訊息")
        }
        .padding(12)
        .background(palette.roseSoft)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(palette.roseBorder, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var filteredProjects: [ProjectDto] {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return projectsViewModel.projects }
        return projectsViewModel.projects.filter {
            $0.name.localizedCaseInsensitiveContains(trimmed)
                || $0.rootPath.localizedCaseInsensitiveContains(trimmed)
                || $0.currentBranch.localizedCaseInsensitiveContains(trimmed)
        }
    }
}
