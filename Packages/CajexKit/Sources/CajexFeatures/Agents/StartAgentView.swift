import SwiftUI
import CajexDomain

/// Sheet for starting a new remote Agent via `AgentService/StartAgent`.
public struct StartAgentView: View {
    @State private var viewModel: StartAgentViewModel
    private let onStarted: () -> Void

    @Environment(\.dismiss) private var dismiss
    private let palette = CajexPalette()

    public init(
        viewModel: StartAgentViewModel,
        onStarted: @escaping () -> Void = {}
    ) {
        self._viewModel = State(initialValue: viewModel)
        self.onStarted = onStarted
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    projectContextCard

                    if let errorMessage = viewModel.errorMessage {
                        errorCallout(errorMessage)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Agent 名稱")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.textSecondary)
                            TextField(
                                "例如：ui-architect",
                                text: Binding(
                                    get: { viewModel.name },
                                    set: { viewModel.name = $0 }
                                )
                            )
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .font(.subheadline.monospaced())
                            .foregroundStyle(palette.textPrimary)
                            .padding(12)
                            .background(palette.inputBackground)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Agent Program")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.textSecondary)
                            Picker(
                                "Agent Program",
                                selection: Binding(
                                    get: { viewModel.program },
                                    set: { viewModel.program = $0 }
                                )
                            ) {
                                ForEach(viewModel.selectablePrograms) { item in
                                    Text(item.displayLabel).tag(item)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(palette.amber)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(palette.inputBackground)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("權限等級（Permission Level）")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.textSecondary)
                            Picker(
                                "權限等級",
                                selection: Binding(
                                    get: { viewModel.permissionLevel },
                                    set: { viewModel.permissionLevel = $0 }
                                )
                            ) {
                                ForEach(viewModel.supportedPermissionLevels) { item in
                                    Text(item.displayLabel).tag(item)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(palette.cyan)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(palette.inputBackground)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("工作目錄（留空使用專案根目錄）")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.textSecondary)
                            TextField(
                                viewModel.project.rootPath,
                                text: Binding(
                                    get: { viewModel.workingDirectory },
                                    set: { viewModel.workingDirectory = $0 }
                                )
                            )
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                            .autocorrectionDisabled()
                            .font(.caption.monospaced())
                            .foregroundStyle(palette.textPrimary)
                            .padding(12)
                            .background(palette.inputBackground)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        Button {
                            Task {
                                if await viewModel.submit() {
                                    onStarted()
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if viewModel.isSubmitting {
                                    ProgressView().tint(palette.onAmber)
                                } else {
                                    Image(systemName: "play.fill")
                                    Text("立即啟動 Agent")
                                }
                            }
                            .font(.headline.weight(.bold))
                            .foregroundStyle(palette.onAmber)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(viewModel.canSubmit ? palette.amber : palette.amber.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .disabled(!viewModel.canSubmit)
                    }
                    .padding(14)
                    .background(palette.surface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16)
                            .stroke(palette.borderHairline, lineWidth: 1)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("啟動新 Agent")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(palette.barBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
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
                viewModel.clearError()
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

    private var projectContextCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder.fill")
                .foregroundStyle(palette.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.project.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.textPrimary)
                Text(viewModel.project.rootPath)
                    .font(.caption2.monospaced())
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            HStack(spacing: 6) {
                CajexPillView(
                    viewModel.boardDisplayName,
                    foreground: palette.amber,
                    background: palette.amberSoft,
                    border: palette.amberBorder
                )
                if !viewModel.project.currentBranch.isEmpty {
                    CajexPillView(
                        viewModel.project.currentBranch,
                        foreground: palette.cyan,
                        background: palette.cyanSoft,
                        isMonospaced: true
                    )
                }
            }
        }
        .padding(12)
        .background(palette.surface)
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(palette.borderHairline, lineWidth: 1)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
