# Testing — 薄 Xcode App 殼 + 模組化本地 SPM Package（Swift Testing）

> 先讀 [../testing.md](../testing.md) 的共用原則。本檔只寫這個架構特有的部分。
> 架構本身見 [../architecture/swift-spm-modular.md](../architecture/swift-spm-modular.md)。

## 工具

- 一律用 **Swift Testing**（`import Testing`）：`@Suite`、`@Test`、`#expect`、`#require`。
- Table-driven 用 `@Test(arguments:)`（參數化）；一個案例一組輸入輸出。
- 非同步測試直接寫 `async throws`；錯誤驗證用 `#expect(throws:)`。
- **XCTest 僅用於** UI 測試（`XCUIApplication`）與效能測試（`measure`）——這兩者 Swift Testing 尚不支援。
- 測試描述用繁體中文：`@Test("連線中斷時，應進入重連狀態")`。

## 執行方式

在 `Packages/CajexKit/` 底下：

```bash
swift test
```

`swift test` 跑**快速單元測試**，涵蓋 `CajexDomainTests`、`CajexApplicationTests`、`CajexInfrastructureTests`。這些 target 的受測碼必須能在 macOS host 上編譯執行（`Package.swift` 宣告 `.macOS(.v14)`），所以 **Domain / Application / Infrastructure 不得依賴 UIKit**。

`CajexFeatures`（SwiftUI）的 ViewModel 測試與 UI 測試需要模擬器，用 `xcodebuild test -scheme CajexMobile -destination 'platform=iOS Simulator,…'` 執行，不要求出現在 `swift test`。

## 各層策略

| 層 | 策略 |
| :--- | :--- |
| **Domain Model / VO / DTO 轉換** | 直接單元測試（業務行為的核心所在），**零 mock** |
| **Application（UseCase）** | 注入**真實的 `*Domain`**，**只替換最外層的 `I*Proxy` / `I*Repository` / `I*Monitor`** 為 Mock。連線狀態機、憑證生命週期、非冪等重試保護、串流恢復都在這層驗 |
| **Infrastructure** | 只測「轉換與邊界行為」：wire → entity / VO 的正規化、底層錯誤 → 領域錯誤的對映、Keychain 讀寫往返、ANSI 文字處理。不為 `URLSession`、`Security.framework` 本身寫測試 |
| **Features（ViewModel）** | `@MainActor` 測試：注入**真實 UseCase + 真實 Domain**，只替換最外層 protocol Mock；驗 UI 狀態（loading、error、列表內容） |
| **View** | 不寫單元測試；用 `#Preview` 與 UI 測試覆蓋 |

Application 測試會**連帶測到 domain model**——不要為了隔離而 mock Domain Model。

## 黑箱視角

測試檔一律用 `import CajexDomain` 這種**一般 import**，**不使用 `@testable import`**，只測 `public` 介面。需要 `@testable` 才測得到，通常代表該行為應該被公開驗證，或是不該被測。

## 測試放置位置

```text
Tests/
├── CajexDomainTests/
│   ├── Domains/AgentDomainTests.swift
│   └── Vo/…
├── CajexApplicationTests/
│   ├── UseCases/ConnectionUseCaseTests.swift
│   └── Mocks/MockDaemonProxy.swift
└── CajexInfrastructureTests/
    ├── Repositories/CredentialRepositoryTests.swift
    └── Utilities/…
```

- 目錄結構鏡射 `Sources/`；檔名 `{受測型別}Tests.swift`，型別為 `struct {受測型別}Tests`。
- 每個測試 target 只依賴自己受測的 target 與 `CajexDomain`（見 `Package.swift`）。
- 測試用的 Mock 放該 target 的 `Mocks/`，一檔一個。

## Swift 的 Mock 現實

Swift **沒有執行期反射**，無法像 testify/mockery/Moq 那樣動態產生替身。因此本專案的做法如下（覆寫共用規則，見下表）：

1. **優先**使用能在編譯期為 protocol 產生替身的 mock 工具（macro / codegen，例如 Mockable、Spyable 一類）。**引入前必須先在本檔登記工具名稱與版本**，之後所有測試統一使用，不混用。
2. **尚未引入工具前**，允許手寫 **Mock 替身**，但必須**極簡**：
   - **只實作 `I*Proxy` / `I*Repository` / `I*Monitor`（最外層邊界）的 protocol**；其餘（Domain、UseCase）一律用真實實例。
   - **只做兩件事**：(a) 記錄被呼叫的次數與參數；(b) 回傳 / 拋出測試預先設定的值。**不含任何業務分支、迴圈、狀態推導**。
   - 命名 `Mock{協定名去掉 I}`（`MockDaemonProxy`），`final class` + 以 `actor` 或 `Mutex` 保護狀態以符合 `Sendable`，放 `Mocks/`，一檔一個。
   - **仍然禁止**自己刻邏輯的假實作：`InMemoryCredentialRepository`（用字典模擬 Keychain 並實作語意）、`FakeDaemonProxy`（模擬伺服器行為）、`StubXxx` 內含條件判斷——這類東西本身就需要被測試，等於測試在驗自己。
3. 需要被 mock 的東西一定要先有 protocol。沒有就先補 protocol，不要為了測試改用具體型別。
4. `URLSession` 層的測試可用 `URLProtocol` 子類攔截請求（Foundation 提供的標準接縫），只回放預設回應，同樣不得含業務邏輯。

## 與共用規則的差異（本架構覆寫）

| 共用規則 | 本架構改成 |
| :--- | :--- |
| 一律用 mocking 套件、**禁手寫假物件** | Swift 無執行期反射 mock：優先用編譯期 mock 工具；未引入前允許**極簡手寫 Mock**（只記錄 + 回放預設值、僅限邊界 protocol、含任何業務邏輯即違規）。`Fake` / `InMemory` / 有邏輯的 `Stub` 仍禁止 |
| table-driven / 參數化測試 | Swift Testing 的 `@Test(arguments:)` |
| 只 mock 介面 | 只對 `I*Proxy` / `I*Repository` / `I*Monitor` 放 Mock；`URLSession` 以 `URLProtocol` 攔截 |
| 內部邏輯一律用真實實例 | 同樣適用；ViewModel 測試也注入真實 UseCase / Domain，不 mock UseCase |
| 測試檔從外部（黑箱）import | 一般 `import CajexXxx`，**禁 `@testable import`** |
| 各層都用同一個指令跑 | `swift test` 只跑 Domain / Application / Infrastructure 測試；Features 與 UI 測試走 `xcodebuild test`（需模擬器） |

## 範本

### Domain / UseCase 測試：`CajexApplicationTests/UseCases/ConnectionUseCaseTests.swift`

```swift
import Testing
import CajexDomain
import CajexApplication

@Suite("ConnectionUseCase")
struct ConnectionUseCaseTests {
    struct Scenario: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let healthResult: Result<DaemonHealthDto, DomainError>
        let expectedConnected: Bool
    }

    static let scenarios: [Scenario] = [
        .init(testDescription: "Daemon 健康時，應進入已連線",
              healthResult: .success(DaemonHealthDto(isHealthy: true)),
              expectedConnected: true),
        .init(testDescription: "Daemon 無法連線時，應維持未連線",
              healthResult: .failure(.daemonUnreachable),
              expectedConnected: false),
    ]

    @Test("連線結果對應到連線狀態", arguments: scenarios)
    func connect(scenario: Scenario) async throws {
        // 1. 只 mock 最外層邊界
        let proxy = MockDaemonProxy(healthResult: scenario.healthResult)
        let repository = MockCredentialRepository(stored: nil)

        // 2. 真實 UseCase（連帶真實 Domain）
        let useCase = ConnectionUseCase(proxy: proxy, credentialRepository: repository)

        // 3. 驗證業務結果
        let state = await useCase.connect()
        #expect(state.isConnected == scenario.expectedConnected)
    }
}
```

### Mock：`CajexApplicationTests/Mocks/MockCredentialRepository.swift`

```swift
import CajexDomain
import Synchronization

/// 極簡 Mock：只記錄呼叫、回放預設值，不含任何業務邏輯。
final class MockCredentialRepository: ICredentialRepository, Sendable {
    private let state: Mutex<State>

    private struct State {
        var stored: DeviceCredential?
        var saveCallCount = 0
    }

    init(stored: DeviceCredential?) {
        self.state = Mutex(State(stored: stored))
    }

    var saveCallCount: Int { state.withLock { $0.saveCallCount } }

    func load() throws -> DeviceCredential? { state.withLock { $0.stored } }
    func save(_ credential: DeviceCredential) throws { state.withLock { $0.saveCallCount += 1 } }
    func clear() throws {}
}
```

> 範本中的型別名稱僅示意；實際型別以 `CajexDomain` 為準。
