<!-- LANGUAGE-LINKS:START -->
[English](../TROUBLESHOOTING.md) · [한국어](../ko/TROUBLESHOOTING.md) · [日本語](../ja/TROUBLESHOOTING.md) · [简体中文](../zh-Hans/TROUBLESHOOTING.md) · [繁體中文](TROUBLESHOOTING.md)
<!-- LANGUAGE-LINKS:END -->

<a id="troubleshooting"></a>
# 疑難排解

<a id="a-shortcut-in-a-demo-does-something-else-on-my-mac"></a>
## 同一個快速鍵在我的 Mac 上執行了不同的操作

影片使用範例設定。在設定中按 Command-F 搜尋操作或快速鍵。請檢查**工作空間按鍵**以及個別工作空間的設定。為某個操作單獨錄製的快速鍵會優先於修飾鍵組合。

<a id="borrow-waits-for-another-key"></a>
## 借用時仍在等待按鍵

先放開快速鍵，再按方向鍵或 H、J、K、L。設定 `settings.switching.borrowDefaultEdge` 後，下次可以直接開啟。個別工作空間的 `borrowEdge` 設定優先。若已在其他螢幕開啟，請檢查[顯示器規則](CONFIGURATION.md#settingsswitching)。

<a id="a-window-moved-when-i-switched-tasks"></a>
## 切換工作時視窗從另一部顯示器移過來了

請先檢查 App 的指派。若兩個工作空間有同一個 App，主動選取其中一個時，另一部顯示器上的相關視窗也可能移過來。Tatami 以 App 為單位指派，所以在同一個 App 開啟的兩份文件可能會一起移動。

只想看一下時，可以試試[借用](https://tatami.pangmo5.dev/zh-Hant/#demo-borrow-placement)。想在每個工作空間使用，就加入共用 App。要保留視窗大小和位置，請選擇「維持原狀」。這些選項可分開設定。

切到其他桌面時，Tatami 只會暫停管理該部顯示器並保留佈局。主動選取工作空間時，會將其中的 App 和共用 App 帶回管理中的桌面。這些 App 可能會在該顯示器上離開系統全螢幕。隨焦點自動切換時則不會移動或離開全螢幕。

<a id="a-floating-control-disappears-or-brings-its-app-back"></a>
## 浮動控制項消失或把 App 帶回前景

部分 App 把會議錄製或子母畫面與一般視窗放在同一程序。離開該 App 的工作空間時，macOS 的一般隱藏也會隱藏浮動區域。控制項可能消失，或 App 再次啟用，帶回一般視窗或 Tatami 工作空間。

常見情況包含：

- 正在使用 AI Meeting Notes 錄製的 Notion
- Google Chrome、Dia 等瀏覽器的子母畫面

把 App 註冊為顯示例外：

1. 打開「**設定 → 工作空間**」，往下捲動到「**有浮動控制項的 App**」。
2. 按一下「**+**」選取執行中的 App。如果還沒開啟 App，請使用「**從檔案中選擇…**」。
3. 保留原來的工作空間指派。這項設定的範圍比加入共用 App 更小。

註冊 App 並非永遠免於隱藏。切換工作空間或借用顯示時，只有 App 在一般 WindowServer 層之外擁有螢幕上可見的最上層控制項，才保留程序。一般視窗仍存活，但不參與焦點自動化、視窗切換、排列、拖移與成員操作，可能留在並排視窗後面或出現在 Mission Control。

沒有符合條件的控制項後，下次顯示變化恢復正常隱藏。螢幕外、透明、一般層、輔助程序擁有，或未作為最上層輔助使用視窗提供的控制項不符合條件。

> [!NOTE]
> 子母畫面參與並排是另一問題。Tatami 會自動排除非零層的 PiP，不必註冊 App。僅當切換工作空間會隨瀏覽器程序一起隱藏 PiP 時，才註冊瀏覽器。

直接管理 `config.toml` 時，請使用確切的 App 套件識別碼：

```toml
[settings.visibility]
overlayAwareApps = [
  "notion.id",
  "com.google.Chrome",
  "company.thebrowser.dia",
]
```

若仍然消失，在**設定 → 一般**啟用偵錯記錄，重現一次工作空間切換，檢查 `~/.config/tatami/tatami.log` 的 `OverlayAware evaluate ... preserve=` 項目。`preserve=false` 表示目前控制項不符合上述條件。

<a id="fullscreen-zoom-changes-after-connecting-a-display"></a>
## 連接顯示器後全螢幕狀態改變

請檢查目前使用的設定組合和工作空間。連接的顯示器改變時，顯示器規則可能會自動切換設定組合。即使另一個設定組合包含相同 App，每個工作空間的配置和全螢幕狀態仍會分別儲存。請在使用的各設定組合中設定配置，或調整顯示器規則以避免意外切換。
