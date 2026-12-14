# Audit: UI actions without real backing or outside product scope

Scope: every interactive control in `Packages/CajexKit/Sources/CajexFeatures` and `App/Sources`
(buttons, menus and `•••` entries, context menus, toolbar items, toggles, pickers, links, text-field submit,
pull-to-refresh). Each control is traced to the use case → `DaemonProxy` procedure → Go daemon handler
(sibling repo `cajex`, commit `f90a685`).

Verdicts:

- **UNBACKED**: does nothing, is a stub, calls an RPC that does not exist or cannot do what the label says, sends a
  hard-coded input pretending to be a feature, or shows placeholder data.
- **OUT OF SCOPE**: mutates state from a screen that is meant to be read-only.
- **OK**: backed by a real daemon RPC (or is purely local UI) and does what the label says.
- **DECISION**: backed, but whether the product should offer it was a product call. All three are now decided
  (see "Product decisions").

## Summary

| Verdict | Inventory rows |
| :--- | :--- |
| OK | 76 (includes the two Viewed toggles, the remaining Enter / Ctrl+C quick keys, the "已結束 (N)" row, and the Board picker / open / close controls) |
| UNBACKED | 2 (the Agent detail input field / send button, and its quick keys, only while the agent is `queued`; fixed) |
| OUT OF SCOPE | 0 (merge / remove worktree were already removed on `main`) |
| DECISION | 0 (all three decided: see "Product decisions") |

A row can group closely related controls (for example the 2-step confirmation buttons, or the fields of one form).
The Agent detail input and quick keys appear twice: UNBACKED while the agent is queued, and OK in every
other state.

Fixed: the Agent detail screen no longer shows the input field, send button and quick keys for a queued agent.
`AgentStatusVo.acceptsInput` is true for `starting`, `running` and `frozen`. No use case, proxy method or wire type
became dead, because `SendInput` is still used for the other states.

Follow-up changes after the product decisions (commits `bacabe5`, `f3c35a1`, `41c1fc3`):

- Agent detail quick keys: "✓ Approve (y)", "✕ Reject (n)" and "⏹ Stop" removed. "Enter ↵" and "Ctrl+C" stay. The
  toolbar "停止" stays. No method became dead: `sendTextInput(overrideText:appendNewline:)` is still used by Enter.
- Start Agent on a closed project: "啟動新 Agent（project）" in the Agents tab and "啟動 Agent" in the command sheet
  are not shown when the active project is not open (no disabled button). The rule is
  `AgentsViewModel.canStartAgent(in:)` (`project.isOpen`). These are the only two entry points; the project menus
  (Projects tab, project switcher) never offered Start Agent.
- Agent list shows only active agents: every status except `exited` (`starting`, `running`, `queued`, `frozen`, and
  `unknown`, so an agent the app cannot classify is never hidden). Exited agents sit in a collapsed "已結束 (N)" row at
  the bottom of the list; tapping it expands them. The filter pills are now "全部 / 執行中 / 排隊中", all scoped to
  active agents. Rule: `AgentStatusVo.isEnded` and `AgentListFilterVo` in `CajexDomain`;
  `AgentsViewModel.activeAgents(matching:)` and `endedAgents`. The Agents tab is the only agent list in the app (the
  workspace board hosts it as its first tab); the tab badge uses the same `.running` filter.

Verification after the follow-up: `swift test` passed (114 tests in 24 suites, including the new
`AgentListFilterVo` and `AgentsViewModel` suites). `xcodebuild -project App/CajexMobile.xcodeproj -scheme CajexMobile
-destination 'generic/platform=iOS Simulator' build` succeeded. None of the screens were exercised on a simulator or
a live daemon.

Verification of the queued-agent fix: `swift test` in `Packages/CajexKit` passed (111 tests in 22 suites). `xcodebuild -scheme CajexMobile
-destination 'generic/platform=iOS Simulator' build` succeeded. The queued-state UI was not exercised on a simulator
or a live daemon.

- Boards on the Agents tab and command sheet:
  - Boards are flat (no Main Board). The horizontally scrolling Board picker above the agent list shows the open
    Boards in open order, with live agent counts, warning colour (frozen or failed exit), and `✓` when every agent
    has ended. The picker and its `+` stay visible when the project has no Board; the list then shows "尚無 Board"
    and agents without a Board are not listed.
  - The list reloads Boards and agents whenever it appears and on pull-to-refresh, so Boards opened on the desktop
    TUI, the CLI or by an agent show up; a failed `ListBoards` is shown as an error.
  - Starting an agent needs a shown Board and sends `StartAgentRequest.board` for it; with no Board there is no
    start entry.
  - "開啟 Board" prompts for a name and calls `AgentService/OpenBoard`; "關閉 Board" confirms with the count of
    affected live/queued agents and calls `AgentService/CloseBoard` by `board_id`. Every Board can be closed; a blank
    `board_id` is refused locally.
  - Opening a deep link or notification for an agent switches to that agent's Board.

## Daemon RPCs the app calls

All 25 procedures in `DaemonProxy` exist in `proto/cajex/*/v1/*.proto`, have a Connect handler in
`internal/*/delivery.go` (or `internal/agent/board_delivery.go`), and are reachable from a paired phone: the three
public ones are in `remotePublicProcedures` and the rest in `remoteAllowedProcedures` (`cmd/cajex/daemon.go:145-185`).
Every other daemon procedure fails closed as `PermissionDenied` for remote devices.

| Procedure | Daemon handler | Remote access |
| :--- | :--- | :--- |
| `HealthService/Check` | `internal/health/delivery.go:37` | public |
| `RemoteService/PairDevice` | `internal/remote/delivery.go:80` | public |
| `RemoteService/RefreshDeviceToken` | `internal/remote/delivery.go:99` | public |
| `RemoteService/GetRemoteStatus` | `internal/remote/delivery.go:115` | allowed |
| `RemoteService/RevokePairedDevice` | `internal/remote/delivery.go:168` (self only for remote callers) | allowed |
| `ProjectService/ListProjects` / `OpenProject` / `CloseProject` | `internal/project/delivery.go:52/74/83` | allowed |
| `WorktreeService/ListWorktrees` | `internal/worktree/delivery.go:90` | allowed |
| `ChangeService/ListChanges` / `GetFileChange` | `internal/change/delivery.go:129/146` | allowed |
| `ChangeService/MarkViewed` / `UnmarkViewed` | `internal/change/delivery.go:193/207` | allowed |
| `AgentService/ListAgents` / `GetAgent` / `StartAgent` / `StopAgent` | `internal/agent/delivery.go:122/180/95/192` | allowed |
| `AgentService/SendInput` / `StreamOutput` | `internal/agent/delivery.go:204/230` | allowed |
| `AgentService/FreezeProjects` / `ThawProjects` | `internal/agent/delivery.go:162/171` (SIGSTOP / SIGCONT the project's agents) | allowed |
| `AgentService/ListBoards` / `OpenBoard` / `CloseBoard` | `internal/agent/board_delivery.go:57/78/95` | allowed |
| `DaemonService/StopDaemon` | `internal/daemon/delivery.go:32` | allowed |

No control calls a procedure that is missing, stubbed, or not reachable remotely. The merge / remove-worktree
controls and their proxy plumbing were already removed on `main` before this audit.

## Control inventory

Paths are relative to `Packages/CajexKit/Sources/CajexFeatures/`. Line numbers are from the audited revision (`3a2f191`); after the fix, `AgentDetailView.swift` lines from `:46` on move down by 11.

### Server Hub — `Connection/ConnectionsHomeView.swift`, `Connection/ConnectionRowView.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Network status line (opens network sheet) | `ConnectionsHomeView.swift:133` | OK | Local; shows embedded Tailscale node state (`ITailscaleNodeProxy`) and `NWPathMonitor` path | — |
| Tailscale "登入" | `ConnectionsHomeView.swift:331` | OK | Opens the embedded node's real `authURL` in `ASWebAuthenticationSession` | — |
| Feedback banner ✕ | `ConnectionsHomeView.swift:360` | OK | Local dismiss | — |
| Pull to refresh | `ConnectionsHomeView.swift:66` | OK | `evaluateConnection` → `Check`, `RefreshDeviceToken`, `GetRemoteStatus` | — |
| Server row tap | `ConnectionRowView.swift:17` | OK | Select / reconnect → same RPCs, then enters the workspace | — |
| ••• "重新檢查" | `ConnectionsHomeView.swift:199` | OK | Same as pull to refresh | — |
| ••• "設為使用中" | `ConnectionsHomeView.swift:205` | OK | `selectServer` → health + auth checks | — |
| ••• "中斷連線" | `ConnectionsHomeView.swift:213` | OK | Local session disconnect; credentials kept; label matches | — |
| ••• "停止 Daemon" + 2-step confirm | `ConnectionsHomeView.swift:219`, `:110`, `:118` | OK | `DaemonService/StopDaemon`, deliberately remote-allowed | — |
| ••• "解除配對" + confirm | `ConnectionsHomeView.swift:228`, `:95` | OK | `RevokePairedDevice` (self) + Keychain delete | — |
| "新增主機" | `ConnectionsHomeView.swift:172` | OK | Opens pairing sheet | — |
| Primary "開啟 {host}" / "重新連線" | `ConnectionsHomeView.swift:240`, `:244` | OK | Enter workspace / `reconnect` | — |
| Empty state "掃描 QR 碼" / "改用配對碼" | `ConnectionsHomeView.swift:300`, `:306` | OK | Opens pairing sheet in the chosen mode | — |

### Pairing — `Connection/AddConnectionView.swift`, `Connection/QRCodeScannerView.swift`, `Connection/NetworkStatusSheet.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Mode picker (QR / code) | `AddConnectionView.swift:39` | OK | Local | — |
| "關閉" | `AddConnectionView.swift:67` | OK | Local dismiss | — |
| Tailscale sign-in | `AddConnectionView.swift:82` | OK | Embedded node `authURL` | — |
| QR scan result | `AddConnectionView.swift:113` | OK | `RemoteService/PairDevice` | — |
| Endpoint / code / device-name fields, "配對" | `AddConnectionView.swift:182-291` | OK | `RemoteService/PairDevice` | — |
| Scanner close | `QRCodeScannerView.swift:86` | OK | Local dismiss | — |
| Network sheet "完成" | `NetworkStatusSheet.swift:39` | OK | Local dismiss | — |

### Workspace shell — `Workspace/DaemonWorkspaceView.swift`, `Connection/ConnectionStatusBanner.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Project title (project switcher) | `DaemonWorkspaceView.swift:221` | OK | Local sheet | — |
| Server line (server switcher) | `DaemonWorkspaceView.swift:244` | OK | Local sheet | — |
| ⌘ command button | `DaemonWorkspaceView.swift:269` | OK | Opens `QuickCommandSheet` | — |
| Frozen banner "解除凍結" | `DaemonWorkspaceView.swift:301` | OK | `AgentService/ThawProjects` | — |
| Status banner "重連" | `ConnectionStatusBanner.swift:38` | OK | `reconnect` | — |
| Stop-Daemon 2-step confirm | `DaemonWorkspaceView.swift:198`, `:206` | OK | `StopDaemon` | — |

### Command sheet — `Workspace/QuickCommandSheet.swift` (dispatch in `DaemonWorkspaceView.swift:356`)

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Search field | `QuickCommandSheet.swift:46` | OK | Local filter | — |
| "啟動 Agent" | `QuickCommandSheet.swift:120` | OK | Opens Start Agent sheet → `StartAgent` (on the shown Board) | Hidden when the active project is not open (decision 3) |
| "開啟 Board" | `QuickCommandSheet.swift` | OK | Name prompt → `AgentService/OpenBoard` | — |
| "關閉 Board" + confirm | `QuickCommandSheet.swift` | OK | `AgentService/CloseBoard` (by `board_id`); hidden when no Board is shown | — |
| "凍結專案" / "解除凍結專案" | `QuickCommandSheet.swift:121` | OK | `FreezeProjects` / `ThawProjects` (one project) | — |
| "切換專案" / "前往 Review" / "切換主機" / "回到主機列表" | `QuickCommandSheet.swift:128-134` | OK | Local navigation | — |
| "重新同步" | `QuickCommandSheet.swift:130` | OK | `ListProjects`, `ListAgents`, `ListWorktrees`, `ListChanges` | — |
| "全部凍結" / "全部解除凍結" | `QuickCommandSheet.swift:131-132` | OK | `FreezeProjects` / `ThawProjects` with `all` | — |
| "中斷連線" | `QuickCommandSheet.swift:135` | OK | Local disconnect | — |
| "停止 Daemon" | `QuickCommandSheet.swift:136` | OK | `StopDaemon` after 2-step confirm | — |
| "完成" | `QuickCommandSheet.swift:88` | OK | Local dismiss | — |

### Switcher sheets — `Workspace/ServerSwitcherSheet.swift`, `Workspace/ProjectSwitcherSheet.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Server row | `ServerSwitcherSheet.swift:58` | OK | `selectServer` | — |
| "新增主機" / "管理主機" / "完成" | `ServerSwitcherSheet.swift:29`, `:31`, `:45` | OK | Local | — |
| Project search / row select / "完成" | `ProjectSwitcherSheet.swift:24`, `:55`, `:92` | OK | Local | — |
| Project row ••• (open/close, freeze/thaw) | `ProjectSwitcherSheet.swift:58`, `:67` | OK | Same as Projects tab below | — |
| Error ✕ | `ProjectSwitcherSheet.swift:108` | OK | Local | — |

### Projects tab — `Projects/ProjectsListView.swift`, `Projects/ProjectRowView.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Pull to refresh | `ProjectsListView.swift:47` | OK | `ListProjects`, `ListAgents` | — |
| Section menu "全部凍結" / "全部解除凍結" | `ProjectsListView.swift:92`, `:97` | OK | `FreezeProjects` / `ThawProjects` with `all` | — |
| Row tap (select project) | `ProjectRowView.swift:19` | OK | Local selection | — |
| ••• "開啟專案" / "關閉專案" | `ProjectRowView.swift:53` | OK | `OpenProject` / `CloseProject`; open is required by `StartAgent` (`internal/agent/usecase.go:132`) | — |
| ••• "凍結" / "解除凍結" | `ProjectRowView.swift:58` | OK | `FreezeProjects` / `ThawProjects` | — |
| Server ••• "切換主機" / "中斷連線" / "停止 Daemon" | `ProjectsListView.swift:169`, `:172`, `:183` | OK | Local / local / `StopDaemon` | — |
| Feedback ✕ | `ProjectsListView.swift:210` | OK | Local | — |

### Agents tab — `Agents/AgentsListView.swift`, `Agents/StartAgentView.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Board picker tabs | `AgentsListView.swift` | OK | Local selection over `AgentService/ListBoards`; filters agents to the shown Board | — |
| Board "+" ("開啟 Board") + name prompt | `AgentsListView.swift` | OK | `AgentService/OpenBoard` | — |
| Board close button / context menu "關閉 Board" + confirm | `AgentsListView.swift` | OK | `AgentService/CloseBoard` (by `board_id`); shown for every Board | — |
| Filter pills | `AgentsListView.swift:147` | OK | Local filter | "已結束" pill removed; pills cover active agents only (decision 4) |
| "已結束 (N)" row | added in `41c1fc3` | OK | Local; expands the exited agents | New (decision 4) |
| "啟動新 Agent（project）" | `AgentsListView.swift:47` | OK | Opens Start Agent sheet | Hidden when the project is not open (decision 3) |
| Agent card / "檢視串流 ›" | `AgentsListView.swift:197`, `:274` | OK | Push detail (`GetAgent`, `StreamOutput`) | — |
| Card "停止" + context menu "停止 Agent" + confirm | `AgentsListView.swift:261`, `:89`, `:129` | OK | `StopAgent`; also dequeues a queued agent (`internal/agent/stop_usecase.go:43`) | — |
| Pull to refresh | `AgentsListView.swift:104` | OK | `ListAgents` | — |
| Feedback ✕ | `AgentsListView.swift:303` | OK | Local | — |
| Start sheet: name, Program picker, permission picker, working directory | `StartAgentView.swift:35`, `:61`, `:89`, `:117` | OK | Map to `StartAgentRequest.name/command/permission_level/working_directory`; program ids and per-program levels match `internal/agentprogram/domain.go:28-92` | — |
| "立即啟動 Agent" | `StartAgentView.swift:139` | OK | `AgentService/StartAgent` (with `board` for the shown Board) | — |
| "取消" / error ✕ | `StartAgentView.swift:182`, `:198` | OK | Local | — |

### Agent detail — `Agents/AgentDetailView.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Toolbar ↻ | `AgentDetailView.swift:77` | OK | `GetAgent` + new `StreamOutput` | — |
| Toolbar "停止" + confirm | `AgentDetailView.swift:86`, `:105` | OK | `StopAgent` | — |
| Input field submit / send ↑ — **while the agent is `queued`** | `AgentDetailView.swift:224`, `:230` (dock gated by `isLive` at `:45`) | UNBACKED (in that state) | `isLive` includes `queued`, but a queued agent has no process: `SendInput` always returns `ErrAgentNotRunning` (`internal/agent/terminal_usecase.go:6-13`; queued agents are never in `running`) | Dock hidden for queued agents (`AgentStatusVo.acceptsInput`); shows "Agent 排隊中 · 啟動後即可輸入". Stop stays in the toolbar |
| Quick keys — **while the agent is `queued`** | `AgentDetailView.swift:154-197` | UNBACKED (in that state) | Same: every keystroke is rejected | Hidden with the dock (labels and behavior unchanged for other states) |
| Input field submit / send ↑ (starting, running, frozen) | `AgentDetailView.swift:224`, `:230` | OK | `AgentService/SendInput` writes to the agent PTY | — |
| Quick keys "✓ Approve (y)", "✕ Reject (n)", "Enter ↵", "Ctrl+C", "⏹ Stop" | `AgentDetailView.swift:154`, `:163`, `:172`, `:181`, `:190` | OK (decided) | See "Product decisions" | Approve, Reject and Stop removed; Enter and Ctrl+C kept |
| Output toolbar: wrap, A−, A+; "最新輸出" | `AgentDetailView.swift:388`, `:395`, `:403`, `:360` | OK | Local view settings | — |

### Review — `Changes/ChangesSummaryView.swift`, `Changes/FileDiffView.swift`

| Control | File:line | Verdict | Evidence | Fix applied |
| :--- | :--- | :--- | :--- | :--- |
| Worktree pills | `ChangesSummaryView.swift:97` | OK | Local selection | — |
| "全部" / "僅未閱" filter | `ChangesSummaryView.swift:170` | OK | Local filter | — |
| Pull to refresh / "重新載入" | `ChangesSummaryView.swift:76`, `:242` | OK | `ListWorktrees`, `ListChanges` | — |
| File row (push diff) | `ChangesSummaryView.swift:278` | OK | `GetFileChange` | — |
| Viewed ✓ toggle (list) | `ChangesSummaryView.swift:324` | OK (decided) | See "Product decisions" | Kept as is |
| Display menu: wrap, A+, A−, reset | `FileDiffView.swift:43-67` | OK | Local view settings | — |
| Viewed toggle (toolbar) | `FileDiffView.swift:76` | OK (decided) | See "Product decisions" | Kept as is |
| "仍要載入完整 Diff" | `FileDiffView.swift:163` | OK | `GetFileChange` with `include_large`; daemon withholds files over 5000 lines (`internal/change/domain.go:21`) | — |
| "上一個檔案" / "下一個檔案" | `FileDiffView.swift:323`, `:340` | OK | Local navigation | — |

### Root and App shell — `Root/MainTabView.swift`, `App/Sources/*`

No interactive controls. `MainTabView` only reacts to `scenePhase` and connection status; `CajexMobileApp` and
`AppCompositionRoot` only compose.

## Product decisions

Decided after the audit:

1. **Viewed / Unviewed toggle: keep as is.** "Read-only" for Review means "never changes the repository"; the
   reviewer's viewed bookkeeping is allowed.
2. **Agent detail quick keys: remove "✓ Approve (y)", "✕ Reject (n)" and the duplicate "⏹ Stop".** Keep "Enter ↵"
   and "Ctrl+C". The toolbar "停止" stays.
3. **Start Agent on a closed project: remove the entry** (not a disabled button) while the project is closed; keep it
   for open projects. Supersedes the "disable with a hint" suggestion under Observations.
4. **Agent list shows only active agents by default** (every status except `exited`), with a collapsed
   "已結束 (N)" row to see ended agents.

The analysis that led to decisions 1 and 2 follows, kept for reference.

1. **Viewed / Unviewed toggle on the Review screens** (`ChangesSummaryView.swift:324`, `FileDiffView.swift:76`).
   Calls `ChangeService/MarkViewed` / `UnmarkViewed`, which are real and remote-allowed. They write only the
   reviewer's bookkeeping in the daemon (the file's content hash at review time, `internal/change/usecase.go:143`),
   never the repository. The trade-off: it is the only write on a screen the product calls read-only. It drives the
   progress bar, the "僅未閱" filter, the "· 已更新" marker and the Review tab badge. Removing it makes Review purely
   read-only but leaves those as dead UI. Keeping it means "read-only" has to be defined as "never changes the
   repository".
2. **Agent detail quick keys** (`AgentDetailView.swift:154-197`). All five are real, but they are raw keystrokes, not
   features:
   - "✓ Approve (y)" / "✕ Reject (n)" send the literal bytes `y\r` / `n\r` through `SendInput`. Nothing on the daemon
     knows about an approval. If the agent is not at a y/n prompt (or the program uses a different key, for example a
     numbered menu), it types a stray `y`/`n` into the session. The labels suggest a real approval feature that does
     not exist. Options: rename them to plain keys (`y`, `n`), remove them, or wait for a daemon approval API.
   - "Enter ↵" sends `\r`; "Ctrl+C" sends `0x03`. These are honest about what they do.
   - "⏹ Stop" duplicates the toolbar "停止" (same `StopAgent` with confirmation). It is a destructive action placed
     among the keystroke chips.

## Observations (not changed)

- **Start Agent on a closed project** (resolved by decision 3). "啟動新 Agent" (`AgentsListView.swift:47`) and the "啟動 Agent" command
  (`QuickCommandSheet.swift:120`) are offered for any selected project. The daemon refuses `StartAgent` for a project
  that is not open (`ErrProjectNotOpen`, FailedPrecondition, `internal/agent/usecase.go:132`). The user sees the
  error and can open the project from the Projects tab, so this is a state-gating gap, not a missing feature.
  Suggested follow-up: disable the entry with an "open the project first" hint.
- **"停止 Daemon" appears in four places** (Hub row menu, Projects server menu, command sheet, plus the 2-step
  confirmation). The action is backed and confirmed twice. Whether a phone should be able to stop the daemon at all,
  given it cannot start it again, is a product question, but the daemon deliberately allows it remotely.
