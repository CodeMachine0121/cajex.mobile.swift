# Persistence — 本機儲存與憑證安全

本專案是 iOS 用戶端，**沒有伺服器端資料庫**。持久化只有兩類：敏感憑證（Keychain）與非敏感的本機資料。

## 敏感憑證一律進 Keychain

**Device Token、Refresh Token、配對取得的任何密鑰**，一律透過 **`ICredentialRepository`** 存取，由 **iOS Keychain（`Security.framework`）** 實作。

- **禁止**存進 `UserDefaults`、`@AppStorage`、plist、純檔案、SwiftData / Core Data、`NSCache`、App 內任何明文儲存。
- **禁止**出現在 log、`print`、錯誤訊息、崩潰回報、除錯輸出。
- `ICredentialRepository` 放 `CajexDomain/Interfaces/`；實作 `CredentialRepository` 放 `CajexInfrastructure/Repositories/`。**只有 Infrastructure 可以 `import Security`**。
- Keychain 項目以 `kSecClassGenericPassword` 儲存，並設定適當的 `kSecAttrAccessible`（預設 `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`，不同步到 iCloud、不隨備份還原到其他裝置）。
- Keychain 的 `OSStatus` 錯誤一律在 Repository 內**包成領域錯誤**再往內拋。
- 一個聚合（憑證）對應一個 repository，**讀寫都在同一個 repository**，不拆 reader / writer。

```
✅ UseCase → ICredentialRepository → CredentialRepository（Keychain）
❌ UseCase / ViewModel 直接呼叫 SecItemAdd、UserDefaults.standard.set(token, ...)
```

## 非敏感的本機資料

- 使用者偏好、上次連線位置等**非敏感**資料也要透過 `I*Repository` 存取，不在 UseCase / ViewModel 裡直接碰 `UserDefaults`。
- 判斷是否敏感：**洩漏後能否讓他人存取使用者的 Daemon / 專案 / 程式碼？** 能的一律視為敏感，進 Keychain。

## 本機資料庫（若日後引入）

若需要本機快取 / 資料庫，一律 **Code First**：

- 使用 **SwiftData**（型別安全 API），schema 的單一來源是程式碼（`@Model` 型別與 `VersionedSchema` / `SchemaMigrationPlan`），**禁止手寫 SQL 字串**（含 `sqlite3` 直連、GRDB 的 raw SQL 字串拼接）。
- `@Model` 型別是**持久化專用的 entity**，只放在 `CajexInfrastructure`，**不外洩到 Domain / Application / Features**；Repository 負責 `@Model` ↔ domain entity 的轉換（`model.toEntity()`）。
- migration 視為程式碼的一部分，隨 commit 進版控。
- 一個 entity 對應一個 repository，protocol 放 `CajexDomain/Interfaces/`，實作放 `CajexInfrastructure/Repositories/`。
