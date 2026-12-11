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
│       ├── Sources/
│       │   ├── CajexDomain/          # 純 Swift 核心（Entity / Domain / DTO / VO / I* 協定）
│       │   ├── CajexApplication/     # UseCases（連線狀態機、配對/憑證、非等冪防護）
│       │   ├── CajexInfrastructure/  # Connect-RPC Proxy、iOS Keychain、NWPathMonitor
│       │   └── CajexFeatures/        # SwiftUI 畫面與 @Observable ViewModels
│       └── Tests/                    # Swift Testing 單元測試（可用 swift test 快速執行）
├── CLAUDE.md                         # 開發規範導覽
└── .claude/rules/                    # 專案架構、命名與測試規範
```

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
3. 確認 iPhone 已開啟系統 **Tailscale App** 並登入同一個 tailnet。
4. 建置並執行於 iPhone 實機或 Simulator，進入「連線與配對」頁掃描 QR 碼或輸入一次性配對碼。

### 3. 執行 SPM 單元測試

```bash
swift test --package-path Packages/CajexKit
```
