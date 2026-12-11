# Architecture — 入口

本檔只做兩件事：

1. 告訴你**這個專案該讀哪一份架構規則**。
2. 列出**不論哪種架構都成立**的共用原則。

各架構自己的資料夾結構、層次、命名覆寫，寫在 `architecture/` 底下。

## 選架構

| 專案型態 | 讀哪份 |
| :--- | :--- |
| iOS App：薄 Xcode App 殼 + 模組化本地 SPM Package（`CajexDomain` / `CajexApplication` / `CajexInfrastructure` / `CajexFeatures`）——**本專案** | [architecture/swift-spm-modular.md](architecture/swift-spm-modular.md) |
| Clean / Onion 分層（`domain/` `application/` `controller/` `infrastructure/`）——概念基準，不直接採用 | [architecture/layered.md](architecture/layered.md) |

怎麼判斷專案用哪一種：

1. **專案文件有寫**（README、`docs/`）→ 照寫的。
2. **沒寫** → 看既有目錄結構，跟上表比對。
3. **新專案、還沒有結構** → 先問使用者，不要自己挑。

選定架構後，測試也讀對應的那份（見 [testing.md](testing.md)）。

> 要加新架構：在 `architecture/` 開一份新檔，在上表補一行；測試若有差異，`testing/` 也補一份。

## 共用原則（所有架構都成立）

### 依賴方向指向核心

- **依賴方向一律指向業務核心**；核心不認識 HTTP、URLSession、Keychain、任何第三方 SDK、任何 UI 框架。
- 外部資源（網路、Keychain、系統 API）一律**透過 protocol**被核心使用，實作放在基礎設施那一側（DIP——細節依賴抽象）。
- **組裝根**（`AppCompositionRoot`）是唯一知道所有具體型別的地方，負責 DI 組裝與設定讀取。其他地方不准自己建立依賴，也不使用 singleton / service locator。
- 應用程式原始碼放在 SPM package 內，**可見度預設 `internal`**，只有跨 target 必須使用的型別才標 `public`。
- **不使用「port」一詞或資料夾**——對外抽象一律稱「protocol」（或「介面」）。

### 行為住在它操作的資料旁邊

#### model 內一律不得有 `static` member

**entity、domain model、DTO、VO 一律不得有任何 `static` method / property**，不論公開或私有。model 是資料，不是工具箱。

最常見的違規是**用 static 做 model 之間的轉換**：

```
❌ OrderDomain.fromEntity(order)         ← 轉換掛在目標身上，還是個 static
❌ DaemonEndpointVo.parse("100.64.0.1")  ← 名為工廠，實為 static 工具
✅ order.toDomain()                      ← 轉換掛在來源身上，是 instance method
✅ DaemonEndpointVo(host: "100.64.0.1", port: 8443)  ← 建構就用 init，正規化寫在 init 內
```

**要從 A 變成 B，method 就寫在 A 身上，叫 `toB()`。** 轉換讀的是 A 的 property——寫在 B 上就得把 A 整個傳進去，那正是 Feature Envy。

建立時的驗證或正規化（非法值 → 安全預設值、數值 clamp），**一律寫在 `init` 裡**（需要拒絕時用 `throws` / failable `init`），不為此開 static 工廠。

Swift 語言本身強制要求的 `static` 不算違規，詳見 [architecture/swift-spm-modular.md](architecture/swift-spm-modular.md) 的差異表。

#### `private static` 一律不留

看到 `private static`，**不要只是改成 public**。三步搬家：

1. **看它的參數來自哪一個 module** —— 參數是誰，行為就屬於誰（Feature Envy）。
2. **把參數換成該 module 本身**，把整個 method **搬進那個 module**。
3. 搬進去後，method 內部**改用自身的 property 運算**，參數就消失了。

```
❌ UseCase 裡的 private static func toDto(_ entity: Agent)   ← 參數全部來自 entity，行為卻住在 UseCase
✅ entity / domain 自己的 toDto() → 回傳一個新的 DTO           ← 由實例呼叫，內部讀自身 property
```

這類「資料形狀轉換」不算業務邏輯，放在 entity 上沒問題。

#### `private` method 也要先過門檻

| 被幾個 public method 使用 | 做法 |
| :--- | :--- |
| **2 個以上** | 有共用價值，可以留成 private helper |
| **只有 1 個** | **直接 inline 回原本的 method** |

抽 method 的理由只有「消除重複」與「行為屬於別人」，不是「這段太長」。太長是拆物件的訊號。

### `Utilities/`

唯一允許放 helper 型別的地方，且只收「不得已」的純技術性工具（門檻見 [code-style.md](code-style.md)）。預設不該有東西進去。
