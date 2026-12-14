<!-- LANGUAGE-LINKS:START -->
[English](../../README.md) · [한국어](../ko/README.md) · [日本語](../ja/README.md) · [简体中文](../zh-Hans/README.md) · [繁體中文](README.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami"></a>
# Tatami <img src="../../Resources/Marketing/app-icon.png" align="right" height="128" />

[![最新版本](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest) [![下載](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest) ![macOS 14 或更新版本](https://img.shields.io/badge/macOS-14%2B-blue) [![授權條款：AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](../../LICENSE)

支援 BSP 視窗並排的 macOS 工作空間管理工具。

*Tatami*（畳）是日本傳統房間裡拼鋪的榻榻米。如同榻榻米鋪滿房間，Tatami 將 Mac 上的視窗排列成工作空間。

Tatami 把 App 整理到虛擬工作空間，透過快速鍵或自訂觸控式軌跡板手勢切換，並用二元空間分割（BSP）引擎自動並排視窗。不必修改 SIP，也不必撰寫 shell 指令稿。

<a id="see-tatami-in-action"></a>
## 看看 Tatami 的實際操作

[![為整個工作流程騰出空間。](../../web/media/zh-Hant/tour.jpg)](https://tatami.pangmo5.dev/zh-Hant/#demo)

**[觀看完整工作流程](https://tatami.pangmo5.dev/zh-Hant/#demo)**：設計、撰寫、審閱、借用待辦事項、自動準備專注環境，再連接第二部顯示器。視窗由實際的 Tatami 管理，App 和內容為示範素材。快速鍵採用本次示範的設定。

<details>
<summary>設定與設定導覽截圖</summary>

<p align="center">
  <img src="../../Resources/Marketing/screenshots/overview.png" alt="Tatami 設定導覽、設定組合與工作空間設定，以及並排工作空間旁借來的暫存區。" width="100%">
</p>

<p align="center"><sub>完整尺寸：<a href="../../Resources/Marketing/screenshots/guided-setup.png">引導設定</a> · <a href="../../Resources/Marketing/screenshots/workspaces.png">工作空間</a> · <a href="../../Resources/Marketing/screenshots/borrow.png">借用</a></sub></p>

</details>

<a id="why-tatami"></a>
## 為什麼選擇 Tatami？

一項工作用到多個 App 時，尋找和重新排列視窗也會花費時間。Tatami 將 App 和配置一起保留在工作空間中，讓你回來就能繼續工作。

- 為寫作、開發或審閱分別建立工作空間。開啟新視窗時，BSP 並排會自動為它安排位置。回到工作空間，就能用原來的 App 和配置繼續工作。
- 執行專案建置等大量使用 CPU 的工作時，工作空間切換和視窗焦點切換依然回應迅速。
- 將參考資料或對話所在的工作空間借到目前工作旁邊，或將需要持續查看的視窗置頂。借用期間的配置變更會在歸還後保留。將 App 設為共用 App 後，切換工作空間時也能讓該視窗維持置頂。
- 在原生設定介面中設定工作空間和快速鍵。也能透過配合顯示器的設定組合、TOML、CLI 和掛鉤進一步調整。它們都是控制同一組工作空間的不同方式。

<a id="why-i-built-tatami"></a>
## 我為什麼開發 Tatami

開發 Tatami 之前，我在 yabai、AeroSpace 和 FlashSpace + Rectangle 之間反覆嘗試，尋找適合自己的工作環境。我很喜歡 yabai 的速度和功能，但我想用的部分功能需要關閉部分 SIP 保護。當時 AeroSpace 的工作空間行為不太適合我經常使用 Mission Control 的習慣。我喜歡 FlashSpace 隱藏 App 的方式，也喜歡先把 App 指派好，再使用虛擬工作空間的方式。視窗排列則由 Rectangle 來補足。

我曾[為 FlashSpace 貢獻功能](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5)，也[提議](https://github.com/wojciech-kulik/FlashSpace/discussions/9)將視窗配置與工作空間結合。維護者選擇專注於工作空間管理，把並排交給其他工具。我尊重這個方向，但仍想探索如何在一個 App 中讓工作空間與視窗管理互相配合。

我希望繼續在日常工作中使用 Mission Control，同時更靈活地管理工作空間和視窗。除了豐富的功能，我也重視操作時快速回應、流暢舒適的體驗。Tatami 因此誕生，讓 App、配置、顯示器與自動化互相配合，提供原生設定介面，也不必更改 SIP。

<a id="features"></a>
## 主要功能

<a id="workspaces"></a>
### 工作空間

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-workspaces" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/workspaces.jpg" alt="在工作之間切換" width="160"></a>

- **虛擬工作空間：** 依工作空間指派和整理 App。
- **彈性切換：** 使用快速鍵、觸控式軌跡板手勢或最近工作空間操作。
- **自訂手勢：** 為三指、四指滑動的各個方向綁定快速鍵操作，也可以指定某個設定組合或工作空間。
- **每個工作空間一個按鍵：** 將切換、指派或借用輔助鍵與**工作空間按鍵**組合使用。同一套按鍵也用於最近、下一個和上一個目標，每項操作還可以個別覆寫。
- **可選切換行為：** 啟用循環、略過空工作空間或跟隨 App 焦點。
- **自動開啟：** 啟用工作空間時啟動指定的 App；如果關閉了視窗，再次進入時會重新開啟。
- **每部顯示器獨立管理：** 固定工作空間到顯示器，或在游標所在螢幕開啟動態工作空間。各顯示器在重新啟動後仍保留目前與最近工作空間；前後切換與最近切換可分別限定為目前螢幕或所有螢幕。
- **工作空間鏈：** 在設定組合內依序連接工作空間。切換到任一成員時，依鏈優先順序還原可用夥伴，遵守已連接顯示器的固定位置與鏈動態分配，焦點仍留在所選工作空間。
- **跨顯示器控制：** 在顯示器間移動焦點，或把聚焦的 App 移到其他工作空間。
- **共用 App：** 新增應出現在每個工作空間的 App。
- **優先使用所選工作空間：** 註冊到多個工作空間的 App 會跟隨你明確選取的工作空間，即使它位於另一部顯示器上。其他視窗留在原工作空間；空出的顯示器會依自身歷史記錄切換。

<br clear="right">

<a id="window-tiling-bsp"></a>
### 視窗並排（BSP）

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-tiling" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/tiling.jpg" alt="讓新視窗找到位置" width="160"></a>

- **自動 BSP 配置：** 將新視窗放在目前插入目標或取得焦點的區塊旁。兩者都不可用時，使用樹狀結構中最淺層的區塊。
- **堆疊群組：** 將工作空間中的相關 App 或多視窗 App 歸為一組，讓並排視窗共用同一個區域並原地切換，不再把版面越切越小，視窗切換器中也會顯示群組顏色（[觀看示範](https://tatami.pangmo5.dev/zh-Hant/#demo-stack-groups)）。
- **視窗角落標記：** 可選的角落徽章讓你一眼辨識堆疊、共用、借用、置頂與縮放中的視窗。
- **鍵盤操作：** 使用建議快速鍵時，按住 `ctrl + alt`，搭配 `h`、`j`、`k` 或 `l` 移動焦點，搭配方向鍵交換視窗，搭配 `=` 或 `-` 放大或縮小取得焦點的區塊。
- **互動式視窗切換：** 輕按立即切換，按住輔助鍵顯示精簡的 App 與視窗清單。範圍限定為游標所在顯示器，可包含共用 App；可查看狀態並用鍵盤或游標選擇確切目標。
- **放大與分割：** 讓一個視窗鋪滿工作空間，或切換分割方向。
- 在編輯器中旋轉或鏡像翻轉佈局。**平衡**會保留分割結構，平均分配列高與欄寬。**重設佈局**會依目前的區塊順序重新分割空間。兩種操作都會保留堆疊的視窗。
- **拖移編輯：** 透過即時預覽交換或重新插入視窗，手動調整邊緣也會同步到排列樹。
- **保留排列：** 切換工作空間、重新啟動與系統睡眠後，保留排列樹及比例。
- **可調間距：** 設定內部與外部間距。

<br clear="right">

<a id="profiles"></a>
### 設定組合

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-profiles" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/profiles.jpg" alt="切換整套設定" width="160"></a>

- **獨立設定組合：** 分組管理工作空間，一次切換整套環境。每個組合分別儲存工作空間、App 指派與快速鍵。
- **快速切換組合：** 透過快速鍵或選單列切換，所有顯示器重新並排，重新啟動後返回合適的設定組合。
- **依顯示器啟用：** 根據數量或指定顯示器的連接、中斷狀態自動切換。同優先順序規則重疊時會警告。
- **組合圖像：** 選擇顯示在側邊欄、選單列與切換回饋中的 SF Symbol。
- **重複使用設定：** **拷貝自**與**複製**共用預覽，在變更前選擇保留或略過工作空間、App、設定與儲存的排列。

<br clear="right">

<a id="borrow-compose-two-workspaces"></a>
### 借用：組合兩個工作空間

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-borrow" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/borrow.jpg" alt="把對話放到旁邊" width="160"></a>

- **並排組合：** 把另一個工作空間借到螢幕任一邊緣，兩個區域獨立並排，視窗不會越界。
- **即時雙向：** 借來的區域就是實際工作空間，編輯會保留下來。
- **方向放置：** 按借用輔助鍵與工作空間按鍵，再用 `h`、`j`、`k`、`l` 或方向鍵。也可設定全域或每個工作空間的預設方向與大小。
- **跨邊界焦點與切換：** 方向焦點與游標跟隨焦點可跨區域移動；歸還前，兩側並排視窗共用切換順序。啟用借來的工作空間會完整切換，再次借用預設歸還，`esc` 取消放置。
- **顯示歸屬：** 借來的視窗顯示所屬工作空間圖像。
- **暫存區：** 僅供借用，不參與一般切換，也不會單獨啟用，叫出時自動開啟 App。
- **在此喚出：** 預設情況下，從另一部顯示器喚出已開啟的暫存區，會將現有區域移到游標所在顯示器，並還原原顯示器的主工作空間。可在設定中關閉以保留目前位置。

<br clear="right">

<a id="always-on-top"></a>
### 置頂

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-shared" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/shared.jpg" alt="跨工作使用同一個狀態視窗" width="160"></a>

- **個別或共用：** 在一個工作空間置頂 App，或加入共用 App 後在所有工作空間置頂。
- **不必修改 SIP：** 使用置頂的 ScreenCaptureKit 鏡像，互動時切換到實際視窗。
- **可預期的堆疊：** 多個置頂視窗依最近焦點順序堆疊，需要螢幕錄製權限。
- **維持原狀：** 保留位置和大小，同時參與自動開啟、焦點、焦點跟隨游標與視窗切換，不必使用鏡像或螢幕錄製權限。

<br clear="right">

<a id="focus--cursor"></a>
### 焦點與游標

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-focus" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/focus.jpg" alt="讓焦點跟隨你的意圖" width="160"></a>

- **兩種明確的焦點模式：** 焦點跟隨游標讓游標下方的視窗取得鍵盤焦點；游標跟隨焦點在 Tatami 切換視窗後移動游標，包含置頂、共用置頂與維持原狀視窗。
- **關閉後還原焦點：** 返回剩餘視窗中最近使用的視窗。
- **游標控制：** 可在切換工作空間時隱藏游標。

<br clear="right">

<a id="interface--config"></a>
### 介面與設定

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-cli" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/cli.jpg" alt="用 CLI 準備專注環境" width="160"></a>

- **五種介面語言：** 跟隨 macOS App 語言設定，支援英文、韓文、日文、簡體中文與繁體中文（台灣）。
- **自訂選單列：** 顯示目前工作空間的圖像或名稱，並可顯示作用中設定組合的圖像或名稱。
- **自適應操作回饋：** 在相關顯示器上以精簡的彈性動畫確認工作空間、設定組合、置頂、成員關係、排列與借用操作。可選九個位置、三種大小，或透過 HUD 掛鉤把相同的在地化資料傳給其他介面。
- **工作空間圖像：** 為每個工作空間選擇 SF Symbol。
- **原生設定：** 在 SwiftUI 介面中設定 Tatami。
- **設定搜尋：** 在設定中按 Command-F，透過名稱、說明、已設定的快速鍵或 FFM、MFF 等縮寫尋找控制項。選取結果即可跳轉並醒目顯示。
- **skhd 風格快速鍵：** 例如 `ctrl + alt - h`。
- **純文字 TOML：** 編輯 `~/.config/tatami/config.toml`，支援 XDG 與即時重新載入。
- **原生掛鉤編輯器：** 在**設定 → Hook**中新增、編輯、刪除、啟用或停用生命週期與操作回饋掛鉤，設定執行檔、argv、環境變數、工作目錄與逾時。
- **可指令稿化 CLI：** 使用 `tatami workspace activate <workspace>`、`tatami workspace list` 等領域指令。
- 在**更新管道**中選擇透過 Sparkle 只接收穩定版，或同時接收每夜版。

<br clear="right">

<a id="guided-setup"></a>
### 設定導覽

<a href="https://tatami.pangmo5.dev/zh-Hant/#demo-guided-setup" title="觀看影片"><img align="right" src="../../web/media/zh-Hant/guided-setup.jpg" alt="邊用邊學" width="160"></a>

- **用自己的 App 學習：** 先瀏覽互動式歡迎導覽，再依經常切換的工作建立工作空間。允許後，Tatami 會將 App 集中在各顯示器的桌面中，並引導你在這部 Mac 上完成實作練習。
- **基於這部 Mac：** 選擇常用 App 和工作流程標籤，讓設定導覽參考已開啟視窗與連接的顯示器提供建議，也可以手動分組。
- **可選 AI 規劃：** 可直接透過本機代理（Codex、Claude Code、Antigravity）產生工作設定建議，也可複製提示詞使用外部 AI，或在支援的 Mac 上使用裝置端 Apple Intelligence。套用前始終只是建議。
- **在這部 Mac 上實作練習：** 透過動畫預覽與動手練習逐步熟悉並排、堆疊群組、拖曳放置與交換、焦點與滑鼠、借用、暫存區和視窗規則。尚未設定的功能會以動畫概覽呈現，不會更動現有設定。
- **先草稿，準備好再套用：** 儲存到 `config.toml` 前可先調整草稿，或在確認後進入實作練習。隨時可從**設定 → 一般**重新開啟設定導覽。

<br clear="right">

<a id="requirements"></a>
## 系統需求

- macOS 14.0 或更新版本
- 輔助使用權限（系統設定 → 隱私權與安全性 → 輔助使用）
- 僅使用置頂時需要螢幕錄製權限，置頂鏡像來自 ScreenCaptureKit 擷取（系統設定 → 隱私權與安全性 → 螢幕錄製）。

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

請使用 Xcode 27.2 及隨附的 Swift 6.4 工具鏈。App 可在 macOS 14 或更新版本執行；執行環境與建置工具的需求不同。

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

設定儲存在 `~/.config/tatami/config.toml`，分為 `[settings.layout]`、`[settings.focus]`、`[settings.gestures]`、`[settings.shortcuts]` 等表。工作空間、App 指派與共用 App 也在同一檔案中。生命週期掛鉤可在**設定 → Hook**或 `[[hooks]]` 中管理。GUI 分別儲存執行檔和各 argv，不把 `command` 當作 shell 字串。App 內或手動修改都會即時生效。

完整鍵、預設值與快速鍵語法請見 [docs/CONFIGURATION.md](CONFIGURATION.md)。

關於各 App 的視窗行為，包含浮動會議控制項與跨工作空間的子母畫面，請參閱[疑難排解](TROUBLESHOOTING.md)。

<a id="command-line"></a>
### 命令列

App 內建 `tatami` CLI。從**設定 → 一般 → 命令列 → 安裝**進行安裝，把 `tatami` 符號連結到 `/usr/local/bin`，會要求一次密碼。之後可執行：

```sh
tatami workspace list
tatami workspace activate "Browser"
tatami profile activate "Dual"
tatami window focus left
tatami layout balance
```

CLI 依領域提供設定組合與工作空間管理、掛鉤查詢、穩定 JSON 輸出，以及與手勢相同的焦點、排列、App、並排、循環切換與借用操作。Tatami 必須正在執行。

閱讀[完整 CLI 參考](CLI.md)，或在 [tatami.pangmo5.dev](https://tatami.pangmo5.dev/zh-Hant/cli.html) 查看網頁版本。

> [!NOTE]
> Tatami **在每台顯示器上管理一個一般 macOS 桌面**。工作空間在該桌面內切換 App 與配置。你仍可使用其他 macOS 桌面與全螢幕。直接呼叫 Tatami 工作空間時，目標顯示器會切回受管理的桌面。

<a id="tech-stack"></a>
## 技術架構

- **Swift Package Manager：** 產品建置、相依套件與測試
- **The Composable Architecture（TCA）：** App 架構
- **swift-sharing：** 跨功能狀態共用
- **swift-collections：** 並排關鍵路徑中的有序集合、字典與雙端佇列
- **swift-toml：** 設定持久化
- **swift-subprocess：** 可取消且有時間限制的掛鉤執行
- **swift-yyjson：** 排列儲存與 CLI 協定中的快速 JSON
- **Magnet：** 以 Carbon 為基礎的全域快速鍵
- **SFSafeSymbols：** 型別安全的 SF Symbol 目錄
- **Sparkle：** App 更新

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
