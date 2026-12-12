import SwiftUI
import CajexDomain

/// Quick server switcher sheet accessible from the persistent workspace top bar.
struct ServerSwitcherSheet: View {
    let connectionViewModel: ConnectionViewModel
    let onSelectServer: (String) -> Void
    let onReturnToHub: () -> Void
    let onAddNewServer: () -> Void
    let onDismiss: () -> Void

    private let palette = CajexPalette()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(connectionViewModel.connections) { connection in
                        let isActive = connection.isActive
                        let accent = isActive
                            ? (connectionViewModel.status.isAuthenticated ? palette.emerald : palette.amber)
                            : palette.cyan

                        Button {
                            onSelectServer(connection.connectionId)
                        } label: {
                            HStack(spacing: 10) {
                                CajexStatusDotView(color: accent, size: 8)
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(connection.host)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(palette.textPrimary)
                                        if isActive {
                                            Text("(目前)")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(palette.emerald)
                                        }
                                    }
                                    Text(connection.endpoint)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(palette.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                CajexPillView(
                                    isActive ? (connectionViewModel.status.isAuthenticated ? "已連線" : "目前主機") : "切換",
                                    foreground: accent,
                                    background: accent.opacity(0.16)
                                )
                            }
                            .padding(13)
                            .background(palette.surface)
                            .overlay {
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(isActive ? palette.emeraldBorder : palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }

                    Button(action: onReturnToHub) {
                        Label("返回完整 Server Hub 管理頁", systemImage: "arrow.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(palette.textPrimary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(palette.surfaceElevated)
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(palette.borderHairline, lineWidth: 1)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.top, 4)

                    Button(action: onAddNewServer) {
                        Label("配對新的 Daemon Server", systemImage: "plus")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(palette.onAmber)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(palette.amber)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(16)
            }
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("切換 Daemon Server")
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
}
