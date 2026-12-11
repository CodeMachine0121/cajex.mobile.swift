# Code Style（Swift 6 原則）

大小寫、格式、lint 設定 follow Swift 官方慣例與工具（Swift API Design Guidelines、`swift-format` / SwiftLint 若專案有導入）。本檔只規定跨檔案都成立的原則。

## 型別要明確

- **禁止用「任意型別」當資料多型手段**（`Any` / `AnyObject` / `[String: Any]` / `AnyHashable`）。
- 需要多型時用**具名 protocol 或帶關聯值的 `enum`（封閉聯合）**。
- 唯一可接受的情境：泛型型別參數，以及對接系統 / 第三方 API 時它自己要求的鬆散結構（如 `JSONSerialization`、Keychain 的 `[String: Any]` query 字典），且需侷限在 `CajexInfrastructure` 內。
- **禁止 force unwrap（`!`）、`try!`、`as!`**；用 `guard let` / `if let` / `throws` 處理。測試碼內可用 `#require` 取代。

## 變數宣告當下即賦值

禁止「先宣告、後賦值」。**預設用 `let`**，真的要變才用 `var`。

```swift
// ❌
var total: Int
total = calculate()

// ✅
let total = calculate()
```

例外：`Codable` 的 decode 目標（框架幫你填值）。

## 行為掛在物件上

- 業務計算一律是 **Domain Model 的 method**，不是散落的全域函式或 static 工具函式。
- **model 內禁止任何 `static` member**（entity / domain model / DTO / VO 皆然），含看似無害的工廠、常數與轉換。建構用 `init`，轉換用來源身上的 `toXxx()`——詳見 [architecture.md](architecture.md)。Swift 語言強制的 `static`（`==`、`<`、`CodingKeys` 等）見 [architecture/swift-spm-modular.md](architecture/swift-spm-modular.md) 差異表。
- **禁止 `private static` method**：它的參數屬於誰，就把 method 搬進誰裡面，改用自身 property 運算。
- **`private` method 只有被 2 個以上 public method 共用時才留**，否則直接 inline。
- 詳細做法與範例見 [architecture.md](architecture.md) 的「`private static` 一律不留」。
- 例外：真正無狀態的轉換模組（parser、formatter）可用**無狀態 `struct` + instance method**，見下方 helper 門檻。

### 禁止 static helper type

**不准開 `XxxHelper` / `XxxUtils` / `XxxManager` 這類「一堆靜態方法的雜物櫃」**，也不准用 `enum Xxx { static func ... }`（caseless enum 當 namespace）偷渡。

看到想寫 helper 的衝動，先照 [architecture.md](architecture.md) 的三步搬家：這個方法的參數屬於誰，就搬進誰裡面。多數 helper 的存在，只是因為行為沒有放回它的資料旁邊。

**真的不得已**才建立 helper 型別，門檻是**全部**符合：

1. 完全無狀態，且**不碰任何領域資料**（碰了就該是 Domain Model 的行為）
2. 沒有任何一個既有物件「擁有」這個行為——搬給誰都不合理
3. 純技術性轉換或框架黏合（格式解析、編碼轉換、字串正規化，例如 ANSI 終端機控制碼處理）

符合的話：

- **一律放 `CajexInfrastructure/Utilities/` 資料夾**，不散落在各層。
- 寫成 **`Sendable` 的無狀態 `struct` + instance method**，由使用處注入；**不用 static**。
- 命名照 Swift 慣例，但職責要具體（`ANSITerminalParser` 優於 `TextUtils`）。
- 不放任何業務規則。**業務規則進了 `Utilities/` 就是設計錯了。**
- Application / Features 需要它時，在 `CajexDomain` 定義 protocol，由組裝根注入（Features 不得直接 import Infrastructure）。

## 並行（Swift 6 strict concurrency）

- 所有 `-swiftLanguageMode(.v6)` 的警告都視為錯誤處理，**不關閉、不降級**。
- 跨並行邊界的型別一律 `Sendable`：`struct` / `enum` 的欄位都 `Sendable`；protocol 一律繼承 `Sendable`。
- 有可變共享狀態的物件（連線狀態機、串流管理）用 **`actor`**；不要用 class + lock 自己拼。
- ViewModel 一律 `@MainActor`；UI 狀態只在 main actor 上改。
- **禁止** `@unchecked Sendable`、`nonisolated(unsafe)`、`DispatchQueue` 手動同步，除非在 `CajexInfrastructure` 內包裝系統 API 確有必要，且註解寫明理由。
- 非同步資料流用 `AsyncStream` / `AsyncThrowingStream`，**不引入 Combine**。
- 不使用 `Task.detached`；子任務用結構化並行（`async let` / `TaskGroup`）或由生命週期擁有者持有並取消（見 [background-jobs.md](background-jobs.md)）。

## 金額用精確小數型別

- 價格、金額等**金錢欄位一律用 `Decimal`**，**禁用 `Float` / `Double`**。
- 非金額的權重、比例、分數可用 `Double`。

## 錯誤處理

- 對外邊界（Connect-RPC、Keychain、系統 API）的錯誤要**包成領域可辨識的錯誤**（`CajexDomain/Errors/` 的 `enum XxxError: Error, Sendable`），讓 UseCase / ViewModel 能對映到使用者可理解的狀態，而不是把 `URLError`、`OSStatus` 原封丟出去。
- **禁止吞錯誤**（`try?` 後不處理、空的 `catch`）；不得已使用 `try?` 時註解寫明為何可忽略。
- 敏感資料（Token、Refresh Token、配對碼）**不得出現在 log / 錯誤訊息 / 除錯輸出**。
