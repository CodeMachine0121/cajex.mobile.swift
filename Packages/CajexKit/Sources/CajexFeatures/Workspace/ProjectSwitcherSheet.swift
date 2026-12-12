import SwiftUI
import CajexDomain

/// Sheet for switching active project, opening/closing projects, and freezing/thawing projects.
struct ProjectSwitcherSheet: View {
    let projectsViewModel: ProjectsViewModel
    let agentsViewModel: AgentsViewModel
    let onDismiss: () -> Void

    private let palette = CajexPalette()
    @State private var searchQuery = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let errorMessage = projectsViewModel.errorMessage ?? agentsViewModel.errorMessage {
                        errorCallout(errorMessage)
                    }

                    TextField("搜尋專案名稱或路徑...", text: $searchQuery)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                        .font(.subheadline)
                        .foregroundStyle(palette.textPrimary)
                        .padding(11)
                        .background(palette.inputBackground)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(palette.borderHairline, lineWidth: 1)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                    if let active = projectsViewModel.activeProject {
                        let isFrozen = agentsViewModel.isProjectFrozen(active.projectId)
                        HStack(spacing: 8) {
                            Button {
                                Task {
                                    if isFrozen {
                                        await agentsViewModel.thawProject(projectId: active.projectId)
                                    } else {
                                        await agentsViewModel.freezeProject(projectId: active.projectId)
                                    }
                                }
                            } label: {
                                Text(isFrozen ? "☀ 解除凍結目前專案" : "❄ 凍結目前專案")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(isFrozen ? palette.amber : palette.violet)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(isFrozen ? palette.amberSoft : palette.violetSoft)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 11)
                                            .stroke(isFrozen ? palette.amberBorder : palette.violetBorder, lineWidth: 1)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .disabled(agentsViewModel.isMutating)

                            Button {
                                Task { await agentsViewModel.freezeAllProjects() }
                            } label: {
                                Text("❄ Freeze All")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(palette.textPrimary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(palette.surfaceElevated)
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 11)
                                            .stroke(palette.borderHairline, lineWidth: 1)
                                    }
                                    .clipShape(RoundedRectangle(cornerRadius: 11))
                            }
                            .disabled(agentsViewModel.isMutating)
                        }
                    }

                    if filteredProjects.isEmpty {
                        Text("找不到符合條件的專案。")
                            .font(.caption)
                            .foregroundStyle(palette.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(24)
                    } else {
                        ForEach(filteredProjects) { project in
                            projectRow(project)
                        }
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("專案與凍結控制")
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
            }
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

    private func projectRow(_ project: ProjectDto) -> some View {
        let isActive = projectsViewModel.activeProject?.projectId == project.projectId
        let isFrozen = agentsViewModel.isProjectFrozen(project.projectId)

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                projectsViewModel.selectProject(projectId: project.projectId)
                onDismiss()
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(project.name)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(palette.textPrimary)
                            if isActive {
                                CajexPillView("使用中", foreground: palette.amber, background: palette.amberSoft)
                            }
                            if isFrozen {
                                CajexPillView("❄ Frozen", foreground: palette.violet, background: palette.violetSoft)
                            }
                        }

                        Text("\(project.currentBranch.isEmpty ? "" : "⎇ \(project.currentBranch) · ")\(project.rootPath)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(palette.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    CajexPillView(
                        project.isOpen ? "開啟" : "關閉",
                        foreground: project.isOpen ? palette.emerald : palette.textSecondary,
                        background: project.isOpen ? palette.emeraldSoft : palette.pillNeutral
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Button {
                    Task {
                        if project.isOpen {
                            await projectsViewModel.closeProject(projectId: project.projectId)
                        } else {
                            await projectsViewModel.openProject(projectId: project.projectId)
                        }
                    }
                } label: {
                    Text(project.isOpen ? "關閉專案" : "開啟專案")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(palette.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(palette.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(projectsViewModel.isMutating)

                Button {
                    Task {
                        if isFrozen {
                            await agentsViewModel.thawProject(projectId: project.projectId)
                        } else {
                            await agentsViewModel.freezeProject(projectId: project.projectId)
                        }
                    }
                } label: {
                    Text(isFrozen ? "☀ 解除凍結" : "❄ 凍結專案")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isFrozen ? palette.amber : palette.violet)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(isFrozen ? palette.amberSoft : palette.violetSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .disabled(agentsViewModel.isMutating)
            }
        }
        .padding(12)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(isActive ? palette.amberBorder : palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
