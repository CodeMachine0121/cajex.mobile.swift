# Rules

iOS / Swift 專案的實作規範（架構、命名、風格、測試、流程），不含任何產品／業務知識。
大小寫、檔名格式、lint 工具一律 follow Swift 自身的慣例；本目錄只規定「怎麼設計、怎麼命名、怎麼測」。

產品知識（專案介紹、Daemon API、配對流程、領域詞彙）請另外寫在專案自己的文件，不要放進本目錄，也不要放進 `CLAUDE.md`——`CLAUDE.md` 只負責指路：什麼情境該讀哪一份規則。

## 共用規則

| 檔案 | 內容 |
| :--- | :--- |
| [architecture.md](architecture.md) | **架構入口**：選哪份架構檔、依賴方向、組裝根、**model 內禁 static（含 `fromXxx` 轉換）**、禁 private static（三步搬家）、private inline 門檻 |
| [naming.md](naming.md) | 命名規範：角色後綴、entity / `Domain` / `Dto` / `Vo` 後綴、**protocol 只抽象行為不抽象資料**、protocol 以**能力抽象**命名（`I` 前綴）、外部資源一律 `Proxy` 結尾、檔名對齊主型別（`PascalCase.swift`） |
| [code-style.md](code-style.md) | Swift 原則：禁任意型別（`Any`）、宣告即賦值、行為掛物件、**禁 static helper type（不得已才放 `Utilities/`）**、Swift 6 並行、金額用 `Decimal` |
| [persistence.md](persistence.md) | **敏感憑證只進 Keychain**（`ICredentialRepository`）、禁 `UserDefaults` / 檔案存 token、本機資料庫 Code First |
| [testing.md](testing.md) | **測試入口**：選哪份測試檔、**只測業務行為**、**只在邊界放 mock**、內部邏輯用真實實例 |
| [background-jobs.md](background-jobs.md) | iOS 背景 / 長時間工作：串流重連、前景恢復、網路切換、`BGTaskScheduler` |

## 依架構選讀

| 架構 | 架構檔 | 測試檔 |
| :--- | :--- | :--- |
| **薄 Xcode App 殼 + 模組化本地 SPM Package**（本專案採用） | [architecture/swift-spm-modular.md](architecture/swift-spm-modular.md) | [testing/swift-spm-modular.md](testing/swift-spm-modular.md) |
| Clean / Onion 分層（概念基準，非直接採用） | [architecture/layered.md](architecture/layered.md) | [testing/layered.md](testing/layered.md) |

`layered` 只是 `swift-spm-modular` 的概念來源（Entity / Domain Model / DTO / VO 的分工）；兩者衝突時，**以 `swift-spm-modular` 的「與共用規則的差異」表為準**。

架構檔與共用規則衝突時，**以架構檔的「與共用規則的差異」表為準**。
