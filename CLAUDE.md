# CLAUDE.md

本檔只做一件事：**告訴你在什麼情境下該去讀 `.claude/rules/` 裡的哪一份規範。**

規則本身與產品無關；本專案是 **iOS 17+ iPhone App（Swift 6、SwiftUI + `@Observable`、Swift Testing）**，大小寫、檔名格式、lint 工具一律 follow Swift 自身的慣例（Swift API Design Guidelines）。
產品知識（專案介紹、Daemon API 路由、配對流程、領域詞彙）請寫在本檔以外的專案文件，不要塞進這裡。

## 平台與工具鏈

- **iOS 17+**、僅 iPhone；Swift 6 語言模式（strict concurrency，跨 actor 的資料一律 `Sendable`）
- UI：**SwiftUI** + `@Observable`（Observation framework）；不使用 `ObservableObject` / `@Published`
- 測試：**Swift Testing**（`import Testing`）為主，XCTest 僅用於 UI 測試與效能測試
- 套件管理：**本地 SPM package**（`Packages/CajexKit/`）；`CajexMobile.xcodeproj` 只是薄殼

## 動工前必讀

任何時候要寫或改程式碼，先讀這兩份：

- [.claude/rules/architecture.md](.claude/rules/architecture.md) — 先確認**專案用哪種架構**（本專案固定為 [swift-spm-modular](.claude/rules/architecture/swift-spm-modular.md)）
- [.claude/rules/naming.md](.claude/rules/naming.md) — 東西該叫什麼名字

**架構檔對共用規則的覆寫以架構檔為準**（每份架構檔都有一張「與共用規則的差異」表）。

## 情境對照表

| 我正在做的事 | 去讀 |
| :--- | :--- |
| 判斷專案用哪種架構 | [architecture.md](.claude/rules/architecture.md)（選架構表） |
| 決定一段程式碼要放哪個 target / 哪個資料夾 | [architecture/swift-spm-modular.md](.claude/rules/architecture/swift-spm-modular.md) |
| 新增 SPM target、檢查 target 依賴方向 | [architecture/swift-spm-modular.md](.claude/rules/architecture/swift-spm-modular.md)（依賴方向由 `Package.swift` 強制） |
| 新增 entity、domain model、DTO、VO、領域錯誤 | [architecture/swift-spm-modular.md](.claude/rules/architecture/swift-spm-modular.md)、[naming.md](.claude/rules/naming.md) |
| 想把業務邏輯寫進 entity | [architecture/swift-spm-modular.md](.claude/rules/architecture/swift-spm-modular.md)（Entity 保持乾淨，行為放 Domain Model） |
| 出現 `private static` 或只被一處使用的 `private` method | [architecture.md](.claude/rules/architecture.md)（三步搬家 / inline 門檻） |
| 想在 model 上開 `static`（工廠、`init(from:)` 以外的轉換、`fromXxx`） | [architecture.md](.claude/rules/architecture.md)（model 內一律不得有 static；轉換寫在來源的 `toXxx()`） |
| 幫 Domain Model 或 VO 命名 | [naming.md](.claude/rules/naming.md)（`Domain` / `Vo` 後綴） |
| 想用 `protocol` 描述一份資料 | [naming.md](.claude/rules/naming.md)（protocol 只抽象行為；資料一律 `struct` / `enum`） |
| 想為 Domain Model 定 protocol 或做繼承 | [architecture/swift-spm-modular.md](.claude/rules/architecture/swift-spm-modular.md)（Domain Model 是普通 `struct`，不是 protocol 抽象） |
| UseCase 要收一組參數 | [naming.md](.claude/rules/naming.md)（封裝成 DTO，不抽 protocol、不用 tuple / dictionary） |
| 想開 `XxxHelper`、`XxxUtils`、`XxxManager` 靜態工具類 | [code-style.md](.claude/rules/code-style.md)（原則禁止；不得已才放 `Utilities/`） |
| 幫任何 type / protocol / 檔案命名 | [naming.md](.claude/rules/naming.md)，再看 [architecture/swift-spm-modular.md](.claude/rules/architecture/swift-spm-modular.md) 有沒有覆寫 |
| 要串接外部 API / 第三方服務（Connect-RPC、系統 API） | [naming.md](.claude/rules/naming.md)（一律 `Proxy`；protocol 用能力抽象命名，不綁供應商） |
| 定義 protocol（`I*Proxy` / `I*Repository` / `I*Monitor`） | [naming.md](.claude/rules/naming.md)（`I` 前綴、以能力命名、`Sendable`）；放 `CajexDomain` |
| 儲存 Device Token / Refresh Token 或任何敏感資料 | [persistence.md](.claude/rules/persistence.md)（一律 `ICredentialRepository` + Keychain，禁 `UserDefaults` / 檔案） |
| 存取本機設定、快取、SwiftData | [persistence.md](.claude/rules/persistence.md) |
| 寫測試、需要 mock 東西 | [testing.md](.claude/rules/testing.md)，再讀 [testing/swift-spm-modular.md](.claude/rules/testing/swift-spm-modular.md) |
| 串流重連、前景恢復、網路切換、背景任務 | [background-jobs.md](.claude/rules/background-jobs.md) |
| 選型別、宣告變數、處理並行、包錯誤 | [code-style.md](.claude/rules/code-style.md) |

完整索引見 [.claude/rules/README.md](.claude/rules/README.md)。

## 不可妥協的幾條

這幾條預設一律成立。只有架構檔在「與共用規則的差異」表裡**明確寫出**的才可以例外：

1. **依賴方向永遠指向業務核心**：`CajexDomain` 不 import 任何 SwiftUI / UIKit / Security / Network / SDK；`CajexFeatures` 永遠不 import `CajexInfrastructure`。
2. **Entity 是乾淨的 Data Model**，業務行為放 Domain Model（`Domain` 後綴，普通 `struct`，不是 protocol 抽象）。
3. **行為住在它操作的資料旁邊**——沒有 `private static`、沒有 static helper type。
4. **model 內沒有任何 `static`**。轉換一律寫在來源身上：`a.toB()`，不是 `B.fromA(a)`。
5. **`protocol` 只抽象行為，不抽象資料**。所有 data model 一律 `struct` / `enum`；protocol 一律 `Sendable`；UseCase 收的參數用 DTO。
6. **protocol 以「能力」命名，不以「供應商」命名。**
7. **敏感憑證只進 Keychain**（`ICredentialRepository`），絕不進 `UserDefaults` / 檔案 / log。
8. **測試只驗業務行為**，只在最外層邊界（`I*Proxy` / `I*Repository` / `I*Monitor`）放 mock，內部邏輯用真實實例。
9. **Swift 6 strict concurrency 不得關閉**；不用 `@unchecked Sendable` / `nonisolated(unsafe)` 逃避檢查（Infrastructure 內有書面理由者除外）。
