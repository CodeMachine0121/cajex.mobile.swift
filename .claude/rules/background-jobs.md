# 背景與長時間工作（Background / Long-running Work）

iOS App 沒有常駐背景 job：App 進入背景後很快被凍結，串流與計時器都會停。因此「背景作業」在本專案的重點是**前景恢復**，而不是排程。

## 長時間工作的歸屬

- 串流訂閱、重連退避、輪詢等長時間工作，**由 `CajexApplication` 的 UseCase（有狀態者用 `actor`）擁有**，不寫在 View / ViewModel 裡。
- 一律用**結構化並行**；需要保存的 `Task` 由其擁有者持有 handle 並負責取消。**不使用 `Task.detached`**，不留無人持有的孤兒 `Task`。
- ViewModel 只負責在生命週期（`.task` / `scenePhase`）上啟動與取消，邏輯在 UseCase。
- 重連一律**指數退避 + 上限 + 抖動**，且可被取消；網路明確不可用（`INetworkPathMonitor` 回報離線）時暫停重連，不空轉。

## 前景 / 網路恢復

- App 回到前景（`scenePhase == .active`）或網路路徑改變（Wi-Fi / 4G / 5G 切換、離線 → 上線）時，由 UseCase 執行**恢復流程**：重新取得快照 → 重建輸出串流 → 更新連線狀態。
- 恢復流程**以快照為準**，不假設斷線期間串流內容完整；串流重建後以伺服器快照對齊。
- 憑證過期要先走 Token 刷新（`ICredentialRepository`），失敗才進入「需重新配對」狀態。
- **非冪等指令（啟動 / 停止 / 送輸入）斷線後不得自動重送**；先查詢最新狀態，再由使用者或明確規則決定。冪等查詢才可自動重試。

## 若引入 `BGTaskScheduler`

若日後需要系統排程的背景工作（`BGAppRefreshTask` / `BGProcessingTask`），沿用以下配置規則：

- 背景 job 集中放 `CajexInfrastructure/Jobs/`，**一個 job 一個檔案**、`Job` 後綴。
- 每個 job 實作同一個 `IBackgroundJob` protocol（放 `CajexDomain/Interfaces/`，`Sendable`）。
- Job manager **只依賴 `IBackgroundJob` 的集合**，統一註冊；不認識任何具體 job。
- job 的建立與 `BGTaskScheduler.shared.register` 的註冊放**組裝根**（App 殼），`Info.plist` 的 `BGTaskSchedulerPermittedIdentifiers` 同步維護。
- 每個 job 的執行間隔由**設定**控制；設 `0` 或負值即停用。提供**全域總開關**。
- 系統給的執行時間有限：job 必須能被中途取消（`expirationHandler` → 取消 `Task`），且寫入是原子的。
- 背景工作中**同樣禁止**把敏感資料寫入 log 或明文儲存。
