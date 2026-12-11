# Architecture — 薄 Xcode App 殼 + 模組化本地 SPM Package（iOS / Swift 6 / SwiftUI）

> 先讀 [../architecture.md](../architecture.md) 的共用原則（依賴方向、禁 static、三步搬家）。本檔只寫這個架構特有的部分。
> 概念來源是 [layered.md](layered.md)（Entity / Domain Model / DTO / VO 的分工）；兩者衝突時以本檔為準。

適用：iOS 17+ iPhone App。**Xcode 專案只是一層薄殼，所有程式碼都在本地 SPM package 的四個 target 裡**——依賴方向由 `Package.swift` 的 target 依賴宣告**由編譯器強制**，不只靠資料夾慣例。

- 語言：**Swift 6**（`swift-tools-version: 6.0`、每個 target `.swiftLanguageMode(.v6)`、strict concurrency）
- UI：**SwiftUI** + `@Observable`（Observation framework）
- 測試：**Swift Testing**（見 [../testing/swift-spm-modular.md](../testing/swift-spm-modular.md)）

## 依賴方向

```
   App 殼（組裝根）
        │ 組裝 Infrastructure → UseCase → Features
        ▼
   CajexFeatures ───▶ CajexApplication ───▶ CajexDomain ◀─── CajexInfrastructure
   (SwiftUI/VM)        (UseCase)             (核心)           (Proxy/Repository 實作)
```

| Target | 依賴 | 禁止 import |
| :--- | :--- | :--- |
| `CajexDomain` | **無** | `SwiftUI`、`UIKit`、`Security`、`Network`、`URLSession` 相關型別、任何第三方 SDK（只允許 `Foundation` 的純資料型別） |
| `CajexApplication` | `CajexDomain` | `CajexInfrastructure`、`CajexFeatures`、`SwiftUI`、`UIKit` |
| `CajexInfrastructure` | `CajexDomain` | `CajexApplication`、`CajexFeatures`、`SwiftUI` |
| `CajexFeatures` | `CajexDomain`、`CajexApplication` | **`CajexInfrastructure`**（永遠不可） |
| App 殼（`CajexMobile`） | 四個 target 全部 | —（唯一允許同時看到 Infrastructure 與 Features 的地方） |

新增 / 修改 target 依賴時，必須同步改 `Package.swift`，且**不得讓上表的「禁止」欄被打破**。

## 目錄結構

```text
cajex.mobile.swift/
├── CLAUDE.md
├── .claude/rules/
├── CajexMobile.xcodeproj/        # 薄殼：只含 App target，引用本地 package
├── App/                          # 【組裝根】不放任何業務邏輯
│   ├── CajexMobileApp.swift      # @main，只負責建立 AppCompositionRoot 並顯示根畫面
│   ├── AppCompositionRoot.swift  # 唯一知道所有具體型別：Infrastructure → UseCase → Features
│   ├── Info.plist
│   └── Assets.xcassets/
└── Packages/CajexKit/
    ├── Package.swift
    ├── Sources/
    │   ├── CajexDomain/
    │   │   ├── Entities/         # 乾淨的資料模型（struct），只有欄位
    │   │   ├── Domains/          # Domain Model：`*Domain`，業務行為所在地
    │   │   ├── Dto/              # `*Dto`：domain / application 對上層的唯一形狀
    │   │   ├── Vo/               # `*Vo`：不可變、無行為的值（含封閉聯合 enum、狀態 enum）
    │   │   ├── Errors/           # 領域錯誤（`enum XxxError: Error, Sendable`）
    │   │   └── Interfaces/       # `I*Proxy` / `I*Repository` / `I*Monitor` protocol，一檔一個
    │   ├── CajexApplication/
    │   │   └── UseCases/         # `*UseCase`：編排領域邏輯與 protocol，一檔一個
    │   ├── CajexInfrastructure/
    │   │   ├── Proxies/          # `*Proxy`：Connect-RPC over Tailscale（URLSession）等外部呼叫
    │   │   ├── Repositories/     # `*Repository`：Keychain 憑證存取等
    │   │   ├── Monitors/         # `*Monitor`：`NWPathMonitor` 網路可達性等系統觀察
    │   │   ├── Wire/             # wire 格式型別（`*Wire`，`internal`），不外洩
    │   │   └── Utilities/        # 不得已的純技術工具（例如 ANSI 終端機文字處理）
    │   └── CajexFeatures/
    │       ├── Connection/       # 每個 feature 一個資料夾：Views + ViewModels
    │       ├── Projects/
    │       ├── Agents/
    │       └── Changes/
    └── Tests/
        ├── CajexDomainTests/
        ├── CajexApplicationTests/
        └── CajexInfrastructureTests/   # 結構鏡射 Sources；Mock 放各測試 target 的 Mocks/
```

## 各層職責

| 層 | 可以做 | 不准做 |
| :--- | :--- | :--- |
| **CajexDomain** | entity / domain model / DTO / VO / 領域錯誤 / 所有能力 protocol；純 Swift 業務計算與狀態轉換 | 任何 UI / 網路 / Keychain / SDK import；`async` I/O 實作 |
| **CajexApplication** | `*UseCase`：編排 domain 邏輯與 protocol、狀態機、重試與恢復策略、回傳 **DTO** | 碰 entity 以外的具體實作；import UI 框架；直接使用 `URLSession` / `Security` |
| **CajexInfrastructure** | 實作 domain protocol：`URLSession`（Connect-RPC）、`Security.framework`、`NWPathMonitor`；把 wire 格式正規化成 entity / VO | 放業務規則；把 wire 型別、`OSStatus`、`URLError` 漏出 target 外 |
| **CajexFeatures** | SwiftUI `View`、`@MainActor @Observable` ViewModel（依 feature 分資料夾）；呼叫 UseCase、持有 DTO 與 UI 狀態 | import `CajexInfrastructure`；在 View 內寫業務分支；View 直接呼叫 UseCase（一律經 ViewModel） |
| **App 殼** | 組裝：建立具體 Infrastructure → 注入 UseCase → 注入 ViewModel → 組根畫面 | 業務邏輯、UI 細節（只放進入點、`Info.plist`、資產） |

### 本專案四大用例群

以下是 `CajexApplication` 的職責範圍（具體 UseCase 名稱依需求，一檔一個、`UseCase` 後綴）：

- **連線狀態機**：連線 / 斷線 / 重連的狀態轉換規則由 Domain Model + VO enum 定義，UseCase 驅動。
- **配對與憑證生命週期**：配對、Token 刷新、撤銷；憑證存取只經 `ICredentialRepository`。
- **Agent 監控與控制**：啟動 / 停止 / 送輸入；**非冪等指令不得自動重試**（網路中斷後需先查詢最新狀態再決定是否重送，必要時帶 client 產生的指令識別碼去重）。冪等查詢才可自動重試。
- **前景 / 網路串流恢復**：App 回到前景或網路路徑改變時，重新同步快照並重建輸出串流（見 [../background-jobs.md](../background-jobs.md)）。

## 充血模型：Entity 乾淨，行為放 Domain Model

| 角色 | 定位 | 內容 |
| :--- | :--- | :--- |
| **Entity**（`Entities/`） | 乾淨的 **Data Model** | 只有欄位（`struct`，`Sendable`、`Equatable`）。**不放任何業務邏輯、不放計算 method** |
| **Domain Model**（`Domains/`） | 業務行為的所在地 | `*Domain` `struct`（需要身分 / 共享可變狀態時才用 `final class` / `actor`）。所有計算、驗證、狀態轉換都放這裡 |

- Domain Model 是由 entity 轉換而來的**普通 `struct`**，**不為它定義 protocol，也不做繼承**。需要不同行為時，那是不同的 Domain Model。
- 狀態轉換寫成**回傳新值**的 method（或 `mutating`），不暴露可被外部任意改寫的欄位。
- 由 entity 進來的路徑一律是 `entity.toDomain()`；要產生 entity 時一律是 `domain.toEntity()`；對外一律 `domain.toDto()`。
- **entity 與 domain model 絕不直接回傳給上層**（Features），一律先轉成 DTO。
- 建構時的正規化 / clamp 寫在 `init` 裡。

## Infrastructure：wire 格式不外洩

- Connect-RPC 的 request / response 型別是 **wire 型別**，一律 `internal`，以 `Wire` 後綴命名（例如 `AgentWire`），放 `Wire/`。
- 轉換寫在 wire 型別身上：`wire.toEntity()` / `wire.toVo()`；**Proxy 回傳給 domain 的只有 entity / VO / DTO**。
- 底層錯誤（`URLError`、HTTP 狀態、Connect error code、`OSStatus`）一律在 Infrastructure 邊界**包成領域錯誤**再往內拋。
- 所有 Proxy / Repository 都是 `Sendable`（`struct` 或 `final class` + 不可變欄位，或 `actor`）。

## Features：ViewModel 與 View

- ViewModel：`@MainActor @Observable final class XxxViewModel`，一檔一個，只依賴 UseCase 與 DTO / VO，**不 import `CajexInfrastructure`**，也不碰 `URLSession` / `Security`。
- View：`XxxView: View`，只做畫面結構、樣式、事件綁定，呼叫 ViewModel；不寫業務分支。
- ViewModel 由組裝根建立並以 `init` 注入；不使用 singleton、`@Environment` 當 service locator。
- 長時間工作用 `.task` / 結構化並行，離開畫面自動取消。

## 組裝根（App 殼）

`AppCompositionRoot` 是唯一同時 import `CajexInfrastructure` 與 `CajexFeatures` 的檔案：

```
具體 Proxy / Repository / Monitor  ──▶  UseCase（注入 protocol）  ──▶  ViewModel（注入 UseCase）  ──▶  View
```

`CajexMobileApp.swift` 只負責建立根物件與顯示根畫面。

## 與共用規則的差異（本架構覆寫）

採用本架構時，以下以本檔為準：

| 共用規則 | 本架構改成 |
| :--- | :--- |
| 介面叫 `interface`、集中放 `domain/interface/` | 用 Swift **`protocol`**，集中放 `CajexDomain/Interfaces/`，一檔一個。行為 protocol 命名 `I*Proxy` / `I*Repository` / `I*Monitor`（系統狀態觀察用 `Monitor`），**一律繼承 `Sendable`** |
| 資料一律 `class` / `struct` | 資料一律 **`struct`**（值型別）或 **`enum`**（封閉聯合 / 狀態機），**絕不用 `protocol`** 描述資料。`@Observable` 的 ViewModel 因 Observation 限制必須是 `class`，它不是 data model |
| entity / domain / DTO / VO 皆為 `class` | 全部為 `struct` / `enum`，且 `Sendable`；VO 的封閉聯合（例如連線狀態）用帶關聯值的 `enum` |
| Domain Service + Application 兩層 | 合併為 `CajexApplication` 的 `*UseCase`；單一物件的計算仍放 `*Domain`。UseCase **不另立 `I*UseCase` protocol**，Features 以具體型別注入 |
| `Application` / `Controller` 後綴 | `UseCase`（Application）、`ViewModel` + `View`（Features）；沒有 Controller |
| `entity.toDomain()` / `toDto()` 不得為 static | 同樣適用。Swift **語言強制**的 `static`（`Equatable.==`、`Comparable.<`、`Hashable` 合成、`CodingKeys`、`Codable` 合成）不算違規；除此之外 model 內零 static。`static let` 常數、`static func make…` 工廠一律不允許 |
| 檔名 follow 語言慣例、一檔一主角 | `PascalCase.swift`，**一個檔案一個主型別**，檔名等於型別名（`AgentDomain.swift`、`IAgentProxy.swift`）；與主型別強相關的 `extension` 與 `private` 子型別可同檔 |
| 實作不帶技術前綴（`OrderRecordRepository`） | 同樣適用：`CredentialRepository` 而非 `KeychainCredentialRepository`；僅多供應商才加供應商名 |
| 持久化 Code First、ORM | 無伺服器端 DB；**敏感憑證（Device Token / Refresh Token）一律經 `ICredentialRepository`，由 iOS Keychain（`Security.framework`）實作，禁 `UserDefaults` / 檔案 / log**，詳見 [../persistence.md](../persistence.md) |
| 測試只 mock 介面、只用 mocking 套件 | Swift 沒有執行期反射式 mock 框架；允許**極簡的 protocol Mock 替身**（只記錄呼叫、回放預設值），詳見 [../testing/swift-spm-modular.md](../testing/swift-spm-modular.md) |
| `utilities/` 不得已才放 | 位置為 `CajexInfrastructure/Utilities/`（技術性工具，例如 ANSI 終端機文字處理）；用**無狀態 `struct` + instance method**，不用 static；Domain / Application 需要它時，透過 `CajexDomain` 的 protocol 取得 |
| 可見度（語言無關規則未涵蓋） | 預設 `internal`；跨 target 的型別標 `public`，並**明確寫出 `public init`**（Swift 的 memberwise init 不會自動 public） |
| 並行（語言無關規則未涵蓋） | 跨並行邊界的型別一律 `Sendable`；有可變共享狀態的 UseCase / Proxy 用 `actor`；ViewModel 一律 `@MainActor`；不使用 `@unchecked Sendable` / `nonisolated(unsafe)`（Infrastructure 內確有必要者需在註解寫明理由） |

沒列在表上的共用規則（依賴方向、model 內禁 static、`toXxx()` 轉換、全名不縮寫、禁 `Any`…）照常適用。

## 測試

見 [../testing/swift-spm-modular.md](../testing/swift-spm-modular.md)。
