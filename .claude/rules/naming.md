# Naming Conventions

Swift 專案的命名規範。**大小寫、檔名格式一律 follow Swift 自身的慣例**（Swift API Design Guidelines：型別 `UpperCamelCase`、成員 `lowerCamelCase`），本檔只規定「名字怎麼取」。

> 本檔的資料夾路徑（`Entities/`、`Domains/`、`Dto/`、`Vo/`、`Interfaces/`）與層後綴以 [architecture/swift-spm-modular.md](architecture/swift-spm-modular.md) 為準。

## 通則

- **命名一律全名，避免縮寫**（`NetworkPath` 不寫 `NetPath`、`ConfidenceLevel` 不寫 `ConfLvl`）。
- 識別字的大小寫風格 follow Swift 慣例：型別 / protocol / enum `PascalCase`；變數、函式、enum case `camelCase`；縮寫詞（`ANSI`、`URL`、`ID`）在型別名內整段大寫（`ANSITerminalParser`、`projectID`）。
- 本機資料庫（若引入 SwiftData）的名稱一樣要全名不縮寫。

## 各層角色固定後綴

| 角色 | 後綴 | 層 |
| :--- | :--- | :--- |
| Application（用例） | `UseCase` | `CajexApplication` |
| Repository | `Repository` | `CajexInfrastructure` |
| Proxy | `Proxy` | `CajexInfrastructure` |
| 系統狀態觀察 | `Monitor` | `CajexInfrastructure` |
| ViewModel | `ViewModel` | `CajexFeatures` |
| SwiftUI 畫面 | `View` | `CajexFeatures` |
| Wire 型別（Connect-RPC 訊息） | `Wire` | `CajexInfrastructure`（`internal`） |
| 測試 Mock | `Mock` 前綴 | 測試 target |

`UseCase` 後綴**僅**用於跨物件的編排；單一物件的計算放它自己的 Domain Model。

### 外部資源一律用 `Proxy`

**只要是透過 API 呼叫外部資源 / 服務，封裝它的物件一律以 `Proxy` 結尾。** 不論對方是 Connect-RPC、REST、gRPC、WebSocket 或第三方 SDK。

- **protocol** 用「做什麼事」命名：`I{能力}Proxy`，放 `CajexDomain/Interfaces/`。
- **實作**用「誰來做」命名：`{Provider}{能力}Proxy`，放 infrastructure。
- **不使用 `Client`、`Gateway`、`Adapter`、`Api`、`Connector`、`Service` 等同義後綴。**
- **一個外部資源一個 Proxy**：所有對該資源的呼叫都從這個 proxy 出去，其他層一律透過 protocol 呼叫，不得在 Application / Domain / Features 直接碰 `URLSession` 或第三方 SDK。
- Proxy 負責把外部回傳的原始格式（wire 型別）**正規化成 entity / VO / DTO** 再往內傳，不把 wire 格式漏進 domain。

存取本機持久化資料（Keychain、SwiftData）的物件用 `Repository`；系統狀態的觀察（`NWPathMonitor`、App 生命週期）用 `Monitor`（或 `Proxy`，擇一，同一專案內一致）；其餘外部資源都是 `Proxy`。

## 資料物件命名

| 類別 | 規則 | 位置 |
| :--- | :--- | :--- |
| **Entity**（乾淨 Data Model，只有欄位） | 以領域語彙命名，**不加任何後綴** | `CajexDomain/Entities/` |
| **Domain Model**（行為所在地） | **`Domain` 後綴** | `CajexDomain/Domains/` |
| **DTO**（UseCase 回傳給 Features 的純資料；也是 UseCase 的輸入形狀） | `Dto` 後綴 | `CajexDomain/Dto/` |
| **VO**（不可變、無行為的值物件，含封閉聯合 enum） | **`Vo` 後綴** | `CajexDomain/Vo/` |
| **領域錯誤** | `Error` 後綴（`enum XxxError: Error, Sendable`） | `CajexDomain/Errors/` |

- 沒有 `Request` / `Response` 型別：wire 格式型別只存在於 Infrastructure（`Wire` 後綴、`internal`）。
- 回應**直接回傳 DTO**，不另立 `Response` 型別。

### 四種 model 的後綴一眼可辨

同一個領域概念會同時存在四種形狀，後綴就是它們的身分證——看到名字就知道它屬於哪一層、能不能帶行為、能不能離開 domain：

```
Agent           entity      只有欄位
AgentDomain     行為         由 entity 轉換而來，業務規則住在這裡
AgentDto        對外形狀      domain / UseCase 交給 Features 的唯一形狀
DaemonEndpointVo 值          不可變、無行為
```

**Entity 是唯一不帶後綴的**，因為它是那個領域概念的本體；其餘三種都是它的某種投影，各自加上後綴表明自己是什麼。

## protocol：以「能力」抽象命名，不以「供應商」命名

- `protocol` 只用於「行為契約」，一律 `I` 前綴，**一律繼承 `Sendable`**。
- **集中放在 `CajexDomain/Interfaces/`，一個 protocol 一個檔案。**
- **實作檔內不得宣告任何 protocol。**
- 不使用「port」一詞或資料夾。

### protocol 只抽象「行為」，絕不抽象「資料」

**`protocol` 的唯一用途是抽象業務層的 method——repository、proxy、monitor 這類「做什麼事」的契約。**
**資料一律用 `struct` / `enum` 定義，不論它是 entity、domain model、DTO、VO 還是 UseCase 的參數。**

```swift
✅ protocol IDaemonProxy: Sendable { func listAgents(...) async throws -> [AgentDto] }   // 行為契約，有多個實作要替換
❌ protocol AgentSummary { var agentId: String { get } }                                  // 這是資料，該用 struct
✅ struct AgentDto: Sendable, Equatable { ... func toDomain() -> AgentDomain }            // init 可驗證、可帶 toXxx() 轉換
```

判準很簡單：**它有沒有「多個實作要替換」？** 沒有就不該是 protocol。一份資料形狀永遠只有一種樣子，抽成 protocol 只是讓它從此無法帶 `init` 驗證、無法帶 `toXxx()` 轉換。（測試用 Mock 也算「第二個實作」，因此邊界 protocol 成立。）

**UseCase 接收的物件一律用 DTO。** 需要一組參數時，把它們封裝成 `XxxDto`，不要抽 protocol，也不要用 tuple / `[String: Any]` 當參數。

### 核心原則

**protocol 命名要 focus 在「這個能力是什麼」，而不是「現在是誰在提供」。**

供應商 / 技術（Connect-RPC、Keychain、Tailscale）只是眾多可替換實作的其中之一。protocol 若綁死供應商，換一家就得多開一個，抽象就失效了。

```
❌ IKeychainProxy   ← 綁死技術，換成別的儲存就得再開新 protocol
✅ ICredentialRepository   ← 綁定能力，Keychain / 其他安全儲存都能實作
```

| protocol（能力，抽象） | 實作（具體） |
| :--- | :--- |
| `ICredentialRepository` | `CredentialRepository`（Keychain） |
| `IDaemonProxy`（遠端 Daemon 能力） | `DaemonProxy`（Connect-RPC over Tailscale） |
| `INetworkPathMonitor` | `NetworkPathMonitor`（`NWPathMonitor`） |
| `IClockProxy` | `SystemClockProxy` |

判斷方式：**如果明天換一家供應商 / 換一種底層技術，protocol 名字要不用改**——改到了就代表抽象層次不對。

### 同樣原則套用到所有角色

| 角色 | protocol | 實作 |
| :--- | :--- | :--- |
| Repository | `I{聚合}Repository` | `{聚合}Repository`（不叫 `IKeychainCredentialRepository`） |
| Proxy | `I{能力}Proxy` | `{Provider}{能力}Proxy` 或純角色名 |
| Monitor | `I{能力}Monitor` | `{能力}Monitor` |
| UseCase | **不抽 protocol** | `{用例}UseCase`（具體型別注入） |

Repository 的抽象維度是**聚合 / 資料**，不是儲存技術。

## 具體實作：純角色名 + 必要的辨識前綴

實作**不帶 `I`**，也**不帶技術前綴**：

- `ICredentialRepository` 的實作是 `CredentialRepository`（**不是** `KeychainCredentialRepository`）

唯一可加的前綴是**供應商名**，且僅在該 protocol 確實會有多個供應商實作時。若目前只有單一實作且短期不會換，實作直接用純角色名。

## 檔名

**檔名一律 `PascalCase.swift`**，並遵守：

- **一個檔案一個主型別，檔名等於主型別名**（`AgentDomain.swift`）；不用 `AgentDtos.swift` 這種複數合併檔。
- protocol 檔獨立成檔，檔名帶 `I` 前綴（`IDaemonProxy.swift`）；**不把多個 protocol 塞進同一個 `XxxCapabilities.swift`**。
- 實作檔用實作本身的名字（純角色名，或帶供應商前綴）。
- 與主型別強相關的 `extension`、`private` 輔助型別可與主型別同檔；其他 `extension` 不另開 `Foo+Bar.swift` 雜物檔。
- Mock 檔放測試 target 的 `Mocks/`，檔名 `Mock{名稱}.swift`；若由 macro / codegen 產生，沿用工具預設命名，不手改。

## 業務詞彙

**不得自創同義詞。** 若專案有維護通用語言地圖（UL-MAP / glossary），新增業務詞彙一律先進地圖，再進程式碼。
