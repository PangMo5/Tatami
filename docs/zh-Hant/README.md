<!-- LANGUAGE-LINKS:START -->
[English](../../README.md) · [한국어](../ko/README.md) · [日本語](../ja/README.md) · [简体中文](../zh-Hans/README.md) · [繁體中文](README.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami"></a>
# Tatami <img src="../../Resources/Marketing/app-icon.png" align="right" height="128" />

[![最新版本](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest) [![下載](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest) ![macOS 14 或更新版本](https://img.shields.io/badge/macOS-14%2B-blue) [![授權條款：AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](../../LICENSE)

原生 macOS 工作空間管理工具，使用 BSP 自動排列視窗。

按一次快速鍵，編輯器、終端機和預覽就回到原位。想看一下訊息？把聊天工作空間借到旁邊。

每個工作空間都會記住視窗的排列方式。Tatami 得名於依房間形狀拼合鋪設的榻榻米（畳）。你可以使用快速鍵或觸控板手勢，繼續使用指揮中心，並讓系統完整性保護（SIP）維持開啟。

<a id="see-tatami-in-action"></a>
## 看看 Tatami 的實際操作

[![借用聊天工作空間，修改並檢查海報](../../web/media/zh-Hant/tour.jpg)](https://tatami.pangmo5.dev/zh-Hant/#demo)

第一次使用 Tatami 嗎？可以先看看[如何用 AI 建立第一個工作空間](https://tatami.pangmo5.dev/zh-Hant/#demo-ai-start)。也可以[依工作內容查看示範](https://tatami.pangmo5.dev/zh-Hant/#workspaces)，展開影片下方的**步驟與快速鍵**，直接跳到想看的步驟。

在 macOS 虛擬機器中實際操作 Tatami 並錄製。App、內容與快速鍵皆為示範用的範例。

<details>
<summary>設定與引導設定的螢幕截圖</summary>

<p align="center">
  <img src="../../Resources/Marketing/screenshots/zh-Hant/overview.png" alt="Tatami 設定、借用的便條和引導設定中的工作空間草稿" width="100%">
</p>

<p align="center"><sub><a href="../../Resources/Marketing/screenshots/zh-Hant/welcome.png">歡迎畫面預覽</a> ·
<a href="../../Resources/Marketing/screenshots/zh-Hant/guided-setup.png">引導設定</a> ·
<a href="../../Resources/Marketing/screenshots/zh-Hant/workspaces.png">工作空間</a> ·
<a href="../../Resources/Marketing/screenshots/zh-Hant/borrow.png">借用</a></sub></p>

</details>

<a id="why-tatami"></a>
## 為什麼選擇 Tatami？

一個工作空間可以只放一個編輯器。如果你輪流使用兩個瀏覽器，可以用堆疊群組在同一個位置切換。寫作時需要隨時看到預覽，就把預覽視窗放在編輯器旁。

查資料和審查程式碼都要用同一個瀏覽器嗎？可以把它同時加入兩個工作空間。只想查一下資料時，借用瀏覽器所在的工作空間，用完再歸還。

為每個工作空間指定一個按鍵。示範裡用 `3` 代表聊天工作空間，搭配不同的修飾鍵就能執行不同的操作。

|操作|示範快速鍵|效果|
| --- | --- | --- |
|切換|`⌃⌥⇧3`|開啟聊天工作空間並恢復佈局。|
|借用|`⌃⌥⌘3`|把聊天工作空間借到編輯器旁邊，用完歸還。|
|指派|`⌥⇧⌘3`|將目前的 App 也加入聊天工作空間並切換過去。原本的工作空間仍保留這個 App。|

[比較三種操作](https://tatami.pangmo5.dev/zh-Hant/#demo-workspace-keys)。在**設定 → 工作空間按鍵**中更改修飾鍵。借用時若詢問位置，請按方向鍵選擇。[快速鍵指南](CONFIGURATION.md#settingsshortcuts)

> [!NOTE]
> Tatami 在每部顯示器的一個 macOS 桌面上管理視窗。切換工作空間會改變這個桌面的 App 和佈局。你仍可前往其他桌面或使用系統全螢幕。
>
> 切到其他桌面時，Tatami 只會暫停管理該部顯示器並保留佈局。主動選取工作空間時，會將其中的 App 和共用 App 帶回管理中的桌面。這些 App 可能會在該顯示器上離開系統全螢幕。隨焦點自動切換時則不會移動或離開全螢幕。

<a id="why-i-built-tatami"></a>
## 我為什麼開發 Tatami

我喜歡 yabai 的速度，但有些我想用的功能需要關閉部分 SIP 保護。我常用指揮中心，當時的 AeroSpace 不太適合我的習慣。後來我用 FlashSpace 切換 App 組合，再用 Rectangle 排列視窗。

在[參與 FlashSpace 的開發](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5)時，我[提議將視窗佈局和工作空間連在一起](https://github.com/wojciech-kulik/FlashSpace/discussions/9)。維護者希望讓其他工具負責視窗並排。我還是想用一個快速鍵叫回 App 和原本的排列，於是開發了 Tatami。

<a id="features"></a>
## 主要功能

<a id="workspaces"></a>
### 工作空間

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-workspaces" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/workspaces.jpg" alt="切換工作再回來" width="160"></a>

- **依工作內容組合 App**　寫程式和寫作可以用同一個編輯器，兩個工作空間各自保留原本的佈局。
- **切換工作空間**　用快速鍵或觸控式軌跡板手勢切換工作空間，也能直接回到上一個工作空間。
- **觸控式軌跡板手勢**　三指或四指滑動時，每個方向都能指定不同動作，也能直接切換到常用的工作空間或設定組合。
- **自訂快速鍵**　最近、下一個和上一個工作空間也使用相同的修飾鍵。你可以為個別操作另外設定快速鍵。
- **切換方式**　可以從最後一個工作空間回到第一個、略過空的工作空間，或在切換 App 時自動切換工作空間。
- **自動開啟 App**　選擇要隨工作空間一起開啟的 App。即使關閉視窗，下次回來時也會重新開啟。
- **各顯示器上的工作空間**　將工作空間固定在指定的顯示器，或在游標所在的螢幕上開啟。重新啟動 Tatami 後，每部顯示器仍會記住目前和上次使用的工作空間。切換到上一個或下一個工作空間時，可以只在目前的顯示器上切換，也能跨顯示器切換。回到最近使用的工作空間時，可以另外設定範圍。
- **工作空間鏈**　將同一設定組合中的工作空間串連起來。焦點留在選取的工作空間，其餘依優先順序在指定或下一部可用的顯示器開啟。
- **跨顯示器移動**　將鍵盤焦點移到另一部顯示器，或將目前的 App 移到其他工作空間。
- **共用 App**　將行事曆等常用 App 加入所有工作空間。
- **在兩部顯示器上使用同一個 App**　若兩個工作空間都有這個 App，主動選取的工作空間會接手它的視窗。其他 App 保持原位，空出的顯示器會使用自己的工作空間紀錄。

<br clear="right">

<a id="window-tiling-bsp"></a>
### 視窗並排（BSP）

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-tiling" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/tiling.jpg" alt="再開一個視窗" width="160"></a>

- **自動並排（BSP）**　開啟新視窗時，Tatami 會分割指定的位置或目前焦點所在的區域。如果兩者都沒有，就選擇分割次數最少的區域。
- **堆疊群組**　將相關的視窗放在同一個位置，即使來自不同 App 也可以。切換視窗時，同組視窗會以相同顏色標示。[觀看範例](https://tatami.pangmo5.dev/zh-Hant/#demo-stack-groups)
- **視窗角標**　開啟角標，分辨堆疊、共用、借用、置頂或已放大的視窗。
- **鍵盤操作**　使用建議的快速鍵時，按住 `ctrl + alt`，再按 `h`、`j`、`k` 或 `l` 移動焦點，按方向鍵交換位置，按 `=` 或 `-` 調整目前區域的大小。
- **視窗切換列表**　輕按快速鍵即可切換。按住變更鍵，就能查看游標所在螢幕上的 App 和視窗。確認視窗狀態後，用鍵盤或游標選取。列表也可以包含共用 App。
- **放大和分割方向**　讓單一視窗填滿工作空間，或改變分割方向。
- **編輯佈局**　在編輯器中旋轉或鏡像翻轉佈局。**平衡佈局**會保留分割結構，平均分配列高與欄寬。**重設佈局**會依目前的區塊順序重新分割空間。兩種操作都會保留堆疊的視窗。
- **拖移排列**　把標題列拖到另一個視窗中央可交換位置，拖到邊緣可插入。拖移分隔線調整比例。
- **保留佈局**　切換工作空間、重新啟動 Tatami 或喚醒 Mac 後，每個工作空間都會保留原本的分割方向和比例。
- **間距**　分別調整視窗間距和螢幕邊緣的留白。

<br clear="right">

<a id="profiles"></a>
### 設定組合

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-profiles" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/profiles.jpg" alt="切換設定組合" width="160"></a>

- **依使用情境分組**　為每個設定組合分別指定工作空間、App 和快速鍵，隨時整組切換。
- **切換設定組合**　從選單列選取設定組合或按下快速鍵，Tatami 就會重新排列各顯示器上的視窗。重新啟動後仍會記住選取的設定組合。
- **顯示器連接規則**　依顯示器數量或指定顯示器的連接與中斷自動切換設定組合。優先順序相同的規則重疊時，Tatami 會提醒你。
- **設定組合圖像**　選擇一個 SF Symbol，顯示在側邊欄、選單列和切換設定組合時的提示中。
- **沿用現有設定**　選取「複製自…」或「複製」即可預覽結果。套用前可以選擇要保留的工作空間、App、設定和已儲存的佈局。

<br clear="right">

<a id="borrow-compose-two-workspaces"></a>
### 借用：組合兩個工作空間

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-borrow" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/borrow.jpg" alt="暫時借用聊天工作空間" width="160"></a>

借用只會帶來設為「並排」的視窗，不包含「置頂」或「維持原狀」的視窗。若已在另一部顯示器開啟，Tatami 會告訴你位置。暫存區可以跟著游標移到其他螢幕。

- **並排使用**　將另一個工作空間借到螢幕上方、下方、左側或右側。兩邊的視窗會分別在各自的範圍內排列。
- **調整借用視窗的大小**　在借來的工作空間調整視窗大小，歸還後仍會保留新的比例。
- **選擇位置**　提示選擇借用位置時，放開變更鍵，再按 `h`、`j`、`k`、`l` 或方向鍵選擇位置。按 `esc` 取消。可以為所有工作空間或個別工作空間設定預設位置和大小。
- **在兩邊切換視窗**　兩邊並排的視窗會出現在同一份切換列表中。可以從中選取視窗，也可以依方向移動焦點。開啟 MFF 後，游標也會跟著移動。直接選取借來的工作空間會切換過去。依預設，再按一次借用快速鍵即可歸還。
- **辨識借用的視窗**　在借用的視窗上顯示工作空間圖像，方便分辨兩組視窗。
- **暫存區**　將臨時要用的清單或終端機放進暫存區。暫存區不會加入一般的工作空間切換，只能借到其他工作空間旁邊。借用時會自動開啟設為並排的 App。
- **移到游標所在的螢幕**　在另一部顯示器上再次叫出暫存區時，原本的視窗會移到游標所在的螢幕，第一部顯示器則恢復原本的佈局。若要讓暫存區留在原位，請關閉此選項。

<br clear="right">

<a id="always-on-top"></a>
### 置頂

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-shared" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/shared.jpg" alt="跨工作空間查看狀態" width="160"></a>

- **選擇顯示範圍**　可以只在一個工作空間置頂視窗，也可以將 App 加入共用 App，在所有工作空間置頂。
- **螢幕錄製權限**　Tatami 使用 ScreenCaptureKit 將視窗的即時畫面顯示在其他 App 上方。點按和拖移都會直接操作原本的視窗。系統完整性保護（SIP）可以保持開啟。
- **視窗的前後順序**　多個視窗同時置頂時，最近使用的視窗會排在最前面。
- **維持原狀**　保留視窗的位置和大小。App 仍可隨工作空間自動開啟，也能在游標移入時取得焦點，或從視窗切換列表中選取。此模式不需要螢幕錄製權限。

<br clear="right">

<a id="focus--cursor"></a>
### 焦點與游標

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-focus" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/focus.jpg" alt="焦點與游標" width="160"></a>

- **游標與鍵盤焦點**　開啟 FFM 後，可以直接在游標所在的視窗中輸入。開啟 MFF 後，切換視窗時游標也會跟著移動。置頂視窗（包含置頂的共用 App）和設為「維持原狀」的視窗也適用。
- **關閉視窗後**　焦點會回到仍開啟的視窗中最近使用的那一個。
- **隱藏游標**　切換工作空間時可以隱藏游標。

<br clear="right">

<a id="interface--config"></a>
### 介面與設定

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-cli" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/cli.jpg" alt="從終端機開始工作" width="160"></a>

- **介面語言**　Tatami 會使用你在 macOS 中為它設定的語言，支援英文、韓文、日文、簡體中文和繁體中文。
- **選單列**　顯示目前工作空間的名稱或圖像，也能一起顯示設定組合的名稱或圖像。
- **操作回饋**　切換工作空間或設定組合時，操作結果會顯示在對應的螢幕上。加入 App、排列視窗、置頂或借用工作空間時也會顯示提示。有九個位置和三種大小可選，還能透過 Hook 將相同的內容傳給其他工具。
- **工作空間圖像**　為每個工作空間選擇 SF Symbol。
- **在 App 內設定**　可以直接在 App 設定快速鍵、顯示器規則和 Hook，不必開啟設定檔。
- **搜尋設定**　在設定中按 Command-F。可以搜尋名稱、說明、已指定的快速鍵或 FFM、MFF 等縮寫。選取結果後會前往對應的設定並反白顯示。
- **快速鍵寫法**　以 skhd 格式填寫快速鍵，例如 `ctrl + alt - h`。
- **TOML 設定檔**　設定檔的預設位置是 `~/.config/tatami/config.toml`。Tatami 支援 XDG 路徑，部分設定會在儲存後立即生效。
- **編輯 Hook**　在「設定」→「Hook」管理回應 App 事件和操作回饋的 Hook。可以指定執行檔、引數、環境變數、工作目錄和逾時時間。暫時不用時可以停用。
- **用 CLI 自動化**　在指令稿中使用 `tatami workspace activate <workspace>`、`tatami workspace list` 等指令。
- **更新管道**　可以只接收穩定版，也能選擇試用每夜版。更新由 Sparkle 處理。

<br clear="right">

<a id="guided-setup"></a>
### 引導設定

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-guided-setup" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/guided-setup.jpg" alt="從範例視窗開始" width="160"></a>

選取「建立工作空間」。初次設定時，AI 選項已展開。如果已指派 App，可以先檢視目前的配置，需要新建議時再展開「取得 AI 工作區建議」。

選取常用的 App 後，Tatami 會顯示更多相關標籤。也可以在備註中說明習慣，例如「編輯器和預覽要並排顯示，聊天訊息只需偶爾查看」。

如果已安裝 Codex、Claude Code 或 Antigravity 的 CLI，選取對應的工具即可直接取得草稿。想沿用先前的對話內容時，可以將提示詞貼到該對話中，再將回覆貼回 Tatami。

[查看如何透過 Codex CLI 取得草稿](https://tatami.pangmo5.dev/zh-Hant/#demo-ai-start)。影片使用實際的 CLI 和本機測試伺服器預先準備的回覆。你也可以[從現有對話帶回回覆](https://tatami.pangmo5.dev/zh-Hant/#demo-ai-draft)，或在支援的 Mac 上使用 Apple Intelligence。

若要[手動設定工作空間](https://tatami.pangmo5.dev/zh-Hant/#demo-first-workspaces)，請展開「改為手動設定」。如果已有設定，請選取「自訂工作區」。在每個工作空間按一下「加入 App」，先各放一個 App 就可以。

範例視窗只會在引導設定裡移動。使用自己的視窗練習前，需先確認並允許輔助使用取用權。開始後，Tatami 可以開啟或隱藏 App、排列視窗。工作空間與快速鍵的變更會立即儲存。

提示詞可能包含 App 名稱、套件 ID、用途、顯示器名稱、可用螢幕尺寸、視窗數量與大小，以及你選取的標籤和輸入的備註。選取特定 App 即可縮小範圍。

Tatami 不會為了產生提示詞而擷取視窗標題或螢幕截圖。CLI 可能將提示詞傳送給服務供應商。若想先確認內容，可以複製提示詞，閱讀後再貼到對話中。

<br clear="right">

<a id="requirements"></a>
## 系統需求

- macOS 14.0 或更新版本
- Tatami 需要「輔助使用」權限，才能移動視窗、調整大小和切換焦點。請在 Tatami 的「設定 → 一般 → 權限」中授權。
- 只有使用「置頂」時才需要在同一處允許「螢幕錄製」。授予新權限後，請重新啟動 Tatami。

<a id="installation"></a>
## 安裝

<a id="homebrew"></a>
### Homebrew

```sh
brew install --cask pangmo5/tap/tatami
```

也可從[最新版本](https://github.com/PangMo5/Tatami/releases/latest)下載已簽名並公證的 `.dmg`。每個版本都連結到對應的確切原始碼封存檔。

<a id="update-channels"></a>
### 更新管道

透過 Homebrew 或官網的下載按鈕安裝的都是穩定版。若想在同一個已簽署的 App 中搶先試用新功能，請到**設定 → 一般 → 更新**，在**更新管道**中選擇**每夜版**。兩個管道都會提供較新的穩定版。切換回**穩定版**後，你就不會再收到每夜版更新，並會繼續使用目前的版本，直到較新的穩定版推出。

<a id="build-from-source"></a>
### 從原始碼建置

請使用內含 Swift 6.4 的 Xcode 27.2 建置 Tatami。App 可在 macOS 14 或後續版本執行。

```sh
mise install
make run
make test
```

`make build` 會建立 `.build/app/debug/Tatami.app`，但不啟動 App。本機 建置使用 Apple Development 憑證簽署，重新建置後仍可保留權限。若要選擇特定 憑證，請在 `.mise.local.toml` 設定 `CODESIGN_IDENTITY`。在 Xcode 中開啟 `Package.swift`，即可瀏覽套件。

<a id="configuration-and-automation"></a>
## 設定與自動化

<a id="configuration"></a>
### 設定指南

Tatami 預設將設定、設定組合、App 指派及共用 App 儲存在 `~/.config/tatami/config.toml`。在**設定 → Hook**或 `[[hooks]]` 中管理 Hook。請分別填寫執行檔路徑和各個引數。支援的變更會在執行期間生效。

各項設定的預設值和快速鍵語法請參閱[設定指南](CONFIGURATION.md)。

關於各 App 的視窗行為，包含浮動會議控制項與跨工作空間的子母畫面，請參閱[疑難排解](TROUBLESHOOTING.md)。

<a id="command-line"></a>
### 命令列

在**設定 → 一般 → 命令列 → 安裝**中安裝 App 內附的 `tatami` 指令。Tatami 會要求管理者密碼，以便在 `/usr/local/bin` 建立連結。請讓 Tatami 保持執行，使用 `tatami workspace list` 查看工作空間名稱。

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

將 `Design` 和 `Notes` 換成你的工作空間名稱。要歸還借用的工作空間，請執行 `tatami workspace dismiss-borrow`。

如需 JSON 輸出、Hook、結束代碼和腳本的說明，請參閱 [CLI 指南](CLI.md)或[網站](https://tatami.pangmo5.dev/zh-Hant/cli.html)。

<a id="tech-stack"></a>
## 技術架構

- **Swift Package Manager**　產品建置、相依套件與測試
- **The Composable Architecture（TCA）**　App 架構
- **swift-sharing**　跨功能狀態共用
- **swift-collections**　提供排列視窗時使用的有序集合、字典和雙端佇列
- **swift-toml**　設定持久化
- **swift-subprocess**　可取消且有時間限制的 Hook 執行
- **swift-yyjson**　排列儲存與 CLI 協定中的快速 JSON
- **Magnet**　以 Carbon 為基礎的全域快速鍵
- **SFSafeSymbols**　型別安全的 SF Symbol 目錄
- **Sparkle**　App 更新

<a id="acknowledgements"></a>
## 致謝

Tatami 受到 Wojciech Kulik 的 [FlashSpace]（虛擬工作空間切換概念）與 koekeishiya 的 [yabai]（視窗並排模型）啟發。歸屬說明見 [NOTICE.md](NOTICE.md)，相依套件授權見 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

<a id="support-development"></a>
## 贊助開發

如果 Tatami 對你有幫助，歡迎請我喝杯咖啡，支持後續開發。

<a href="https://buymeacoffee.com/pangmo5"><img src="https://pangmo5.dev/buy-me-a-coffee.png" alt="前往 Buy Me a Coffee 贊助開發" width="144"></a>

<a id="license"></a>
## 授權條款

[AGPL-3.0-only](../../LICENSE)。

[FlashSpace]: https://github.com/wojciech-kulik/FlashSpace
[yabai]: https://github.com/koekeishiya/yabai
