<!-- LANGUAGE-LINKS:START -->
[English](../CLI.md) · [한국어](../ko/CLI.md) · [日本語](../ja/CLI.md) · [简体中文](../zh-Hans/CLI.md) · [繁體中文](CLI.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami-command-line-reference"></a>
# Tatami 命令列參考

`tatami` 指令用來控制執行中的 Tatami。請先開啟 App。關閉設定視窗後，Tatami 仍會在選單列執行。

<a id="install"></a>
## 安裝

前往**設定 → 一般 → 命令列 → 安裝**，在 `/usr/local/bin/tatami` 建立符號連結。安裝或移除連結時，macOS 會要求輸入管理者密碼。在原本的位置更新 App 時，CLI 也會更新。移動 App 或更改名稱後，請重新安裝連結。

同時檢查執行檔與執行中的 App：

```sh
tatami --version     # bundled CLI version, no app connection required
tatami version       # version reported by the running Tatami app
```

用自己的工作空間試試[示範腳本](https://tatami.pangmo5.dev/zh-Hant/#demo-cli)。執行第一個指令查看列表，用其中的工作空間名稱取代 `Design` 和 `Notes`。最後一個指令會把第二個工作空間借到第一個工作空間旁邊。

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

如果 Tatami 詢問位置，按方向鍵或 H、J、K、L 選擇。執行 `tatami workspace dismiss-borrow`，歸還游標所在顯示器上借用的工作空間。

<a id="command-overview"></a>
## 指令概覽

```text
tatami version [--json]

tatami profile list [--json]
tatami profile activate <profile> [--json]
tatami profile rename <profile> <new-name> [--json]
tatami profile duplicate <profile> [--name <name>] [--json]

tatami workspace list [--profile <profile>] [--json]
tatami workspace apps <workspace> [--profile <profile>] [--json]
tatami workspace activate <workspace> [--profile <profile>] [--json]
tatami workspace rename <workspace> <new-name> [--profile <profile>] [--json]
tatami workspace duplicate <workspace> [--profile <profile>] [--name <name>] [--json]
tatami workspace next [--json]
tatami workspace previous [--json]
tatami workspace recent [--json]
tatami workspace move-app <direction> [--json]
tatami workspace assign-app to <workspace> [--profile <profile>] [--json]
tatami workspace assign-app next [--json]
tatami workspace assign-app previous [--json]
tatami workspace assign-app recent [--json]
tatami workspace borrow from <workspace> [--json]
tatami workspace borrow next [--json]
tatami workspace borrow previous [--json]
tatami workspace borrow recent [--json]
tatami workspace dismiss-borrow [--json]

tatami window focus <direction> [--json]
tatami window cycle <direction> [--json]
tatami window resize <direction> [--json]
tatami window swap <direction> [--json]
tatami window toggle-fullscreen [--json]
tatami window toggle-floating [--json]
tatami window toggle-shared-floating [--json]
tatami display focus <direction> [--json]

tatami layout toggle-orientation [--json]
tatami layout balance [--json]
tatami layout reset [--json]
tatami layout toggle-tiling [--json]

tatami app toggle-workspace [--json]
tatami app toggle-shared [--json]

tatami hook list [--json]
```

執行 `tatami help` 或 `tatami help <command>`，查看目前版本支援的指令。在指令末尾加上 `--help` 即可查看用法。

<a id="select-profiles-and-workspaces"></a>
## 選擇設定組合與工作空間

`<profile>` 和 `<workspace>` 都可以填入名稱或 UUID。未指定 `--profile` 時，Tatami 會在目前的設定組合中依名稱尋找工作空間。每個工作空間都有唯一的 UUID，因此不用加上 `--profile` 就能指定其他設定組合的工作空間。只有 `workspace borrow from` 指令要求工作空間屬於目前的設定組合，必要時請先切換設定組合。

搜尋範圍內名稱重複時，不進行變更，回報失敗並列出所有候選 UUID。請用其中一個 UUID 重試。

舊指令保留為別名，既有的指令稿可以繼續使用。最上層的說明只會列出依功能分類的新指令。

- `tatami list-workspaces` 等同於對作用中設定組合執行 `tatami workspace list`。
- `tatami list-apps <workspace>` 等同於對作用中設定組合執行 `tatami workspace apps <workspace>`。
- `tatami activate <workspace>` 等同於對作用中設定組合執行 `tatami workspace activate <workspace>`。

重新命名與複製以交易方式更新 `config.toml`。複製會先拷貝儲存的排列，再發布新設定；排列拷貝失敗時設定保持不變。

CLI 複製整個項目，不開啟選擇面板。`workspace duplicate` 的副本位於同一組合，因此清空新工作空間按鍵與明確的啟用、指派、借用快速鍵。`profile duplicate` 清空新組合的切換快速鍵與自動啟用規則，但保留工作空間快速鍵，因為它們依組合隔離。要選擇個別工作空間、App、設定或排列，請在 App 中複製。

<a id="run-dispatcher-commands-by-domain"></a>

<a id="which-commands-wait-for-a-result"></a>
## 哪些指令會等到操作完成？

依操作對象選擇指令。`profile`、`workspace`、`window`、`display`、`layout` 和 `app` 指令可執行與 Tatami 快速鍵及觸控板手勢相同的操作。

`profile activate` 和 `workspace activate` 會等到切換完成。成功時傳回 `completed`，失敗時顯示錯誤。暫存區只能透過借用開啟，請使用 `workspace borrow from <workspace>`。

大多數視窗和佈局指令會在 Tatami 接受要求後立即傳回 `accepted`。視窗可能仍留在原位。例如左側沒有視窗時，執行 `window focus left` 也不會移動焦點。

切換開關的指令逾時或中斷後，請先檢查目前狀態再決定是否重試。執行兩次可能會取消第一次的變更。

<a id="profiles-and-workspaces"></a>
### 設定組合與工作空間

|指令|行為|
| --- | --- |
|`profile activate <profile>`|切換設定組合並等待完成。|
|`workspace activate <workspace> [--profile …]`|啟用工作空間，必要時啟用所屬組合，再等待完成。|
|`workspace next` / `previous` / `recent`|依列表順序切換至下一個或上一個工作空間，或回到剛剛使用的工作空間。|
|`workspace move-app next` / `previous`|將目前的 App 移至下一個或上一個工作空間並切換過去。這個 App 會從目前設定組合的其他工作空間移除。|
|`workspace assign-app to <workspace> [--profile …]`|將目前的 App 也加入指定的工作空間並切換過去。必要時會先切換設定組合。原有的工作空間仍保留這個 App。|
|`workspace assign-app next` / `previous` / `recent`|將目前的 App 也加入下一個、上一個或最近使用的工作空間並切換過去。原本的指派維持不變。|
|`workspace borrow from <workspace>`|借用目前設定組合的工作空間。若已固定位置，會直接開啟。否則 Tatami 會詢問要放在哪一側。|
|`workspace borrow next` / `previous` / `recent`|借用下一個、上一個或最近使用的工作空間。|
|`workspace dismiss-borrow`|歸還游標所在螢幕上借用的工作空間。|

預設情況下，儲存 App 指派或佈局變更的指令會顯示確認視窗。確認後才會變更設定，結果會顯示在原處。可在「設定 → 一般」中逐項調整。勾選「不再詢問」並確認後，只會略過該項操作的確認。取消後仍會繼續詢問。

<a id="windows-and-displays"></a>
### 視窗與顯示器

|指令|行為|
| --- | --- |
|`window focus left` / `right` / `up` / `down`|聚焦相鄰並排視窗。|
|`window cycle next` / `previous`|在可見的 Tatami 工作空間內循環切換。|
|`window resize grow` / `shrink`|依一個步長調整聚焦的 BSP 分割。|
|`window swap left` / `right` / `up` / `down`|將目前的視窗與相鄰視窗對調。若指定方向沒有視窗，則調整分割方式，將視窗移到指定的一側。|
|`window toggle-fullscreen`|將目前的視窗放大到填滿工作空間。再執行一次即可恢復原本的排列。過程中會留在同一個 macOS 桌面。|
|`window toggle-floating`|在這個工作空間中切換目前 App 的置頂和並排狀態。若 App 尚未加入，Tatami 會將它加入此工作空間。取消置頂後仍會保留。|
|`window toggle-shared-floating`|切換 App 在各個工作空間中的置頂狀態。若目前的 App 尚未加入共用 App，Tatami 會將它加入。取消置頂後，App 仍會共用，視窗改為並排。|
|`display focus next` / `previous`|聚焦相鄰顯示器的工作空間。|

CLI 與手勢視窗循環立即執行。按住輔助鍵的切換工作階段僅用於實際全域快速鍵。

<a id="layout-and-tiling"></a>
### 排列與並排

|指令|行為|
| --- | --- |
|`layout toggle-orientation`|切換聚焦分割的方向。|
|`layout balance`|保留分割方向、並排順序和堆疊關係，平均分配列高與欄寬。此指令不受自動平衡設定影響。|
|`layout reset`|依目前的區塊順序，按照 `splitType` 重新分割空間。已堆疊的視窗仍會放在一起。|
|`layout toggle-tiling`|暫停或繼續所有顯示器的自動並排。仍可切換工作空間。|

如果指令稿原本在關閉自動平衡時使用 `tatami layout balance` 重建佈局，請將這一步改為 `tatami layout reset`。這兩個指令都會套用到焦點所在的並排視窗所屬的工作空間，包含借用的工作空間。如果焦點視窗未參與並排，佈局就會維持不變。

<a id="focused-app"></a>
### 聚焦的 App

|指令|行為|
| --- | --- |
|`app toggle-workspace`|如果目前的 App 已在這個工作空間，就將它移除。否則，將它從目前設定組合的其他工作空間移到這裡，並排顯示其視窗。|
|`app toggle-shared`|把聚焦 App 以並排模式加入共用 App，已共用則移除。|

<a id="hooks"></a>
### Hook

`tatami hook list` 列出所有設定的 Hook，包含停用與無效項。可在**設定 → Hook**中管理，或直接編輯 `config.toml` 中的 `[[hooks]]`。手動變更仍受支援並即時生效。

支援 `tatamiLaunched`、`profileChanged`、`workspaceActivated`、`hud` 四種事件。每次啟動 Tatami，選定目前的設定組合後會觸發一次 `tatamiLaunched`。事件資料包含該設定組合，省略 `previousProfile`、`workspace`、`display` 和 `hud`。這與啟動時的 `profileChanged` 是兩個獨立的事件，可以個別訂閱，也能同時訂閱。透過 `hud` 事件，還能把螢幕上的簡短提示傳給 SketchyBar 等工具。

編輯器分別儲存執行檔和各參數，直接對應 `command[0]` 與其餘 argv。Tatami 不串接 shell 指令，不依空白拆分、不解讀引號或展開變數。需要 shell 語法時，明確選擇 `/bin/zsh`，分別傳入 `-lc` 與指令稿。fish 使用 `which fish` 回傳的路徑，再分別傳入 `-c` 和指令文字。例如 `command ls` 略過使用者定義的 `ls` 函式。Hook 事件透過標準輸入傳送，讀取 stdin 的指令會收到該 JSON。

完整事件、標準輸入、環境、工作目錄與逾時約定見[設定參考](https://tatami.pangmo5.dev/zh-Hant/configuration.html#hooks)。

<a id="json-output-and-exit-status"></a>
## JSON 輸出與結束狀態

請將 `--json` 放在指令末端，例如 `tatami profile list --json`。像 `tatami --json profile list` 這樣放在子指令前會發生錯誤。

範例：

```sh
tatami profile list --json
tatami workspace apps "Coding" --profile "Dual" --json
tatami window focus left --json
```

指令成功後，JSON 會寫入標準輸出。以下是接受操作要求後傳回的範例。

```json
{
  "command": "window.focus.left",
  "title": "Focus left",
  "status": "accepted"
}
```

腳本請使用 `command` 和 `status`。`title` 供顯示使用，會隨執行中的 App 語言而改變。查詢或變更設定組合、工作空間、App 或 Hook 時，會傳回識別碼和相關資訊組成的物件。

參數解析後，失敗會向標準錯誤寫入 `{"error":"…"}` 並以非零代碼結束。ArgumentParser 的用法與說明仍為一般文字。要求 `--json` 時，新 CLI 會拒絕舊 App 回傳的一般輸出，不會靜默當成機器可讀資料。

<a id="socket-and-development-isolation"></a>
## Socket 與開發環境隔離

預設情況下，App 和 CLI 共用目前使用者 macOS 暫存目錄中的 `tatami.socket`。若要獨立執行開發版 App 和 CLI，請為兩者的 `TATAMI_SOCKET_PATH` 設定相同的絕對路徑。

```sh
socket="${TMPDIR%/}/tatami-example.socket"
TATAMI_SOCKET_PATH="$socket" /path/to/Tatami.app/Contents/MacOS/Tatami &
TATAMI_SOCKET_PATH="$socket" /path/to/tatami workspace list
```

Socket 由 App 持有。App 未執行時，CLI 以非零代碼結束並提示確認 Tatami 是否正在執行。

<a id="scripting-examples"></a>
## 指令稿範例

使用 UUID 選擇，並用 `jq` 驗證 JSON 約定：

```sh
profile_id="$(tatami profile list --json | jq -r '.[] | select(.isActive).id')"
tatami workspace list --profile "$profile_id" --json \
  | jq -r '.[] | [.id, .name, .kind] | @tsv'
```

腳本繼續執行前，先確認 Tatami 已接受要求。

```sh
if ! result="$(tatami layout balance --json)"; then
  printf 'Tatami layout command failed\n' >&2
  exit 1
fi
printf '%s\n' "$result" | jq -e '.status == "accepted"' >/dev/null
```
