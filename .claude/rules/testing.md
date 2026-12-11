# Testing — 入口

本檔只做兩件事：

1. 告訴你**這個專案的測試該讀哪一份**。
2. 列出**不論哪種架構都成立**的測試原則。

## 選測試做法

**跟著專案的架構走**（架構怎麼選見 [architecture.md](architecture.md)）：

| 架構 | 讀哪份 |
| :--- | :--- |
| 薄 Xcode App 殼 + 模組化本地 SPM Package（本專案） | [testing/swift-spm-modular.md](testing/swift-spm-modular.md) |
| Clean / Onion 分層（概念基準） | [testing/layered.md](testing/layered.md) |

## 共用原則（所有架構都成立）

### 只測業務行為

- 驗證「給定輸入 → 得到什麼業務結果」，不驗證內部呼叫了哪些私有方法、欄位怎麼存。
- 只透過**公開 method** 驅動受測目標。重構內部實作時，測試不該跟著壞。
- 不為 SwiftUI、`URLSession`、`Security.framework`、第三方 SDK 本身寫測試。
- 一律 **table-driven / 參數化測試**（Swift Testing 的 `@Test(arguments:)`），一個案例一組輸入輸出。正常流程與邊界錯誤都要有。

### Mocking：只對邊界 protocol 放替身

- 替身只針對 **protocol**（`I*Proxy` / `I*Repository` / `I*Monitor`）。
- Swift 沒有執行期反射式 mocking 框架，**優先用編譯期 mock 工具**；未引入前允許**極簡手寫 Mock**（只記錄呼叫、回放預設值）。細節與限制見 [testing/swift-spm-modular.md](testing/swift-spm-modular.md)。
- **禁止有邏輯的假物件**——不准出現 `FakeDaemonProxy`、`InMemoryCredentialRepository`、含條件判斷的 `StubXxx` 這類自己刻邏輯的假實作。
- 需要被 mock 的東西一定要先有 protocol。沒有 protocol 就先補，不要為了測試改用具體型別。
- 替身只設在**最外層的邊界**：Proxy / Repository / Monitor（網路、Keychain、系統狀態、時間、亂數）。

### 內部邏輯用真的

- 內部的業務元件（UseCase、domain model、無狀態計算元件）**注入真實實例**，不 mock。
- 這會連帶測到下層邏輯——是刻意的「**測試力度放大**」，也省下過度 mock 的維護成本。
