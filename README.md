# Cajex Mobile (iOS / Swift)

Cajex 遠端連線 iPhone App（Swift 6 / SwiftUI / iOS 17+ / Swift Package Manager）。

透過 Tailscale 私有網路連線至本機主機的 `cajex daemon` 內嵌 Tailscale 接收端，提供外出時的專案與 Agent 狀態監控、即時輸出串流、文字指令互動與精簡變更摘要檢視。

## 專案架構（Enterprise SPM-First Modular Architecture）

```text
cajex.mobile.swift/
├── App/                              # 薄型 Xcode iOS App 外殼（簽章、Info.plist、組裝根）
│   ├── CajexMobile.xcodeproj/        # 連結本地 SPM 套件 ../Packages/CajexKit
│   └── Sources/
│       ├── CajexMobileApp.swift      # @main 入口
│       └── AppCompositionRoot.swift  # DI 組裝根（唯一知道具體 Infrastructure 的地方）
├── Packages/
│   └── CajexKit/                     # 所有業務與介面程式碼集中於本地 SPM 套件
│       ├── Package.swift
│       ├── Frameworks/               # TailscaleKit.xcframework（腳本產生，不進版控）
│       ├── Sources/
│       │   ├── CajexDomain/          # 純 Swift 核心（Entity / Domain / DTO / VO / I* 協定）
│       │   ├── CajexApplication/     # UseCases（連線狀態機、配對/憑證、非等冪防護）
│       │   ├── CajexInfrastructure/  # Connect-RPC Proxy、iOS Keychain、NWPathMonitor
│       │   └── CajexFeatures/        # SwiftUI 畫面與 @Observable ViewModels
│       └── Tests/                    # Swift Testing 單元測試（可用 swift test 快速執行）
├── Scripts/build-libtailscale-xcframework.sh  # 以 Go + Xcode 建置 TailscaleKit.xcframework
├── CLAUDE.md                         # 開發規範導覽
└── .claude/rules/                    # 專案架構、命名與測試規範
```

## 內嵌 Tailscale（不需另外安裝 Tailscale App）

Cajex Mobile 以官方 [`tailscale/libtailscale`](https://github.com/tailscale/libtailscale)（`TailscaleKit`）在 App 內啟動
userspace Tailscale 節點：

- 節點身分與登入狀態存放於 `Application Support/tailscale_state`，重啟後維持同一個 Tailscale 節點。
- 尚未登入 tailnet 時，「新增連線」畫面會出現「登入 Tailscale 網路」，以 `ASWebAuthenticationSession` 在 App 內完成一次性登入。
- `DaemonProxy` 在節點執行中時，透過節點的 loopback SOCKS `URLSession`（`URLSessionConfiguration.tailscaleSession(node)`）呼叫 Daemon。
- **Fail closed**：節點未執行（未登入、啟動失敗或未連結 TailscaleKit）時，`DaemonProxy` 不會改走系統網路送出 `http://` 請求，
  而是直接拋出 `DomainError.insecureTransportRefused`。只有 `https://` 的 Daemon 位址（由 TLS 驗證伺服器身分）才可走系統網路。
  原因：請求帶有 Access / Refresh Token、配對碼與終端機輸入輸出；`100.64.0.0/10` 同時也是電信業者 CGNAT 位址區段，
  在行動網路或飯店 Wi-Fi 上可能屬於陌生人。App 無法可靠地確認系統路由就是 Tailscale VPN（任何 VPN 都是 `utun` 介面），
  因此「另外安裝的 Tailscale App（系統 VPN）+ `http://` 位址」不再支援。

### 啟用 TailscaleKit（一次性）

`TailscaleKit.xcframework` 體積大（約 70 MB），不進版控；以腳本從官方原始碼重現：

```bash
Scripts/build-libtailscale-xcframework.sh   # 需要 Go 與 Xcode 16.1+
```

產物安裝於 `Packages/CajexKit/Frameworks/TailscaleKit.xcframework`（已在 `.gitignore`）。`Package.swift` 偵測到它就自動以
iOS 專用 `binaryTarget` 連結進 `CajexInfrastructure`，`#if canImport(TailscaleKit)` 即啟用內嵌節點；Domain / Application / Features 完全不需修改。
沒有這個檔案時套件仍可編譯與測試（macOS `swift test`），節點會回報 `failed`，`DaemonProxy` 會拒絕所有非 HTTPS 的請求。

## 快速開始

### 1. 本機主機啟動 Cajex Daemon（開啟 Tailscale 接收端）

```bash
cajex daemon start --tailscale on --tailscale-hostname cajex
cajex remote status
cajex remote pair
```

### 2. 在 Xcode 開啟並執行 iPhone App

1. 使用 Xcode 開啟 `App/CajexMobile.xcodeproj`。
2. 在 Signing & Capabilities 設定您的 Apple Development Team。
3. 先執行 `Scripts/build-libtailscale-xcframework.sh` 取得 `TailscaleKit.xcframework`（見上節）。
   Agent 終端機畫面使用 SwiftTerm（含 Metal shader），Xcode 需安裝 Metal Toolchain 元件：`xcodebuild -downloadComponent MetalToolchain`（只需一次）。
4. 建置並執行於 iPhone 實機或 Simulator，進入「連線」頁點選 **+ 新增連線**：先「登入 Tailscale 網路」，再輸入主機 Tailscale 位址與 6 位數配對碼（`NNN-NNN`，亦接受 8 碼）或掃描 QR 碼。
5. 「連線」頁可同時保存多台主機（Keychain），點選即可切換使用中主機，左滑刪除會先撤銷此裝置再清除 Keychain 憑證。

### 3. 執行 SPM 單元測試

```bash
swift test --package-path Packages/CajexKit
```
