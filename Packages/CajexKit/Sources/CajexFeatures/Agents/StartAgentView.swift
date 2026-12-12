import SwiftUI
import CajexDomain

/// Sheet for starting a new remote Agent via `AgentService/StartAgent`.
public struct StartAgentView: View {
    public let project: ProjectDto
    public let onStart: (String, String, String, String) async -> String?

    @Environment(\.dismiss) private var dismiss
    private let palette = CajexPalette()

    @State private var name = "mobile-agent"
    @State private var program = "claude-code"
    @State private var permissionLevel = "approve_edits"
    @State private var workingDirectory = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private let programs: [(id: String, label: String)] = [
        ("", "預設（Daemon 設定）"),
        ("claude-code", "claude-code"),
        ("antigravity", "antigravity"),
        ("codex", "codex"),
        ("junie", "junie"),
        ("opencode", "opencode"),
    ]

    private let permissionLevels: [(id: String, label: String)] = [
        ("", "預設（依 Program 設定）"),
        ("ask_every_time", "Ask Every Time（每次確認）"),
        ("approve_edits", "Approve Edits（自動編輯檔案）"),
        ("auto", "Auto（自動執行指令）"),
        ("approve_everything", "Approve Everything（完全自主）"),
    ]

    public init(
        project: ProjectDto,
        onStart: @escaping (String, String, String, String) async -> String?
    ) {
        self.project = project
        self.onStart = onStart
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    projectContextCard

                    if let errorMessage {
                        errorCallout(errorMessage)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Agent 名稱")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(palette.textSecondary)
                            TextField("例如：ui-architect", text: $name)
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
                            Picker("Agent Program", selection: $program) {
                                ForEach(programs, id: \.id) { item in
                                    Text(item.label).tag(item.id)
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
                            Picker("權限等級", selection: $permissionLevel) {
                                ForEach(permissionLevels, id: \.id) { item in
                                    Text(item.label).tag(item.id)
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
                            TextField(project.rootPath, text: $workingDirectory)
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
                            isSubmitting = true
                            errorMessage = nil
                            Task {
                                let failure = await onStart(
                                    name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    program,
                                    permissionLevel,
                                    workingDirectory.trimmingCharacters(in: .whitespacesAndNewlines)
                                )
                                errorMessage = failure
                                isSubmitting = false
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isSubmitting {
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
                            .background(canSubmit ? palette.amber : palette.amber.opacity(0.35))
                            .clipShape(RoundedRectangle(cornerRadius: 13))
                        }
                        .disabled(!canSubmit)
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

    private var canSubmit: Bool {
        !isSubmitting && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
                errorMessage = nil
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
                Text(project.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(palette.textPrimary)
                Text(project.rootPath)
                    .font(.caption2.monospaced())
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            Spacer()
            if !project.currentBranch.isEmpty {
                CajexPillView(
                    project.currentBranch,
                    foreground: palette.cyan,
                    background: palette.cyanSoft,
                    isMonospaced: true
                )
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
