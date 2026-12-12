# Hub redesign

User feedback: the hub was complicated and had far too much text. This pass rebuilds the hub screens as
grouped lists with one primary action per screen and secondary actions behind a `•••` menu. The dark theme,
the existing `CajexPalette` tokens and every real action stay the same.

Screens in scope: Server Hub (`ConnectionsHomeView`), the workspace header (`DaemonWorkspaceView`),
the Projects tab (`ProjectsListView`), and the server, project and command sheets.

## Before / after

| Screen | Board |
| --- | --- |
| Server Hub | ![hub](hub-redesign/hub-before-after.png) |
| Workspace header | ![workspace](hub-redesign/workspace-before-after.png) |
| Projects tab | ![projects](hub-redesign/projects-before-after.png) |

Captured on an iPhone 17 Pro simulator (iOS) with mock data: three paired servers and three projects, one of them frozen.
The Agents tab body in the workspace board belongs to another workstream and did not change here.

## Changes and the references behind them

All references are iOS screens on Mobbin.

### 1. Servers become one list; the hero card and three-button rows are gone

Before: a hero card with its own badge, three buttons and a `•••` menu, then a card per other server with three
more buttons each ("切換並進入", "設為主機", trash).
After: one grouped list. Tapping a row opens that server. Everything else is in the row's `•••` menu, and
"新增主機" is the last row of the list.

- [ChatGPT – Remote control](https://mobbin.com/screens/e2433fd5-d656-4693-af26-e24a5565c6e7): connections in
  one grouped list, a green dot for "Connected", and "+ Add connection" as the list's last row.
- [Apple Maps – Saved Places](https://mobbin.com/screens/8fc328d1-a084-4b42-b6e3-59faad43c220): every row in a
  grouped list ends in `•••`, with no inline buttons.
- [Todoist – Projects](https://mobbin.com/screens/c32d9b9e-c204-4ca7-810d-fcb6ffbacd1f): the same `•••` per row.
- [Slack – Workspaces](https://mobbin.com/screens/12d6118d-14e6-462e-963b-2596b2dafc55): `•••` on a workspace
  row holds the destructive "Sign Out", and "Add a workspace" sits at the end of the list.
- [Linear – Workspaces sheet](https://mobbin.com/screens/2c26458a-0755-4391-8832-51fc9048762e) and
  [Notion – Accounts sheet](https://mobbin.com/screens/fd81a99c-88ed-4274-a3cd-dfb4c04ad275): "Add …" as the last row.

### 2. One primary action on the Hub

Before: two amber buttons (the hero's "進入 Cajex 工作區" and the header `+`) plus "＋ 新增" and a refresh button.
After: one amber button under the list ("開啟 <host>", or "重新連線" when not connected). Refresh is pull-to-refresh,
and also "重新檢查" in the active row's menu.

- [ChatGPT – Codex home](https://mobbin.com/screens/2db4384c-4fd7-4b23-8612-251c6b59a99e): a title, then the
  connected Mac as one line with a green dot, and a single main action.
- Placing the button directly under the list is my own call. No reference shows that exact spot.

### 3. Status is a dot, not a sentence

Before: "使用中的 DAEMON SERVER" with an "已連線" badge, "已配對待命" pills, "已配對裝置：…", a full Tailscale card
with an "Encrypted" pill, "行動網路：監聽中" and "前景自動重連：已啟用".
After: a coloured dot on each server row. A word appears only when something is wrong ("重連中", "已中斷",
"無法連線", "未配對"). Tailscale is one line under the title ("● Tailscale 已連上 ›"). Tapping it opens a small
sheet with the node details and network path.

- ChatGPT – Codex home and ChatGPT – Remote control (above): connection state as a green dot next to the host.
- [Muse – Kit](https://mobbin.com/screens/4230fad0-4381-4225-b9f4-1dc43313829c): a single "Connected" line
  under the name instead of a details card.

### 4. Workspace header: project title switches the project; the server line switches the server

Before: a server chip, a refresh button, a `⌘K` capsule, and a project card with the branch, an open/closed
label and "切換專案 ▾".
After: the project name is the title, with a `▾`, and opens the project switcher. Under it, "● host ▾" opens the
server switcher. A single command button replaces `⌘K` and opens the command sheet. The sheet now has short labels,
no hint pills, and the destructive "停止 Daemon" in its own group. Refresh lives in the command sheet ("重新同步").

- [ClickUp – Home](https://mobbin.com/screens/d5d0b7a9-529d-4bd5-a307-6a7c7c42e086): the workspace name with a
  chevron is the header and opens the switcher.
- ChatGPT – Codex home (above): title, then a dot and host line under it.

### 5. Projects and the switchers share one row: tap to select, `•••` for the rest

Before: every project card had two or three buttons (switch, open/close, freeze), and the switcher sheet repeated
them, plus "凍結目前專案" and "Freeze All" buttons.
After: `ProjectRowView` is used in both the Projects tab and the project switcher. A checkmark marks the active
project, a snowflake marks a frozen one, and a closed project is dimmed and reads "已關閉". Open/close and
freeze/thaw are in `•••`. "全部凍結 / 全部解除凍結" moved to an `⋯` menu on the section header, and they stay in
the command sheet too. The server card in the Projects tab is now one row with switch, disconnect and stop in `•••`.
The server switcher marks the active server with a checkmark and ends with "新增主機" and "管理主機".

- [Cursor – Workspace sheet](https://mobbin.com/screens/25f7702a-586e-4bcd-9edd-7df120d7c391): a search field
  over one plain list of repos.
- [ElevenLabs – Select workspace](https://mobbin.com/screens/6e5b7a38-9fdf-410a-a075-04f2f423e98e): a checkmark
  on the active workspace and `•••` for its actions.
- [Perplexity – Projects](https://mobbin.com/screens/dcbfe8d1-8337-4f4e-b3f6-89ff772b440e): a project row's `•••`
  opens Manage, Unpin and a destructive Delete.
- Linear and Notion sheets (above): a checkmark on the active item.

## Copy that was cut or shortened

- Section headers in capitals ("使用中的 DAEMON SERVER", "其他已儲存的 DAEMON SERVERS (n)", "嵌入式 TAILSCALE 節點",
  "DAEMON SERVER 資訊與控制") → "主機" and "專案".
- Empty-state paragraphs → one short line ("掃描 Cajex 顯示的 QR 碼。", "在主機執行 cajex project add <folder>").
- The stop-Daemon confirmation went from a title, a long explanation and "繼續進行最終確認" to
  "停止遠端 Daemon？（1/2）", one sentence, then "立即停止 Daemon？（2/2）" with the host name. Both steps remain.
- The workspace connection banner is one line ("重新連線中…", "已中斷連線", "無法連線" with the reason) instead of
  a title and a subtitle.

## What did not change

- Every action is still reachable: open/switch server, set active without opening, disconnect, recheck, unpair,
  stop the Daemon (still two confirmations), add a server by QR or code, Tailscale sign-in, open/close/freeze/thaw
  a project, freeze/thaw all, switch project, start an agent, go to Review, resync, return to the hub.
- No ViewModel, UseCase or Domain API changed. Theme tokens are unchanged. `CajexListGroup`, `CajexRowDivider`
  and `CajexOverflowLabel` are new, additive components in `Theme/`.
