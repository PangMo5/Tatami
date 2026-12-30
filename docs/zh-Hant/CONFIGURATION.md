<!-- LANGUAGE-LINKS:START -->
[English](../CONFIGURATION.md) · [한국어](../ko/CONFIGURATION.md) · [日本語](../ja/CONFIGURATION.md) · [简体中文](../zh-Hans/CONFIGURATION.md) · [繁體中文](CONFIGURATION.md)
<!-- LANGUAGE-LINKS:END -->

<a id="configuration"></a>
# 設定指南

設定檔預設儲存在以下位置。

```
~/.config/tatami/config.toml
```

若設定了 `$XDG_CONFIG_HOME`，Tatami 會使用 `$XDG_CONFIG_HOME/tatami/config.toml`。檔案會在第一次啟動時建立。App 內的變更會寫入這個檔案，用文字編輯器修改支援的選項時，不必重新啟動。

在「設定」→「一般」中打開「執行引導設定…」，選取「建立工作空間」。檢視目前的配置，或展開「取得 AI 工作區建議」。若要自行安排 App，初次設定時請展開「改為手動設定」，加入 App 後請選取「自訂工作區」。

選取 App 和符合工作習慣的標籤。你可以使用已安裝的 CLI、將提示詞貼到現有對話，或在支援的 Mac 上使用 Apple Intelligence。先確認建議再套用。使用實際視窗練習需要你的同意和輔助使用權限，練習期間的更動會立即儲存。

Tatami 不會為了產生提示詞而擷取視窗標題或螢幕截圖。CLI 可能將提示詞傳送給服務供應商。若想先確認內容，可以複製提示詞，閱讀後再貼到對話中。

外部寫入者必須參與 `NSFileCoordinator`，或先寫暫存檔，再不可分割地取代 `config.toml`。Tatami 會偵測並拒絕與自身設定交易競爭的取代。不支援跨重新命名持有作用中文件描述符繼續寫入，例如先開啟 `config.toml`，其他程序取代路徑後仍截斷或寫入該描述符；POSIX rename 無法重新導向已開啟的描述符。採用暫存檔與不可分割取代的編輯器符合約定。

檔案分成四個部分。

- **`[settings.*]`：** 下文說明的全域偏好
- `[[sharedApps]]` 包含在所有工作空間使用的共用 App。每個 App 都能選擇並排、置頂或維持原狀。
- **`[[profiles]]`：** 工作空間及其 App 指派
- **`[[hooks]]`：** 由生命週期與操作回饋事件觸發的程式

<a id="search-settings"></a>
## 搜尋設定

在設定中按 Command-F，或使用搜尋欄。可比對目前介面語言、英文設定名稱、說明、已設定的快速鍵符號，以及 FFM、MFF 等別名。多個詞必須全部符合相同設定項目。選取結果會開啟對應分類、捲動至控制項並醒目顯示。清空搜尋欄或在欄內按 Escape，即可返回分類列表。

搜尋範圍是設定控制項和區段名稱，不包含工作空間名稱、App 指派、Hook 內容或任意設定值。

<a id="shortcut-syntax"></a>
## 快速鍵語法

快速鍵使用 skhd 風格字串：零個或多個輔助鍵以 `+` 連接，後接 ` - ` 與按鍵。

```
ctrl + alt - h
alt + shift - tab
ctrl + alt + shift + cmd - z
```

輔助鍵：`ctrl`、`alt`（option）、`shift`、`cmd`。按鍵可為字母、數字、`tab`、`return`、方向鍵（`left`/`right`/`up`/`down`）、標點等。

<a id="settingsgeneral"></a>
## `[settings.general]`

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`launchAtLogin`|bool|`false`|將 Tatami 註冊為登入項目，登入時啟動。|
|`updateChannel`|string|`"stable"`|選擇 `"stable"` 只接收穩定版，選擇 `"nightly"` 同時接收公開預覽版。未設定或值無效時使用 `"stable"`。|
|`checkForUpdatesAutomatically`|bool|`true`|定期檢查所選管道的更新。|
|`checkInterval`|string|`"daily"`|背景更新檢查頻率：`hourly`、`daily` 或 `weekly`。|
|`debugLogging`|bool|`false`|向 `~/.config/tatami/tatami.log` 附加診斷事件，首次啟用時清空原內容。|

<a id="update-channels"></a>
### 更新管道

在**設定 → 一般 → 更新**中選擇**穩定版**或**每夜版**。從每夜版磁碟映像檔安裝 App 不會變更管道設定。切換回**穩定版**後，你就不會再收到每夜版更新，並會繼續使用目前的版本，直到較新的穩定版推出。

發布系統每天檢查一次 `main` 分支。只有當 App 與最新穩定版及上次成功發布的每夜版都有差異時，才會發布新的每夜版。只有文件變更時不會發布。

更新管道與檢查頻率可分別設定。即使關閉自動檢查，你仍可隨時選擇**檢查更新…**。

<a id="settingsconfirmations"></a>
## `[settings.confirmations]`

可分別設定各項操作的確認，預設全部開啟。選取「不再詢問」並確認後，只會關閉對應操作的確認。取消不會變更偏好。舊的全域確認設定會移轉到這些選項，明確設定的單項值優先。

|鍵|預設值|操作|
| --- | --- | --- |
|`addWorkspaceApp`|`true`|將 App 指派到工作空間|
|`moveWorkspaceApp`|`true`|在工作空間之間移動 App|
|`removeWorkspaceApp`|`true`|從工作空間移除 App|
|`floatWorkspaceApp`|`true`|將工作空間 App 置頂|
|`tileWorkspaceApp`|`true`|並排工作空間 App|
|`unmanageWorkspaceApp`|`true`|維持工作空間 App 原狀|
|`addSharedApp`|`true`|加入共用 App|
|`removeSharedApp`|`true`|移除共用 App|
|`floatSharedApp`|`true`|將共用 App 置頂|
|`tileSharedApp`|`true`|並排共用 App|
|`unmanageSharedApp`|`true`|維持共用 App 原狀|
|`deleteWorkspace`|`true`|刪除工作空間|
|`deleteProfile`|`true`|刪除設定組合|
|`deleteWorkspaceChain`|`true`|刪除工作空間鏈|
|`deleteHook`|`true`|刪除 Hook|
|`removeOverlayException`|`true`|移除視窗顯示例外|
|`copyWorkspace`|`true`|複製工作空間設定|
|`copyProfile`|`true`|複製設定組合設定|
|`resetSetup`|`true`|重新開始引導設定|
|`reloadSetup`|`true`|重新載入引導設定草稿|
|`applySetup`|`true`|套用引導設定草稿|
|`applySetupRecommendation`|`true`|套用設定建議|
|`deleteSetupWorkspace`|`true`|從設定草稿刪除工作空間|
|`deleteSetupProfile`|`true`|從設定草稿刪除設定組合|
|`uninstallCLI`|`true`|解除安裝命令列工具|

<a id="settingsvisibility"></a>
## `[settings.visibility]`

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`overlayAwareApps`|string[]|`[]`|擁有持續高層控制項的 App 套件 ID。註冊程序在非零 WindowServer 層有可見最上層 AX 視窗時，Tatami 保持程序可見，但把一般視窗排除在焦點、循環切換、排列、拖移與成員操作之外；它們仍可能出現在 Mission Control。|

這是明確的逐 App 例外，不是所有浮動視窗的通用規則。沒有符合的高層最上層視窗時，App 恢復一般隱藏；每次工作空間或借用顯示交易都會重新評估。

```toml
[settings.visibility]
overlayAwareApps = ["notion.id"]
```

症狀、App 範例與設定操作流程見[疑難排解](https://github.com/PangMo5/Tatami/blob/main/docs/zh-Hant/TROUBLESHOOTING.md#a-floating-control-disappears-or-brings-its-app-back)。

<a id="settingsmenubar"></a>
## `[settings.menuBar]`

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`showWorkspaceIcon`|bool|`true`|在選單列顯示作用中工作空間圖像。|
|`showWorkspaceName`|bool|`true`|在選單列顯示作用中工作空間名稱。|
|`showProfileIcon`|bool|`true`|有多個設定組合時顯示目前的設定組合圖像。|
|`showProfileName`|bool|`false`|有多個設定組合時顯示目前的設定組合名稱。|

<a id="settingshud"></a>
## `[settings.hud]`

用來確認操作的簡短回饋。為相容保留歷史表名 `hud`，App 中稱為**操作回饋**。`enabled` 是總開關，其餘鍵選擇哪些操作顯示回饋。

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`enabled`|bool|`true`|所有操作回饋的總開關。|
|`workspaceSwitch`|bool|`true`|切換時顯示工作空間名稱。|
|`windowCycle`|bool|`true`|按住視窗切換輔助鍵顯示精簡清單。用快速鍵或方向鍵繼續，Return、放開輔助鍵或點按確認，Escape 取消。輕按不顯示清單。|
|`profileSwitch`|bool|`true`|手動或自動切換組合時顯示名稱。|
|`floating`|bool|`true`|工作空間的 App 或共用 App 的置頂狀態變更時顯示提示。為了與舊版相容，沿用原本的鍵名。|
|`appMembership`|bool|`true`|App 加入或移出工作空間、共用 App 時顯示回饋。|
|`tilingPaused`|bool|`true`|已暫停／繼續並排。|
|`fullscreen`|bool|`true`|進入或離開工作空間全螢幕放大。|
|`borrow`|bool|`true`|顯示借用、歸還及方向選擇提示。|
|`layout`|bool|`true`|顯示平衡和重設佈局的操作回饋。|
|`position`|string|`"top"`|簡短操作回饋的位置：`topLeading`、`top`、`topTrailing`、`leading`、`center`、`trailing`、`bottomLeading`、`bottom` 或 `bottomTrailing`。互動式 App 視窗清單獨立維持置中。|
|`size`|string|`"default"`|簡短操作回饋的整體大小：`small`、`default` 或 `large`。互動式 App 視窗清單維持固定大小。|
|`durationMs`|int|`900`|進入和離開動畫之間完全可見的時間，單位毫秒。帶後續提示時顯示兩倍時間。|

<a id="settingslayout"></a>
## `[settings.layout]`

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`gapInner`|int|`8`|相鄰並排視窗之間的像素間距。|
|`gapOuter`|int|`8`|並排區域與螢幕邊緣之間的像素間距。|
|`autoBalance`|string|`"none"`|選擇加入或移除視窗時要自動平衡的方向。可選關閉（`none`）、列（`horizontal`）、欄（`vertical`）或兩個方向（`both`）。還原的視窗會保留已儲存的比例。舊值 `true` 和 `false` 分別對應 `both` 和 `none`。|
|`splitType`|string|`"auto"`|加入視窗和重設佈局時的分割方向。`auto` 依可用空間的長寬比決定方向，`horizontal` 上下分列，`vertical` 左右分欄。|
|`windowPlacement`|string|`"second"`|新分割中放置新視窗的一側：`first`（上、左）或 `second`（下、右）。|
|`adaptToAppMinimumSizes`|bool|`false`|當 App 無法縮小到並排區域大小時，在目前工作階段中自動調整分割比例。偵測到的最小大小僅保留在記憶體中，不會寫入 `config.toml`。|
|`appMinimumSizes`|table[]|`[]`|並排與借用配置所遵循的個別 App 最小視窗大小設定（`[[settings.layout.appMinimumSizes]]`）。每個項目包含 `bundleIdentifier` 以及選用的 `minWidth` 和 `minHeight`（單位為點）。|

```toml
[[settings.layout.appMinimumSizes]]
bundleIdentifier = "com.tinyspeck.slackmacgap"
minWidth = 760
```

<a id="balance-and-reset-layout"></a>
### 平衡和重設佈局

**平衡**會保留目前的分割結構，平均分配列高與欄寬。堆疊的視窗算作一個區塊，全螢幕放大的視窗不參與平衡。三個視窗橫向並排時，寬度相同。如果左欄有上下兩個視窗，右欄有一個視窗，兩欄各占一半寬度，左欄的兩個視窗平均分配高度。視窗間距和最小尺寸仍會生效。

**重設佈局**會依目前的並排順序重新分割空間。有兩個以上的區塊時，第一個區塊占一半可用空間，接著依序將剩餘空間對半分，最後一個區塊填滿餘下的空間。每次分割的方向由 `splitType` 決定。兩個指令都會保留視窗堆疊關係，也都不受 `autoBalance` 設定影響。

<a id="window-and-layout-restoration"></a>
### 視窗與配置回復

即使開啟自動平衡，重新進入工作空間或還原已儲存的視窗時，也會保留手動調整的比例。新增視窗時仍會套用自動平衡。

借用也使用同一份已儲存配置。Tatami 會先載入配置，再接受可能將其覆寫為預設配置的視窗通知。因此重新啟動後借用工作空間時，仍能保留分割方向、比例和全螢幕放大狀態。

Tatami 會分別記住每個工作空間的分割方向、比例和全螢幕狀態。視窗關閉或陸續開啟時，現有視窗會填滿可用空間，同時保留缺少視窗的位置。重新開啟的視窗可以回到這些位置。手動調整大小、重新排列或切換全螢幕等配置操作，會依目前的視窗重新儲存配置。

由 macOS 和各個 App 決定重新開啟哪些視窗。Tatami 會將記住的配置套用至這些視窗，不會自行重新開啟文件。以下 macOS 設定分別控制不同情況：

- **系統設定 → 桌面與 Dock**中的**結束應用程式時關閉視窗**：關閉此選項後，支援此功能的 App 可以在下次啟動時重新開啟視窗。開啟時，App 可能改為開啟新視窗。
- 登出、重新啟動或關機對話框中的**再次登入時重新打開視窗**：勾選後，macOS 會在下次登入時重新開啟 App 和視窗。啟用 Tatami 的**登入時啟動**，或在登入後開啟 Tatami，即可套用配置。

Tatami 依 App 和視窗順序比對配置位置，而非文件名稱。如果 App 改變重新建立視窗的順序，其他文件可能佔用原先儲存的位置。新視窗也可以使用舊位置。工作空間的**自動開啟**設定用於啟動 App，與 macOS 的文件回復各自獨立。

<a id="settingsfocus"></a>
## `[settings.focus]`

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`mouseFollowsFocus`|bool|`false`|移動焦點、切換 App、視窗或工作空間、關閉目前視窗、互換視窗位置、變更分割方向或切換全螢幕放大時，游標會移到取得焦點的視窗。置頂和維持原狀的視窗以實際位置為準。從 Dock 或 Spotlight 啟用 App 時，游標會跟隨 macOS 移到最前方的視窗。按一下、拖移（包括互換、分割和回到原位）、放大、縮小、平衡和重設佈局時，游標會留在原處。|
|`mouseHidesOnFocus`|bool|`false`|切換工作空間時隱藏游標，直到滑鼠移動。|
|`focusFollowsMouse`|bool|`false`|游標移動時聚焦其下方視窗。|
|`refocusOnClose`|bool|`true`|聚焦視窗關閉且 App 已無視窗時，依最近使用順序，把焦點移到工作空間中剩下的視窗。|
|`focusFollowsMouseIgnoreFullscreen`|bool|`true`|在同一顯示器內，不聚焦全螢幕或最大化視窗。移到其他顯示器時，焦點仍會跟隨。|
|`focusFollowsMouseDisableHotkey`|string|`"Alt"`|暫時停止焦點跟隨游標的輔助鍵：`None`、`Alt`、`Cmd`、`Ctrl`、`Shift`。|

FFM 和 MFF 可跨顯示器運作，無需移動工作空間。開啟 `focusFollowsMouseIgnoreFullscreen` 後，僅排除同一顯示器內的全螢幕或最大化視窗。將游標移到其他顯示器時，仍會聚焦該視窗。即使輔助使用位置尚未就緒，MFF 也會使用螢幕上的實際視窗位置。視窗已消失或不再是目前目標時，不會移動游標。

<a id="settingsswitching"></a>
## `[settings.switching]`

Tatami **在每台顯示器上管理一個一般 macOS 桌面**。工作空間在該桌面內切換 App 與配置。你仍可使用其他 macOS 桌面與全螢幕。直接呼叫 Tatami 工作空間時，目標顯示器會切回受管理的桌面。

Tatami 啟動後會顯示在選單列中。從選單選擇「設定」即可開啟主視窗。

每台顯示器使用 Tatami 在這次執行期間首次成功確認的一般 macOS 桌面。切換到其他桌面或 macOS 全螢幕時，會保留配置，並只暫停該顯示器的管理。直接選擇工作空間時，會先將目標顯示器切回受管理的桌面，再啟用工作空間。該顯示器其他一般桌面上的目標 App 與共用 App 視窗也會移到受管理的桌面，包括離開全螢幕後返回其他桌面的視窗。設為在所有桌面顯示的視窗會維持該設定。該顯示器上屬於目標工作空間或共用 App 的全螢幕視窗會離開全螢幕；無關 App 與其他顯示器的全螢幕狀態會維持不變。App 焦點觸發的自動切換與背景還原不會切回桌面或離開全螢幕。如果 Tatami 在顯示器全螢幕時啟動，首次直接選擇工作空間時會使用該顯示器的第一個一般桌面。桌面導覽需要已設定的 macOS 桌面切換快速鍵；使用後會還原快速鍵原本的啟用狀態。準備失敗時，會停止切換工作空間並回報失敗。受管理的桌面被刪除後，會在確認有效狀態後採用目前仍存在的一般桌面。無法確認空間狀態時，會保留配置與桌面對應關係。重新啟動 App 後會重新選擇桌面。

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`loop`|bool|`true`|從最後一個工作空間繼續切換至第一個，反之亦然。|
|`skipEmpty`|bool|`false`|前後切換時略過沒有執行中 App 的工作空間。|
|`followAppFocus`|bool|`true`|啟用 App 時，切換到該 App 所屬的工作空間。每台顯示器使用獨立的 macOS 空間時，未固定顯示器的工作空間會跟隨 App 接收鍵盤輸入的顯示器；直接使用工作空間快速鍵時，仍使用游標所在的顯示器。|
|`cycleAcrossDisplays`|bool|`false`|在所有顯示器間切換前後工作空間，而非僅游標所在螢幕。鍵名為相容而保留。|
|`recentAcrossDisplays`|bool|`true`|所有顯示器共用最近工作空間記錄。目標已在其他顯示器可見時，直接在那裡聚焦，不移動它。設為 `false` 使用嚴格的逐顯示器記錄。|
|`switchToRecentWhenEmpty`|bool|`false`|作用中工作空間最後一個視窗關閉，且沒有並排視窗或該工作空間專屬置頂視窗時，切換到最近工作空間。共用 App 不計入，因為它們加入所有工作空間。|
|`cycleSameAppWindows`|bool|`false`|前後視窗切換粒度。預設 `false` 依 App 切換並還原該 App 最近視窗；`true` 走訪每個視窗，包含同一 App 的多個視窗。作用中工作空間的並排、置頂和維持原狀視窗參與；借用時兩側並排區域組成同一順序。鍵名為相容保留。|
|`includeSharedAppsInWindowSwitcher`|bool|`true`|在 App 視窗切換器中包含共用 App。借用時，非並排共用視窗與兩側並排區域一起參與；`false` 在所有情境中排除共用 App。|
|`toggleBorrowOnRepeat`|bool|`true`|再次借用已在旁邊的工作空間會歸還並還原主工作空間；`false` 則移動借來的工作空間。|
|`bringScratchpadToPointerDisplay`|bool|`true`|將在其他顯示器借用的暫存區帶到游標所在顯示器，並還原原工作空間的配置。關閉後會保留目前位置，並提示它開在哪個顯示器。|
|`borrowDefaultEdge`|string?|_（未設定）_|預設借用停靠位置：`top`、`bottom`、`left`、`right`。未設定時等待 h/j/k/l 或方向鍵；工作空間的 `borrowEdge` 會覆寫此值。|
|`borrowFraction`|double|`0.4`|借用區域沿分割軸佔螢幕的比例（0.1…0.9），工作空間的 `borrowFraction` 會覆寫此值。|

`bringScratchpadToPointerDisplay` 僅適用於已借用到其他顯示器的暫存區。它會移動現有區域，而不會建立副本。已在其他位置顯示的一般工作空間會留在原處，Tatami 會提示其位置。同一顯示器上的重複喚出仍由 `toggleBorrowOnRepeat` 決定：預設歸還，關閉後重新停靠並聚焦。目標顯示器上必須有目前主工作空間。

暫存區會自動開啟並排 App；置頂和維持原狀的 App 不會加入借用區域。工作空間啟用期間的呼叫會等待啟用結束，並保留呼叫時選取的顯示器。較新的選取會取代待處理的焦點操作；睡眠、鎖定畫面或 macOS 原生全螢幕期間，延遲結果不會移動焦點。

Tatami 執行期間，鍵盤視窗切換會為每個工作空間分別記住最近的焦點順序。短按並放開「下一個視窗」快速鍵，即可回到上次使用的 App 或視窗。按住修飾鍵可瀏覽清單，清單順序會維持不變，直到放開或取消。切換工作空間或重新排列視窗不會清除該空間的紀錄。視窗切換手勢仍依排列順序移動。

<a id="settingsgestures"></a>
## `[settings.gestures]`

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`enabled`|bool|`false`|辨識設定的三指與四指觸控式軌跡板滑動。|
|`threshold`|double|`0.3`|觸發操作所需的滑動距離，值越低越靈敏，保留兩位小數。|
|`threeFinger`|table|左 → `nextWorkspace`，右 → `previousWorkspace`|三指向 `left`、`right`、`up`、`down` 滑動的操作，缺少的方向為 `none`。|
|`fourFinger`|table|所有方向 → `none`|四指向 `left`、`right`、`up`、`down` 滑動的操作。|

每個方向儲存一個動作字串。App 的巢狀選單會自動寫入穩定 UUID，是設定組合與工作空間操作最方便的方式。

```toml
[settings.gestures]
enabled = true
threshold = 0.3

[settings.gestures.threeFinger]
left = "nextWorkspace"
right = "previousWorkspace"
up = "toggleFullscreen"
down = "none"

[settings.gestures.fourFinger]
left = "focusPreviousDisplay"
right = "focusNextDisplay"
up = "activateProfile:00000000-0000-0000-0000-000000000001"
down = "activateWorkspace:00000000-0000-0000-0000-000000000010"
```

可用的固定動作字串：

- **工作空間：** `nextWorkspace`、`previousWorkspace`、`recentWorkspace`、`moveAppToNextWorkspace`、`moveAppToPreviousWorkspace`、`assignAppToRecentWorkspace`、`assignAppToNextWorkspace`、`assignAppToPreviousWorkspace`
- **焦點與顯示器：** `focusNextDisplay`、`focusPreviousDisplay`、`focusLeft`、`focusRight`、`focusUp`、`focusDown`
- **視窗切換：** `cycleNextWindow`、`cyclePreviousWindow`
- **排列：** `growWindow`、`shrinkWindow`、`swapLeft`、`swapRight`、`swapUp`、`swapDown`、`toggleOrientation`、`toggleFullscreen`、`balanceLayout`、`resetLayout`
- **App 與並排：** `toggleFloating`、`toggleSharedFloating`、`toggleTiling`、`toggleAppInWorkspace`、`toggleAppInSharedApps`。`floating` 保留為**置頂**的穩定設定識別碼。
- **借用：** `borrowRecentWorkspace`、`borrowNextWorkspace`、`borrowPreviousWorkspace`、`dismissBorrow`
- **未綁定：** `none`

目標專用操作附加穩定識別碼：`activateWorkspace:<workspace UUID>`、`assignAppToWorkspace:<workspace UUID>`、`borrowWorkspace:<workspace UUID>` 或 `activateProfile:<profile UUID>`。借用指定工作空間要求其組合處於作用中；啟用或指派工作空間則可以先切換到所屬組合。

舊設定 `fingerCount = 3` 或 `4` 會自動移轉：該手指數量的左右保留原有前後工作空間行為，其他方向及手指數量維持未綁定。

<a id="settingsmarker"></a>
## `[settings.marker]`

視窗角落的標記代表視窗目前的狀態。雙人圖示代表共用 App。其他視窗遮住這個角落時，標記也會隱藏，直到這個角落再次露出。

更新時，與舊預設色相同的標記顏色會自動更新為 Catppuccin Mocha 配色，其他已儲存的顏色會保留。

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`fullscreenEnabled`|bool|`true`|在放大至填滿工作空間的視窗上顯示圓點。|
|`fullscreenColorHex`|string|`"#89B4FA"`|全螢幕圓點顏色（`#RRGGBB`）。|
|`stackEnabled`|bool|`true`|為堆疊群組中共用並排區塊的視窗顯示標記。|
|`stackColorHex`|string|`"#A6E3A1"`|全 App 堆疊顏色（`#RRGGBB`）。|
|`floatingEnabled`|bool|`true`|在設為「置頂」的視窗上顯示圓點。|
|`floatingColorHex`|string|`"#FAB387"`|置頂圓點顏色（`#RRGGBB`）。|
|`borrowEnabled`|bool|`true`|借用可見時，為每個借來的視窗顯示工作空間圖像。|
|`borrowColorHex`|string|`"#CBA6F7"`|借用標記顏色（`#RRGGBB`）。|
|`sharedEnabled`|bool|`true`|獨立顯示共用 App 標記。|
|`sharedColorHex`|string|`"#94E2D5"`|共用 App 標記顏色（`#RRGGBB`）。|
|`size`|double|`14`|圓點直徑，單位點。借用標記繪製得更大，確保符號清楚。|
|`corner`|string|`"bottomTrailing"`|圓點所在視窗角落：`topLeading`、`topTrailing`、`bottomLeading`、`bottomTrailing`。|
|`hideOnHover`|bool|`true`|游標停在標記上時，暫時隱藏標記。|

<a id="settingsshortcuts"></a>
## `[settings.shortcuts]`

多數值為 skhd 風格字串，省略鍵則不綁定。沒有 `config.toml` 的新設定會加入[建議預設值](#recommended-defaults)，所有快速鍵都可重新錄製或清除。例外是下方三個 `*Modifiers` 陣列，用於每個工作空間的**按鍵**模型。

<a id="workspace-keys-switch--assign--borrow"></a>
### 工作空間按鍵：切換、指派、借用

用 `keyEquivalent` 為每個工作空間指定一個按鍵。搭配不同的修飾鍵可切換工作空間、指派 App 或借用工作空間。[觀看三種操作](https://tatami.pangmo5.dev/zh-Hant/#demo-workspace-keys)。

|鍵|型別|預設值|操作|
| --- | --- | --- | --- |
|`keyEquivalentModifiers`|string[]|`["ctrl", "alt"]`|切換到這個工作空間。|
|`assignModifiers`|string[]|`["ctrl", "alt", "shift"]`|將目前的 App 也加入這個工作空間並切換過來，保留原本的指派。|
|`borrowModifiers`|string[]|`["ctrl", "alt", "cmd"]`|將這個工作空間借到目前的工作空間旁邊。|

輔助鍵代碼為 `ctrl`、`alt`、`shift`、`cmd`。空陣列停用該動作的按鍵組合，避免單獨按鍵攔截輸入。

若原有 TOML 檔案未指定修飾鍵列表，Tatami 會使用**預設值**欄中的組合。新設定則使用 `keyEquivalentModifiers = ["ctrl", "alt", "shift"]` 和 `assignModifiers = ["alt", "shift", "cmd"]`。請參閱[建議的快速鍵](#recommended-defaults)。

同樣三種輔助鍵也用於**最近、下一個、上一個**目標，各目標有自己的按鍵。

|鍵|型別|說明|
| --- | --- | --- |
|`recentWorkspaceKey`|string?|最近工作空間按鍵，與切換、指派或借用輔助鍵組合。|
|`nextWorkspaceKey`|string?|下一個工作空間按鍵。|
|`previousWorkspaceKey`|string?|上一個工作空間按鍵。|

若只想更改一個操作，請為該操作錄製快速鍵。個別快速鍵會優先於工作空間按鍵與修飾鍵的組合。

- 每個工作空間可指定 `activateShortcut`、`assignAppShortcut`、`borrowShortcut`，見下方工作空間部分。
- **每個導覽目標：** `switchTo{Recent,Next,Previous}Workspace`、`assign{Recent,Next,Previous}Workspace`、`borrow{Recent,Next,Previous}Workspace`，均使用 skhd 字串。

工作空間按鍵與明確的快速鍵只在所屬組合內生效，不同組合可重複使用。全域快速鍵仍與所有組合檢查衝突，拷貝與複製也會在儲存到目標組合前驗證所選變更。

若已設定 `settings.switching.borrowDefaultEdge` 或工作空間的 `borrowEdge`，借用時會直接在指定位置開啟。否則，請先放開修飾鍵，再按方向鍵或 H、J、K、L。這四個字母也能作為工作空間按鍵，只有在等待選擇位置時才表示方向。使用 `dismissBorrow` 歸還工作空間。

<a id="action-shortcuts"></a>
### 操作快速鍵

|鍵|操作|
| --- | --- |
|`focusLeft` / `focusRight` / `focusUp` / `focusDown`|聚焦指定方向的並排區域，在邊緣可跨入借用區域。|
|`swapLeft` / `swapRight` / `swapUp` / `swapDown`|沿指定方向交換聚焦區域。|
|`resizeGrow` / `resizeShrink`|依上層分割的左右或上下方向，擴大或縮小目前選取視窗的區域|
|`toggleOrientation`|切換目前並排視窗的可見分割方向。全螢幕視窗保留已儲存的位置；只有一個並排視窗時不會變更。|
|`toggleFullscreen`|把聚焦視窗放大到整個工作空間。|
|`balance`|保留目前的分割結構，平均分配列高與欄寬。|
|`resetLayout`|依目前的區塊順序，按照 `splitType` 重新分割空間。已堆疊的視窗仍會放在一起。|
|`cycleNextWindow` / `cyclePreviousWindow`|在可見的 Tatami 工作空間內切換 App 或視窗。排除 Command-Tab 中無關的執行中 App，也能跨越 Command-backtick 的單一 App 範圍。|
|`moveToNextWorkspace` / `moveToPreviousWorkspace`|把聚焦 App 移到前後工作空間並跟隨過去。|
|`dismissBorrow`|歸還借用工作空間，還原主工作空間佔滿螢幕。|
|`focusNextDisplay` / `focusPreviousDisplay`|聚焦前後顯示器的作用中工作空間，到邊緣後循環。|
|`toggleFloating`|讓聚焦 App 在目前工作空間置頂，需要時加入該工作空間。再次執行恢復並排。|
|`toggleSharedFloating`|讓目前 App 在所有工作空間置頂，必要時先加入共用 App。關閉後仍會共用，改為並排。使用 `toggleAppInSharedApps` 即可停止共用。|
|`toggleFocusedAppInActiveWorkspace`|已指派到目前工作空間的 App 會被移除。否則會從目前設定組合的其他工作空間移到這裡。|
|`toggleAppInSharedApps`|把聚焦 App 加入共用 App，在每個工作空間並排；已共用則移除。|
|`toggleSpaceActivated`|暫停或繼續所有顯示器的自動並排。仍可切換工作空間。|

<a id="recommended-defaults"></a>
### 建議預設值

新設定建議使用以下組合。視窗操作使用 `⌃⌥`，切換工作空間使用 `⌃⌥⇧`，指派 App 使用 `⌥⇧⌘`，借用工作空間使用 `⌃⌥⌘`。可在設定中更改或清除。

現有設定會保留平衡快速鍵，重設佈局的快速鍵則留空。若要使用建議的快速鍵，請在**設定 → 並排 → 移動與調整大小**中錄製 `⌃⌥R`，或在 `[settings.shortcuts]` 下加入 `resetLayout = "ctrl + alt - r"`。

|操作|快速鍵|
| --- | --- |
|向左、下、上、右聚焦|`⌃⌥H` · `⌃⌥J` · `⌃⌥K` · `⌃⌥L`|
|向左、下、上、右交換|`⌃⌥←` · `⌃⌥↓` · `⌃⌥↑` · `⌃⌥→`|
|放大、縮小|`⌃⌥=` · `⌃⌥-`|
|切換方向|`⌃⌥S`|
|切換全螢幕|`⌃⌥⏎`|
|平衡|`⌃⌥E`|
|重設佈局|`⌃⌥R`|
|切換到前後視窗|`⌥⇥` · `⌥⇧⇥`|
|切換置頂狀態|`⌥⌘⏎`|
|切換共用置頂狀態|`⌥⇧⌘⏎`|
|切換並排暫停|`⌃⌥⇧⌘Z`|
|切換 App 的工作空間歸屬|`⌃⌥/`|
|切換 App 的共用狀態|`⌃⌥⇧/`|
|把 App 移到前後工作空間|`⌃⌥⇧[` · `⌃⌥⇧]`|
|聚焦前後顯示器|`⌃⌥⇧←` · `⌃⌥⇧→`|
|歸還借用工作空間|`⌃⌥⌘/`|
|最近、下一個、上一個工作空間按鍵|`\` · `.` · `,`|

工作空間的**切換、指派、借用**將上面的輔助鍵與每個工作空間按鍵，以及最近、前後按鍵組合使用。

<a id="sharedapps"></a>
## `[[sharedApps]]`

這裡的 App 加入**每個**工作空間。`layout` 可為 `tiled`（預設，參與並排）、`floating`（**置頂**，透過鏡像在所有區域上方顯示）或 `unmanaged`（**維持原狀**，保留成員關係但不移動、並排或鏡像）。可選 `autoOpen`（bool，預設 `false`）在啟用工作空間且沒有螢幕內視窗時啟動或重開 App；`iconPath` 是自動寫入的管理用字串，不應手動設定。

```toml
[[sharedApps]]
bundleIdentifier = "com.apple.iphonesimulator"
name = "Simulator"
layout = "floating"      # untiled, always on top, available in every workspace

[[sharedApps]]
bundleIdentifier = "com.apple.Music"
name = "Music"
layout = "tiled"         # tiled into every workspace's layout (default)

[[sharedApps]]
bundleIdentifier = "com.colliderli.iina"
name = "IINA"
layout = "unmanaged"     # left alone as a member, but never tiled or mirrored
```

置頂不需要關閉 SIP。Tatami 用 ScreenCaptureKit 把視窗鏡像到置頂面板，需要**螢幕錄製**權限（設定 → 一般 → 權限）。App 本身取得焦點時隱藏鏡像並停止擷取。`unmanaged` 不操作實際視窗，不需該權限。

使用多台顯示器時，每個共用 App 的並排視窗都只屬於一台顯示器。Tatami 依照視窗與完整螢幕範圍的重疊面積選擇顯示器；面積相同時，保留原本的歸屬。調整顯示器排列或解析度後，若視窗留在所有螢幕之外，會將它歸到最近的已連接顯示器，讓並排配置能將它移回可用範圍。實際並排配置仍使用避開選單列與 Dock 的工作空間域。隱藏視窗的位置仍在已連接螢幕內時，不會只因為能讀取位置就將它加入為新的並排視窗。無法取得位置資訊時，保留原本的歸屬。

將共用 App 的並排視窗拖到其他顯示器，可將它插入該顯示器主要工作空間中某個視窗的上、下、左或右側。主要工作空間為空時，會成為第一個並排視窗。借用區塊不能作為目標。跨顯示器拖放不會交換位置；同一樹狀配置內拖到中央仍會交換。視窗關閉或該顯示器中斷連線前，會保留選擇的顯示器歸屬，App 還原舊位置也不會撤銷移動。

可在**工作空間 → 共用 App**中編輯並排、置頂或維持原狀。

在工作空間或**共用 App** 設定中建立**堆疊群組**，並選取一或多個 App。所選 App 目前與新開啟的並排視窗會在各顯示器的工作空間中共用一個並排區塊。移除群組只會分開自動合併的區塊。命名群組在群組清單、視窗標記與視窗切換中會採用相同色彩。

每個 App 在同一工作空間或共用 App 設定中只會屬於一個群組。展開**其他群組中的 App** 即可移動 App。變更會在儲存時套用。裝置端 Apple Intelligence 可用時，會根據選取的 App 名稱與套件資訊建議活動名稱。

開啟**將已指派的 App 疊在同一個區塊**後，工作空間中已指派的並排 App 會共用一個區塊。關閉即可回到自訂的群組。置頂與維持原狀的設定會繼續套用。

在同一工作空間內拖曳會移動整個堆疊區塊。將共用視窗拖曳到另一台顯示器時，只會移動選取的視窗。目標若已有相符群組，視窗會加入該群組。

工作空間的群組使用 `[[profiles.workspaces.stackGroups]]`，共用群組則在最上層使用 `[[sharedStackGroups]]`。若要將所有已指派的並排 App 疊在一起，請在工作空間中設定 `stackAllAssignedApps = true`。

```toml
[[sharedStackGroups]]
id = "67CF7EF3-9976-4CD9-B5E3-2A42C0ABB955"
name = "Reference"
bundleIdentifiers = ["com.apple.Music", "com.example.Reader"]
```


舊 `[[floatingApps]]` 設定在首次讀取時自動移轉，每項變為 `layout = "floating"` 的共用 App。1.4 之前的 `floating` bool 也會移轉：`true` → `floating`，否則為 `tiled`。

<a id="hooks"></a>
## `[[hooks]]`

Tatami 發布以下事件時，Hook 執行程式：

- `tatamiLaunched` 在啟動時選定設定組合後觸發，每個 Tatami 行程只會觸發一次。事件會傳送目前的設定組合，省略 `previousProfile`、`workspace` 和 `display`。同一個行程中稍後加入的 Hook 不會收到這個事件。
- `profileChanged`：作用中設定組合發生變化。啟動時不包含 `previousProfile`。
- `workspaceActivated`：工作空間啟用已在顯示器上發布可見狀態，失敗或逾時不會傳送。
- `hud`：已發布簡短操作回饋，包含傳送給 Tatami 的確切在地化標題、SF Symbol、可選副標題、持續時間、位置、大小和可選目標顯示器，供 SketchyBar 等外部介面顯示相同回饋。

啟動時的 `tatamiLaunched` 和 `profileChanged` 是兩個獨立的事件。可以只接收 Tatami 啟動或設定組合變更的事件，也能同時接收兩者。

在**設定 → Hook**中管理 Hook。執行檔、各參數、工作目錄、逾時和環境變數分別輸入，寫入下文相同的 `[[hooks]]` 項，因此直接編輯 `config.toml` 仍完整受支援並即時生效。

**執行測試**驗證目前編輯草稿，並用範例事件執行一次，不新增或更新 Hook，也不寫入 `config.toml`。要保留草稿，請另外選擇**儲存**。

```toml
[[hooks]]
id = "notify-context"
event = "workspaceActivated"
enabled = true
command = ["/Users/me/.config/tatami/hooks/notify-context", "--compact"]
timeoutMs = 5000
workingDirectory = "/Users/me"
environment = { MODE = "desktop" }
```

|鍵|型別|預設值|說明|
| --- | --- | --- | --- |
|`id`|string|_（必填）_|唯一診斷識別碼，使用 ASCII 字母、數字、`.`、`_` 或 `-`，最長 64 個字元。|
|`event`|string|_（必填）_|`tatamiLaunched`、`profileChanged`、`workspaceActivated` 或 `hud`。|
|`enabled`|bool|`true`|是否執行該 Hook。停用的 Hook 仍會顯示在 `tatami hook list` 中。|
|`command`|string[]|_（必填）_|執行檔後接參數，每個元素是一個 argv 值。|
|`timeoutMs`|int|`5000`|執行時間上限為 100 到 300000 毫秒。|
|`workingDirectory`|string?|Tatami 設定目錄|絕對路徑，或以 `~/` 開頭的路徑。|
|`environment`|table|`{}`|新增到 App 繼承環境中的值，下方 Tatami 情境值優先。|

Tatami 直接執行 `command`，不啟動 shell、不拆詞、不解讀引號或展開變數。編輯器中 `command[0]` 是執行檔，每個參數行對應一個 argv。需要 shell 時明確使用 `command = ["/bin/zsh", "-lc", "your pipeline"]`；fish 使用 `which fish` 回傳的路徑，依 `command = ["/opt/homebrew/bin/fish", "-c", "command ls"]` 分開參數。事件 JSON 透過 stdin 傳送。包含 `/` 的執行檔依路徑處理並展開開頭的 `~/`；單純名稱從 App 繼承的 `PATH` 尋找。Finder 啟動時，絕對執行路徑最可預期。

每個 Hook 透過 stdin 接收一個帶版本的 JSON，包含 `schemaVersion`、`event`、`occurredAt`、`profile`，以及適用時的 `previousProfile`、`workspace`、`display`、`hud`。`hud` 物件包含 `title`、`symbolIconName`、`subtitle`、可選的 `subtitleSymbolIconName`、`durationMs`、`position`、`size`。能識別螢幕時，HUD 事件攜帶解析後的 `display`；工作空間鏈依受影響顯示器分別傳送該螢幕的工作空間回饋。`durationMs` 是完全可見的停留時間，外部介面另加進入離開動畫。還會設定以下便利變數：

- `TATAMI_HOOK_ID`, `TATAMI_HOOK_EVENT`
- `TATAMI_PROFILE_ID`, `TATAMI_PROFILE_NAME`
- 工作空間事件包含 `TATAMI_WORKSPACE_ID`、`TATAMI_WORKSPACE_NAME`、`TATAMI_WORKSPACE_KIND`。
- 已知顯示器時包含 `TATAMI_DISPLAY_UUID`、`TATAMI_DISPLAY_NAME`。
- `hud` 事件包含 `TATAMI_HUD_TITLE`、`TATAMI_HUD_SYMBOL_ICON_NAME`、`TATAMI_HUD_SUBTITLE`、`TATAMI_HUD_SUBTITLE_SYMBOL_ICON_NAME`、`TATAMI_HUD_DURATION_MS`、`TATAMI_HUD_POSITION`、`TATAMI_HUD_SIZE`。可選值不存在時省略，不設為空字串。

例如 SketchyBar 橋接可訂閱 `event = "hud"`，將 `command` 指向把 `TATAMI_HUD_*` 變數轉送給自訂事件的小型指令稿。stdin 也提供 JSON，需要結構化可選欄位時不必解析環境變數約定。Hook 自身的失敗或復原回饋不會再次發布為 `hud`，以防失敗 Hook 遞迴啟動自己。

stdout 與 stderr 各限 64 KiB。非零結束、訊號、啟動錯誤、輸出過量或逾時會顯示在問題清單，並在啟用時寫入偵錯記錄，不回復或阻擋組合、工作空間變化。指令執行於獨立程序工作階段；逾時或結束時先要求正常終止，再強制結束剩餘後代，包含 shell 背景工作群組。Hook 不能自行脫離為新工作階段。同一 `id` 仍執行時，新事件獨立執行，只有最新呼叫更新目前問題；修改、停用或刪除會取消舊定義的執行並清除問題。

<a id="profiles-and-workspaces"></a>
## `[[profiles]]` 與工作空間

設定組合將多個工作空間歸為一組。切換設定組合時，Tatami 會重新排列各顯示器上的視窗。也可以在連接或拔除顯示器時自動切換。

目前的設定組合、各顯示器的工作空間記錄，以及所有顯示器上工作空間的使用順序都會儲存在 `profile-session.json`。這個檔案和 `config.toml` 位於同一個檔案夾。切換工作空間時不會改寫 `config.toml`。

如果上次使用的設定組合沒有顯示器條件，或條件仍然符合，Tatami 啟動時會恢復這個組合。否則會依目前連接的顯示器選出最合適的設定組合。若沒有符合條件的組合，就會開啟列表中的第一個。

若要從其他設定組合複製設定，請先開啟要套用設定的組合，再點按來源組合名稱旁的「複製自…」。Tatami 會比較同名的工作空間。確認差異後，只勾選要套用的變更。

若只想複製到一個工作空間，請開啟目標工作空間的詳細資訊，選擇「從其他工作空間複製…」。預覽也會列出要固定在哪部顯示器。若要保留原本的顯示器設定，請取消勾選這一項。

```toml
[[profiles]]
id = "00000000-0000-0000-0000-000000000001"
name = "Default"
symbolIconName = "rectangle.stack"     # optional: SF Symbol (sidebar / menu bar / switch feedback)
shortcut = "ctrl + alt + cmd - 1"      # optional: hotkey to switch to this profile

# Optional: auto-activate this profile when the connected displays match. All
# set conditions apply together (AND). Omit the table for manual switching only.
[profiles.autoActivation]
displayCount = ">=2"                        # "==N" | ">=N" | "<=N"
whenConnectedMatch = "contains"             # "contains" (present) | "exactly" (set ==)
whenConnected = ["37D8832A-…::IP1640"]      # these must be connected
whenDisconnected = ["0E769C72-…::Projector"] # these must be unplugged

[[profiles.workspaces]]
id = "00000000-0000-0000-0000-000000000010"
name = "Browser"
symbolIconName = "safari.fill"        # any SF Symbol name
kind = "normal"                        # "normal" | "scratchpad" (borrow-only)
excludeFromCycle = false               # true: skip in Next/Previous workspace switching
keyEquivalent = "b"                    # switch/assign/borrow modifier + this key
borrowEdge = "right"                   # optional: dock to this edge when borrowed
displayHint = "Built-in Retina Display"           # optional: pin to a display ("<uuid>::<name>" or "<name>")
appToFocusBundleId = "app.zen-browser.zen"        # optional: focus this app on activation

[[profiles.workspaces.apps]]
bundleIdentifier = "app.zen-browser.zen"
name = "Zen Browser"
autoOpen = false                       # launch on activation if not running
layout = "tiled"                       # "tiled" | "floating" | "unmanaged"

[[profiles.workspaces]]
id = "00000000-0000-0000-0000-000000000011"
name = "Code"
kind = "normal"
displayHint = "37D8832A-…::Studio Display"

# Optional symmetric workspace chain. It stores workspace identity only;
# destinations come from each workspace's pin and the pointer at switch time.
[[profiles.workspaceChains]]
id = "00000000-0000-0000-0000-000000000100"
name = "Coding"                        # optional, for the Settings UI
workspaceIds = [
  "00000000-0000-0000-0000-000000000010",
  "00000000-0000-0000-0000-000000000011",
]
# Optional: ignore this pinned workspace's pin when it is placed as a
# companion by this chain. The workspace's ordinary activation is unchanged.
dynamicWorkspaceIds = ["00000000-0000-0000-0000-000000000011"]
```

設定組合欄位：

|鍵|型別|說明|
| --- | --- | --- |
|`id`|UUID|穩定識別碼。|
|`name`|string|顯示名稱。|
|`symbolIconName`|string?|側邊欄、選單列與切換回饋中的組合 SF Symbol，省略時使用 `rectangle.stack`。|
|`shortcut`|string?|切換到此組合的 skhd 風格快速鍵。|
|`autoActivation`|table?|顯示器符合下方條件時自動啟用，省略則僅手動。表存在但無條件時符合任何設定。|
|`workspaceChains`|table[]|將要在不同顯示器上一起開啟的工作空間串連起來。切換時才決定顯示位置。不用工作空間鏈時可省略。|

**`[profiles.autoActivation]`：** 所有鍵均可選，以 AND 組合。多個符合時選最具體的：`exactly` 高於 `contains`，條件越多越優先，相同時選擇排列更前的組合。

|鍵|型別|說明|
| --- | --- | --- |
|`displayCount`|string?|已連接顯示器數量：`"==1"`、`">=2"`、`"<=1"`。|
|`whenConnected`|string[]?|必須連接的顯示器（`"<uuid>::<name>"` 或 `"<name>"`）。|
|`whenConnectedMatch`|string|預設 `"contains"` 要求清單中的顯示器存在，允許額外顯示器；`"exactly"` 要求連接集合與清單完全相同。|
|`whenDisconnected`|string[]?|必須中斷連接的顯示器。|

使用 `[[profiles.workspaceChains]]` 串連同一設定組合中至少兩個不同的一般工作空間。選取其中任一個就能啟動工作空間鏈。依優先順序列出 UUID，重新命名後仍可維持連結。每個工作空間只能加入一條鏈。

Tatami 先依照固定位置、游標和最近工作空間的一般規則，為選取的工作空間保留顯示器。其他工作空間先開啟，選取的工作空間最後開啟，讓鍵盤焦點留在這裡。自動開啟的工作空間不會觸發其他鏈。

Tatami 會依 `workspaceIds` 的順序安排其餘工作空間。若固定的顯示器未連接或已在使用中，就會略過該工作空間。未固定顯示器時，會從游標所在的螢幕開始尋找空閒螢幕。工作空間可以比顯示器多。

將已固定的工作空間加入 `dynamicWorkspaceIds`，跟著其他工作空間一起開啟時就能使用空閒螢幕。直接選取時，仍會在原本固定的顯示器上開啟。

安排好工作空間鏈後，若還有空閒螢幕，Tatami 會依序尋找最近使用的工作空間、固定在該螢幕上的工作空間，以及未固定且尚未使用的工作空間。若工作空間不存在或同時屬於兩條鏈，相關的鏈會保留在列表中，修正後才能執行。

工作空間鏈欄位：

|鍵|型別|說明|
| --- | --- | --- |
|`id`|UUID|穩定鏈識別碼，在設定組合內必須唯一。|
|`name`|string?|設定中顯示的可選名稱，不影響啟用。|
|`workspaceIds`|UUID[]|列出至少兩個不同的一般工作空間 ID。若多個工作空間需要同一部顯示器，排在前面的優先。|
|`dynamicWorkspaceIds`|UUID[]?|從 `workspaceIds` 中選出連動開啟時可使用下一部空閒顯示器的 ID。可省略。|

工作空間欄位：

|鍵|型別|說明|
| --- | --- | --- |
|`id`|UUID|穩定識別碼。|
|`name`|string|顯示名稱。|
|`symbolIconName`|string?|選單列與側邊欄使用的 SF Symbol。|
|`kind`|string|`normal`（預設）或 `scratchpad`。暫存區**僅供借用**，排除一般切換，不單獨啟用，借到其他工作空間旁邊時自動開啟 App。|
|`excludeFromCycle`|bool|設為 `true` 時，下一個/上一個工作空間切換（以及移動、指派至或借用相鄰工作空間的操作）會略過此工作空間。你仍可透過快速鍵、選單或 CLI 直接啟用它，且它仍可在最近工作空間中使用。預設為 `false`。|
|`keyEquivalent`|string?|填入一個按鍵名稱，例如 `3` 或 `delete`。搭配 `[settings.shortcuts]` 的輔助鍵，就能切換工作空間、加入 App 或借用工作空間。留空即可停用這個工作空間的這些組合鍵。|
|`activateShortcut`|string?|切換組合的明確覆寫。|
|`assignAppShortcut`|string?|單獨設定快速鍵，將目前 App 也加入這個工作空間並切換過來。原本的指派會保留。|
|`borrowShortcut`|string?|借用組合的明確覆寫。|
|`borrowEdge`|string?|覆寫此工作空間的預設借用邊緣：`top`、`bottom`、`left`、`right`。省略則使用 `settings.switching.borrowDefaultEdge`，其也未設定時選擇方向。|
|`borrowFraction`|double?|覆寫此工作空間借用區域的大小（0.1…0.9），省略使用 `settings.switching.borrowFraction`。|
|`appToFocusBundleId`|string?|啟用時聚焦的已指派 App 套件 ID，省略則使用最近 App。|
|`displayHint`|string?|用 `"<uuid>::<name>"` 或 `"<name>"` 固定到顯示器。省略則在游標所在螢幕開啟，固定顯示器缺少時回到主螢幕。動態工作空間離開後，原顯示器依自身記錄補位，只能使用固定到該螢幕的工作空間，或未被其他螢幕使用的動態工作空間。不會拉入固定到已中斷顯示器的工作空間；無候選時保持空白。|

同一個 App 可以登錄到多個工作空間。即使 App 顯示在其他顯示器，也會優先放到最後啟用的工作空間，登錄資訊維持不變。其他視窗留在原工作空間；沒有視窗剩下時，會從該顯示器的工作空間記錄尋找替代項目。自動顯示的替代工作空間不會將 App 帶回。

此優先權作用於已註冊 App 的視窗，不用於將個別文件指派到不同工作空間。共用 App 不受影響，仍會加入每個工作空間。優先權在 Tatami 執行期間追蹤，App 歸屬本身不會跨重新啟動儲存。已儲存的工作空間配置和顯示器歷史記錄會另外持續保存。

App 指派欄位：

|鍵|型別|說明|
| --- | --- | --- |
|`bundleIdentifier`|string|App 套件 ID。|
|`name`|string|顯示名稱。|
|`autoOpen`|bool|啟用工作空間時啟動 App，關閉視窗後重新進入時再次開啟。|
|`layout`|string|`tiled`（**並排**）、`floating`（**置頂**，不並排，以鏡像置於上方）或 `unmanaged`（**維持原狀**，保留位置和成員關係，無並排、鏡像或螢幕錄製）。從 1.4 前的 `floating` bool 移轉。|
|`iconPath`|string?|自動寫入的 App 圖像快取路徑，不應手動設定。|
