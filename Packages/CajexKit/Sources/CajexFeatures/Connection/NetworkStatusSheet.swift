import SwiftUI
import CajexDomain

/// Details behind the Server Hub's Tailscale status line: embedded node state and current network path.
struct NetworkStatusSheet: View {
    let tailscaleStatus: TailscaleNodeStatusVo
    let networkSummary: String
    let onDismiss: () -> Void

    private let palette = CajexPalette()

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                CajexListGroup {
                    TailscaleNodeStatusView(status: tailscaleStatus)
                        .padding(12)
                    CajexRowDivider(leadingInset: 12)
                    HStack {
                        Text("網路")
                            .foregroundStyle(palette.textSecondary)
                        Spacer()
                        Text(networkSummary)
                            .foregroundStyle(palette.textPrimary)
                    }
                    .font(.subheadline)
                    .padding(12)
                }
                Spacer()
            }
            .padding(16)
            .background(palette.canvas.ignoresSafeArea())
            .navigationTitle("網路")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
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
