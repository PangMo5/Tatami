<!-- LANGUAGE-LINKS:START -->
[English](../TROUBLESHOOTING.md) · [한국어](../ko/TROUBLESHOOTING.md) · [日本語](../ja/TROUBLESHOOTING.md) · [简体中文](TROUBLESHOOTING.md) · [繁體中文](../zh-Hant/TROUBLESHOOTING.md)
<!-- LANGUAGE-LINKS:END -->

<a id="troubleshooting"></a>
# 故障排查

<a id="a-shortcut-in-a-demo-does-something-else-on-my-mac"></a>
## 同一快捷键在我的 Mac 上执行了不同操作

视频使用示例配置。在设置中按 Command-F 搜索操作或快捷键。检查**工作区按键**，再查看工作区自身的设置。为某个操作单独设置的快捷键优先于修饰键组合。

<a id="borrow-waits-for-another-key"></a>
## 借用时还在等待按键

松开快捷键，再按方向键或 H、J、K、L。设置 `settings.switching.borrowDefaultEdge` 后，下次可直接打开。工作区的 `borrowEdge` 设置优先。如果已在其他屏幕上打开，请检查[显示器规则](CONFIGURATION.md#settingsswitching)。

<a id="a-window-moved-when-i-switched-tasks"></a>
## 切换任务时窗口从另一台显示器移了过来

先检查应用分配。如果两个工作区都使用同一个应用，主动切换到其中一个时，另一台显示器上的相关窗口也可能移过来。Tatami 按应用分配，所以同一应用中的两份文档可能会一起移动。

只想临时查看时，试试[借用](https://tatami.pangmo5.dev/zh-Hans/#demo-borrow-placement)。想在所有工作区使用，就添加到共享应用。想保留窗口位置和大小，选择“保持原样”。这些选项可以分别设置。

切换到其他桌面时，Tatami 只暂停管理该显示器，并保留布局。主动选择工作区时，会把其中的应用和共享应用带回受管理的桌面。这些应用可能会在该显示器上退出系统全屏。随焦点自动切换时不会执行这些操作。

<a id="a-floating-control-disappears-or-brings-its-app-back"></a>
## 浮动控件消失或把应用带回前台

部分应用把会议录制或画中画与普通窗口放在同一进程。离开该应用的工作区时，macOS 的常规隐藏也会隐藏浮动区域。控件可能消失，或应用再次激活，带回普通窗口或 Tatami 工作区。

常见情况包括：

- 正在使用 AI Meeting Notes 录制的 Notion
- Google Chrome、Dia 等浏览器的画中画

把应用注册为可见性例外：

1. 打开“**设置 → 工作区**”，向下滚动到“**带浮动控件的应用**”。
2. 点按“**+**”选择正在运行的应用。如果应用还没打开，请选择“**从文件中选择…**”。
3. 保留原来的工作区分配。这项设置的范围比加入共享应用更窄。

注册应用并非始终免于隐藏。切换工作区或借用可见性时，只有应用在普通 WindowServer 层之外拥有屏幕上可见的顶级控件，才保留进程。普通窗口仍存活，但不参与焦点自动化、窗口切换、布局、拖移和成员操作，可能留在平铺窗口后面或出现在 Mission Control。

没有符合条件的控件后，下次可见性变化恢复正常隐藏。屏幕外、透明、普通层、辅助进程拥有，或未作为顶级辅助功能窗口暴露的控件不符合条件。

> [!NOTE]
> 画中画参与平铺是另一问题。Tatami 会自动排除非零层的 PiP，无需注册应用。仅当切换工作区会随浏览器进程一起隐藏 PiP 时，才注册浏览器。

直接管理 `config.toml` 时，请使用准确的应用包标识符：

```toml
[settings.visibility]
overlayAwareApps = [
  "notion.id",
  "com.google.Chrome",
  "company.thebrowser.dia",
]
```

若仍然消失，在**设置 → 通用**启用调试日志，复现一次工作区切换，检查 `~/.config/tatami/tatami.log` 的 `OverlayAware evaluate ... preserve=` 条目。`preserve=false` 表示当前控件不符合上述条件。

<a id="fullscreen-zoom-changes-after-connecting-a-display"></a>
## 连接显示器后全屏状态发生变化

请检查当前启用的配置方案和工作区。连接的显示器发生变化时，显示器规则可能会自动切换配置方案。即使另一个配置方案包含相同应用，每个工作区的布局和全屏状态仍分别保存。请在使用的各配置方案中设置布局，或调整显示器规则以避免意外切换。
