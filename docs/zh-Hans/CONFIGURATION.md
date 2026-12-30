<!-- LANGUAGE-LINKS:START -->
[English](../CONFIGURATION.md) · [한국어](../ko/CONFIGURATION.md) · [日本語](../ja/CONFIGURATION.md) · [简体中文](CONFIGURATION.md) · [繁體中文](../zh-Hant/CONFIGURATION.md)
<!-- LANGUAGE-LINKS:END -->

<a id="configuration"></a>
# 配置指南

默认设置文件位于下方路径。

```
~/.config/tatami/config.toml
```

如果设置了 `$XDG_CONFIG_HOME`，Tatami 会使用 `$XDG_CONFIG_HOME/tatami/config.toml`。文件在第一次启动时创建。应用内的设置会写入这个文件，用文本编辑器修改支持的选项时，无需重新启动。

在“设置”→“通用”中打开“运行引导设置…”，选择“创建工作区”。查看当前配置，或展开“获取 AI 工作区建议”。要自行安排应用，初次设置时展开“改为手动配置”，添加应用后选择“自定义工作区”。

选择应用和符合工作习惯的标签。你可以使用已安装的 CLI、将提示词粘贴到现有对话，或在支持的 Mac 上使用 Apple Intelligence。先检查建议再应用。使用实际窗口练习需要你的同意和辅助功能权限，练习期间的更改会立即保存。

Tatami 不会为生成提示词而采集窗口标题或截屏。CLI 可能将提示词发送给服务提供商。若想先检查内容，可以复制提示词，阅读后再粘贴到对话中。

外部写入者必须参与 `NSFileCoordinator`，或先写临时文件，再原子替换 `config.toml`。Tatami 会检测并拒绝与自身配置事务竞争的替换。不支持跨重命名持有活动文件描述符继续写入，例如先打开 `config.toml`，其他进程替换路径后仍截断或写入该描述符；POSIX rename 无法重定向已打开的描述符。采用临时文件与原子替换的编辑器符合约定。

文件分为四个部分。

- **`[settings.*]`：** 下文说明的全局偏好
- `[[sharedApps]]` 包含在所有工作区中使用的共享应用。每个应用都可以选择平铺、置顶或保持原样。
- **`[[profiles]]`：** 工作区及其应用分配
- **`[[hooks]]`：** 由生命周期和操作反馈事件触发的程序

<a id="search-settings"></a>
## 搜索设置

在设置中按 Command-F，或使用搜索框。可匹配当前界面语言、英文设置名称、说明、已配置的快捷键符号，以及 FFM、MFF 等别名。多个词必须全部匹配同一项设置。选择结果会打开对应分类、滚动到控件并高亮显示。清空搜索框或在框内按 Escape，即可返回分类列表。

搜索范围是设置控件和分区名称，不包含工作区名称、应用分配、钩子内容或任意配置值。

<a id="shortcut-syntax"></a>
## 快捷键语法

快捷键使用 skhd 风格字符串：零个或多个修饰键以 `+` 连接，后接 ` - ` 和按键。

```
ctrl + alt - h
alt + shift - tab
ctrl + alt + shift + cmd - z
```

修饰键：`ctrl`、`alt`（option）、`shift`、`cmd`。按键可为字母、数字、`tab`、`return`、方向键（`left`/`right`/`up`/`down`）、标点等。

<a id="settingsgeneral"></a>
## `[settings.general]`

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`launchAtLogin`|bool|`false`|将 Tatami 注册为登录项，登录时启动。|
|`updateChannel`|string|`"stable"`|选择 `"stable"` 仅接收稳定版，选择 `"nightly"` 同时接收公开预览版。未设置或值无效时使用 `"stable"`。|
|`checkForUpdatesAutomatically`|bool|`true`|定期检查所选渠道中的更新。|
|`checkInterval`|string|`"daily"`|后台更新检查频率：`hourly`、`daily` 或 `weekly`。|
|`debugLogging`|bool|`false`|向 `~/.config/tatami/tatami.log` 追加诊断事件，首次启用时清空原内容。|

<a id="update-channels"></a>
### 更新渠道

在**设置 → 通用 → 更新**中选择**稳定版**或**每夜版**。通过每夜版磁盘映像安装应用不会改变渠道设置。切换回**稳定版**后，你将停止接收每夜版更新。当前版本会保留到有更新的稳定版发布为止。

发布系统每天检查一次 `main` 分支。仅当应用与最新稳定版和上次成功发布的每夜版均有差异时，才会发布新的每夜版。仅修改文档不会触发发布。

更新渠道和检查频率可以分别设置。即使关闭自动检查，你也可以随时选择**检查更新…**。

<a id="settingsconfirmations"></a>
## `[settings.confirmations]`

可独立设置每项操作的确认，默认全部开启。选择“不再询问”并确认后，只关闭对应操作的确认。取消不会更改偏好。旧的全局确认设置会迁移到这些选项，明确设置的单项值优先。

|键|默认值|操作|
| --- | --- | --- |
|`addWorkspaceApp`|`true`|将应用分配到工作区|
|`moveWorkspaceApp`|`true`|在工作区之间移动应用|
|`removeWorkspaceApp`|`true`|从工作区移除应用|
|`floatWorkspaceApp`|`true`|将工作区应用置顶|
|`tileWorkspaceApp`|`true`|平铺工作区应用|
|`unmanageWorkspaceApp`|`true`|保持工作区应用原样|
|`addSharedApp`|`true`|添加共享应用|
|`removeSharedApp`|`true`|移除共享应用|
|`floatSharedApp`|`true`|将共享应用置顶|
|`tileSharedApp`|`true`|平铺共享应用|
|`unmanageSharedApp`|`true`|保持共享应用原样|
|`deleteWorkspace`|`true`|删除工作区|
|`deleteProfile`|`true`|删除配置方案|
|`deleteWorkspaceChain`|`true`|删除工作区链|
|`deleteHook`|`true`|删除钩子|
|`removeOverlayException`|`true`|移除窗口显示例外|
|`copyWorkspace`|`true`|复制工作区设置|
|`copyProfile`|`true`|复制配置方案设置|
|`resetSetup`|`true`|重新开始引导设置|
|`reloadSetup`|`true`|重新载入引导设置草稿|
|`applySetup`|`true`|应用引导设置草稿|
|`applySetupRecommendation`|`true`|应用设置建议|
|`deleteSetupWorkspace`|`true`|从设置草稿删除工作区|
|`deleteSetupProfile`|`true`|从设置草稿删除配置方案|
|`uninstallCLI`|`true`|卸载命令行工具|

<a id="settingsvisibility"></a>
## `[settings.visibility]`

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`overlayAwareApps`|string[]|`[]`|拥有持久高层控件的应用包 ID。注册进程在非零 WindowServer 层有可见顶级 AX 窗口时，Tatami 保持进程可见，但把普通窗口排除在焦点、循环切换、布局、拖移和成员操作之外；它们仍可能出现在 Mission Control。|

这是明确的逐应用例外，不是所有浮动窗口的通用规则。没有匹配的高层顶级窗口时，应用恢复普通隐藏；每次工作区或借用可见性事务都会重新评估。

```toml
[settings.visibility]
overlayAwareApps = ["notion.id"]
```

症状、应用示例和设置操作流程见[故障排查](https://github.com/PangMo5/Tatami/blob/main/docs/zh-Hans/TROUBLESHOOTING.md#a-floating-control-disappears-or-brings-its-app-back)。

<a id="settingsmenubar"></a>
## `[settings.menuBar]`

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`showWorkspaceIcon`|bool|`true`|在菜单栏显示活动工作区图标。|
|`showWorkspaceName`|bool|`true`|在菜单栏显示活动工作区名称。|
|`showProfileIcon`|bool|`true`|有多个配置方案时显示活动方案图标。|
|`showProfileName`|bool|`false`|有多个配置方案时显示活动方案名称。|

<a id="settingshud"></a>
## `[settings.hud]`

用于确认操作的简短反馈。为兼容保留历史表名 `hud`，应用中称为**操作反馈**。`enabled` 是总开关，其余键选择哪些操作显示反馈。

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`enabled`|bool|`true`|所有操作反馈的总开关。|
|`workspaceSwitch`|bool|`true`|切换时显示工作区名称。|
|`windowCycle`|bool|`true`|按住窗口切换修饰键显示紧凑列表。用快捷键或方向键继续，Return、释放修饰键或点击提交，Escape 取消。轻按不显示列表。|
|`profileSwitch`|bool|`true`|手动或自动切换方案时显示名称。|
|`floating`|bool|`true`|工作区应用或共享应用的置顶状态发生变化时显示提示。为兼容旧版，沿用原有的键名。|
|`appMembership`|bool|`true`|应用加入或移出工作区、共享应用时显示反馈。|
|`tilingPaused`|bool|`true`|已暂停/继续平铺。|
|`fullscreen`|bool|`true`|进入或退出工作区全屏放大。|
|`borrow`|bool|`true`|显示借用、归还及方向选择提示。|
|`layout`|bool|`true`|显示均衡和重置布局的操作反馈。|
|`position`|string|`"top"`|简短操作反馈的位置：`topLeading`、`top`、`topTrailing`、`leading`、`center`、`trailing`、`bottomLeading`、`bottom` 或 `bottomTrailing`。交互式应用窗口列表独立保持居中。|
|`size`|string|`"default"`|简短操作反馈的整体大小：`small`、`default` 或 `large`。交互式应用窗口列表保持固定大小。|
|`durationMs`|int|`900`|进入和退出动画之间完全可见的时长，单位毫秒。带后续提示时显示两倍时长。|

<a id="settingslayout"></a>
## `[settings.layout]`

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`gapInner`|int|`8`|相邻平铺窗口之间的像素间距。|
|`gapOuter`|int|`8`|平铺区域与屏幕边缘之间的像素间距。|
|`autoBalance`|string|`"none"`|选择添加或移除窗口时要自动均衡的方向。可选关闭（`none`）、行（`horizontal`）、列（`vertical`）或两个方向（`both`）。恢复的窗口保留已保存的比例。旧值 `true` 和 `false` 分别对应 `both` 和 `none`。|
|`splitType`|string|`"auto"`|添加窗口和重置布局时的分割方向。`auto` 根据可用空间的宽高比决定方向，`horizontal` 上下分行，`vertical` 左右分列。|
|`windowPlacement`|string|`"second"`|新分割中放置新窗口的一侧：`first`（上、左）或 `second`（下、右）。|
|`adaptToAppMinimumSizes`|bool|`false`|当应用无法缩小到平铺框大小时，在当前会话中自动调整分割比例。检测到的最小尺寸仅保留在内存中，不会写入 `config.toml`。|
|`appMinimumSizes`|table[]|`[]`|平铺和借用布局遵循的按应用最小窗口尺寸设置（`[[settings.layout.appMinimumSizes]]`）。每项包含 `bundleIdentifier` 以及可选的 `minWidth` 和 `minHeight`（单位为点）。|

```toml
[[settings.layout.appMinimumSizes]]
bundleIdentifier = "com.tinyspeck.slackmacgap"
minWidth = 760
```

<a id="balance-and-reset-layout"></a>
### 均衡和重置布局

**均衡**保留当前分割结构，均分行高和列宽。堆叠的窗口算作一个平铺区域，全屏放大的窗口不参与均衡。三个窗口横向并排时，宽度相同。如果左列有上下两个窗口，右列有一个窗口，两列各占一半宽度，左列的两个窗口均分高度。窗口间距和最小尺寸仍然生效。

**重置布局**按当前平铺顺序重新分割空间。有两个或更多区域时，第一个区域占一半可用空间，接下来依次将剩余空间对半分，最后一个区域占满余下的空间。每次分割的方向由 `splitType` 决定。两条命令都会保留窗口堆叠关系，也都不受 `autoBalance` 设置影响。

<a id="window-and-layout-restoration"></a>
### 窗口与布局恢复

即使启用自动均衡，重新进入工作区或恢复已保存的窗口时，也会保留手动调整的比例。新增窗口时仍应用自动均衡。

借用也使用同一份已保存布局。Tatami 会先加载布局，再接受可能将其覆盖为默认布局的窗口通知。因此重新启动后借用工作区时，仍能保留分割方向、比例和全屏放大状态。

Tatami 分别记住每个工作区的分割方向、比例和全屏状态。窗口关闭或陆续打开时，现有窗口会填满可用空间，同时保留缺失窗口的位置。重新打开的窗口可以回到这些位置。手动调整大小、重新排列或切换全屏等布局操作，会按当前窗口重新保存布局。

由 macOS 和各应用决定重新打开哪些窗口。Tatami 将记住的布局应用到这些窗口，不会自行重新打开文稿。以下 macOS 设置分别控制不同情况：

- **系统设置 → 桌面与程序坞**中的**退出应用程序时关闭窗口**：关闭此选项后，支持此功能的应用可以在下次启动时重新打开窗口。开启时，应用可能改为打开新窗口。
- 注销、重新启动或关机对话框中的**再次登录时重新打开窗口**：选中后，macOS 会在下次登录时重新打开应用和窗口。启用 Tatami 的**登录时启动**，或在登录后打开 Tatami，即可应用其布局。

Tatami 按应用和窗口顺序匹配布局位置，而不是按文稿名称。如果应用改变重新创建窗口的顺序，其他文稿可能占据原来保存的位置。新窗口也可以使用旧位置。工作区的**自动打开**设置用于启动应用，与 macOS 的文稿恢复相互独立。

<a id="settingsfocus"></a>
## `[settings.focus]`

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`mouseFollowsFocus`|bool|`false`|移动焦点、切换应用、窗口或工作区、关闭当前窗口、交换平铺位置、更改分割方向或切换全屏放大时，指针会移到聚焦的窗口。置顶和保持原样的窗口以实际位置为准。从程序坞或聚焦搜索激活应用时，指针会跟随 macOS 置前的窗口。点击、拖移（包括交换、分割和回到原位）、放大、缩小、均衡和重置布局时，指针留在原处。|
|`mouseHidesOnFocus`|bool|`false`|切换工作区时隐藏指针，直到鼠标移动。|
|`focusFollowsMouse`|bool|`false`|指针移动时聚焦其下方窗口。|
|`refocusOnClose`|bool|`true`|聚焦窗口关闭且应用已无窗口时，按最近使用顺序，把焦点移到工作区中剩下的窗口。|
|`focusFollowsMouseIgnoreFullscreen`|bool|`true`|在同一显示器内，不聚焦全屏或最大化窗口。移到其他显示器时，焦点仍会跟随。|
|`focusFollowsMouseDisableHotkey`|string|`"Alt"`|临时暂停焦点跟随鼠标的修饰键：`None`、`Alt`、`Cmd`、`Ctrl`、`Shift`。|

FFM 和 MFF 可跨显示器工作，无需移动工作区。开启 `focusFollowsMouseIgnoreFullscreen` 后，仅排除同一显示器内的全屏或最大化窗口。将指针移到其他显示器时，仍会聚焦该窗口。即使辅助功能位置尚未就绪，MFF 也会使用屏幕上的实际窗口位置。窗口已消失或不再是当前目标时，不会移动指针。

<a id="settingsswitching"></a>
## `[settings.switching]`

Tatami **在每台显示器上管理一个普通 macOS 桌面**。工作区在该桌面内切换应用和布局。你仍可使用其他 macOS 桌面及全屏。直接调用 Tatami 工作区时，目标显示器会切回受管理的桌面。

Tatami 启动后显示在菜单栏中。选择菜单中的“设置”即可打开主窗口。

每台显示器使用 Tatami 在本次运行中首次成功确认的普通 macOS 桌面。切换到其他桌面或 macOS 全屏时，会保留布局，并仅暂停该显示器的管理。直接选择工作区时，会先将目标显示器切回受管理的桌面，再激活工作区。该显示器其他普通桌面上的目标应用及共享应用窗口也会移到受管理的桌面，包括退出全屏后返回其他桌面的窗口。设为在所有桌面显示的窗口会保留该设置。该显示器上属于目标工作区或共享应用的全屏窗口会退出全屏；无关应用及其他显示器的全屏状态保持不变。应用焦点触发的自动切换和后台恢复不会切回桌面或退出全屏。如果 Tatami 在显示器全屏时启动，首次直接选择工作区时会使用该显示器的第一个普通桌面。桌面导航需要已配置的 macOS 桌面切换快捷键；使用后会恢复快捷键原来的启用状态。准备失败时，会停止工作区切换并报告失败。受管理的桌面被删除后，会在确认有效状态后采用当前仍存在的普通桌面。无法确认空间状态时，会保留布局和桌面对应关系。重新启动应用后会重新选择桌面。

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`loop`|bool|`true`|从最后一个工作区继续切换到第一个，反之亦然。|
|`skipEmpty`|bool|`false`|前后切换时跳过没有运行应用的工作区。|
|`followAppFocus`|bool|`true`|激活应用时，切换到该应用所属的工作区。每台显示器使用独立的 macOS 空间时，未固定到显示器的工作区会跟随应用接收键盘输入的显示器；直接使用工作区快捷键时，仍使用指针所在的显示器。|
|`cycleAcrossDisplays`|bool|`false`|在所有显示器间切换前后工作区，而非仅指针所在屏幕。键名为兼容而保留。|
|`recentAcrossDisplays`|bool|`true`|所有显示器共用最近工作区历史。目标已在其他显示器可见时，直接在那里聚焦，不移动它。设为 `false` 使用严格的逐显示器历史。|
|`switchToRecentWhenEmpty`|bool|`false`|活动工作区最后一个窗口关闭，且没有平铺窗口或该工作区专属置顶窗口时，切换到最近工作区。共享应用不计入，因为它们加入所有工作区。|
|`cycleSameAppWindows`|bool|`false`|前后窗口切换粒度。默认 `false` 按应用切换并恢复该应用最近窗口；`true` 遍历每个窗口，包括同一应用的多个窗口。活动工作区的平铺、置顶和保持原样窗口参与；借用时两侧平铺区域组成同一顺序。键名为兼容保留。|
|`includeSharedAppsInWindowSwitcher`|bool|`true`|在应用窗口切换器中包含共享应用。借用时，非平铺共享窗口与两侧平铺区域一起参与；`false` 在所有场景中排除共享应用。|
|`toggleBorrowOnRepeat`|bool|`true`|再次借用当前已借用的工作区时，会将其归还并恢复原布局。设为 `false` 时，改为调整借用位置。|
|`bringScratchpadToPointerDisplay`|bool|`true`|将在其他显示器借用的暂存区移到指针所在显示器，并恢复原工作区的布局。关闭后会保留当前位置，并提示其所在显示器。|
|`borrowDefaultEdge`|string?|_（未设置）_|默认借用停靠位置：`top`、`bottom`、`left`、`right`。未设置时等待 h/j/k/l 或方向键；工作区的 `borrowEdge` 会覆盖此值。|
|`borrowFraction`|double|`0.4`|借用区域沿分割轴占屏幕的比例（0.1…0.9），工作区的 `borrowFraction` 会覆盖此值。|

`bringScratchpadToPointerDisplay` 仅适用于已借用到其他显示器的暂存区。它会移动现有区域，而不会创建副本。已在其他位置显示的普通工作区会留在原处，Tatami 会提示其位置。同一显示器上的重复唤出仍由 `toggleBorrowOnRepeat` 决定：默认归还，关闭后重新停靠并聚焦。目标显示器上必须有当前主工作区。

暂存区会自动打开平铺应用；置顶和保持原样的应用不会加入借用区域。工作区激活期间的调用会等待激活结束，并保留调用时选择的显示器。较新的选择会取代待处理的焦点操作；睡眠、锁屏或 macOS 原生全屏期间，延迟结果不会移动焦点。

Tatami 运行期间，键盘窗口切换会为每个工作区分别记住最近的焦点顺序。短按并松开“下一个窗口”快捷键，即可返回上次使用的应用或窗口。按住修饰键可浏览列表，列表顺序保持不变，直到松开或取消。切换工作区或重新排列窗口不会清除该工作区的记录。窗口切换手势仍按布局顺序移动。

<a id="settingsgestures"></a>
## `[settings.gestures]`

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`enabled`|bool|`false`|识别配置的三指和四指触控板滑动。|
|`threshold`|double|`0.3`|触发操作所需的滑动距离，值越低越灵敏，保留两位小数。|
|`threeFinger`|table|左 → `nextWorkspace`，右 → `previousWorkspace`|三指向 `left`、`right`、`up`、`down` 滑动的操作，缺少的方向为 `none`。|
|`fourFinger`|table|所有方向 → `none`|四指向 `left`、`right`、`up`、`down` 滑动的操作。|

每个方向保存一个动作字符串。应用的嵌套菜单会自动写入稳定 UUID，是配置方案和工作区操作最方便的方式。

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

可用的固定动作字符串：

- **工作区：** `nextWorkspace`、`previousWorkspace`、`recentWorkspace`、`moveAppToNextWorkspace`、`moveAppToPreviousWorkspace`、`assignAppToRecentWorkspace`、`assignAppToNextWorkspace`、`assignAppToPreviousWorkspace`
- **焦点与显示器：** `focusNextDisplay`、`focusPreviousDisplay`、`focusLeft`、`focusRight`、`focusUp`、`focusDown`
- **窗口切换：** `cycleNextWindow`、`cyclePreviousWindow`
- **布局：** `growWindow`、`shrinkWindow`、`swapLeft`、`swapRight`、`swapUp`、`swapDown`、`toggleOrientation`、`toggleFullscreen`、`balanceLayout`、`resetLayout`
- **应用与平铺：** `toggleFloating`、`toggleSharedFloating`、`toggleTiling`、`toggleAppInWorkspace`、`toggleAppInSharedApps`。`floating` 保留为**置顶**的稳定配置标识符。
- **借用：** `borrowRecentWorkspace`、`borrowNextWorkspace`、`borrowPreviousWorkspace`、`dismissBorrow`
- **未绑定：** `none`

目标专用操作追加稳定标识符：`activateWorkspace:<workspace UUID>`、`assignAppToWorkspace:<workspace UUID>`、`borrowWorkspace:<workspace UUID>` 或 `activateProfile:<profile UUID>`。借用指定工作区要求其方案处于活动状态；激活或分配工作区则可以先切换到所属方案。

旧配置 `fingerCount = 3` 或 `4` 会自动迁移：该指数量的左右保留原有前后工作区行为，其他方向及指数量保持未绑定。

<a id="settingsmarker"></a>
## `[settings.marker]`

窗口角落的标记表示窗口当前的状态。双人图标表示共享应用。其他窗口遮住这个角落时，标记也会隐藏，直到该角落重新露出。

升级时，与旧默认色相同的标记颜色会自动更新为 Catppuccin Mocha 配色，其他已保存的颜色会保留。

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`fullscreenEnabled`|bool|`true`|在放大到占满工作区的窗口上显示圆点。|
|`fullscreenColorHex`|string|`"#89B4FA"`|全屏圆点颜色（`#RRGGBB`）。|
|`stackEnabled`|bool|`true`|为堆叠组中共用同一区块的窗口显示徽标。|
|`stackColorHex`|string|`"#A6E3A1"`|全应用堆叠颜色（`#RRGGBB`）。|
|`floatingEnabled`|bool|`true`|在设为“置顶”的窗口上显示圆点。|
|`floatingColorHex`|string|`"#FAB387"`|置顶圆点颜色（`#RRGGBB`）。|
|`borrowEnabled`|bool|`true`|借用可见时，为每个借来的窗口显示工作区图标。|
|`borrowColorHex`|string|`"#CBA6F7"`|借用标记颜色（`#RRGGBB`）。|
|`sharedEnabled`|bool|`true`|单独显示共享应用标记。|
|`sharedColorHex`|string|`"#94E2D5"`|共享应用标记颜色（`#RRGGBB`）。|
|`size`|double|`14`|圆点直径，单位点。借用标记绘制得更大，确保符号清晰。|
|`corner`|string|`"bottomTrailing"`|圆点所在窗口角落：`topLeading`、`topTrailing`、`bottomLeading`、`bottomTrailing`。|
|`hideOnHover`|bool|`true`|指针停在标记上时，暂时隐藏标记。|

<a id="settingsshortcuts"></a>
## `[settings.shortcuts]`

多数值为 skhd 风格字符串，省略键则不绑定。没有 `config.toml` 的新配置会加入[推荐默认值](#recommended-defaults)，所有快捷键都可重新录制或清除。例外是下方三个 `*Modifiers` 数组，用于每工作区的**按键**模型。

<a id="workspace-keys-switch--assign--borrow"></a>
### 工作区按键：切换、分配、借用

用 `keyEquivalent` 为每个工作区指定一个按键。搭配不同的修饰键可切换工作区、分配应用或借用工作区。[观看三种操作](https://tatami.pangmo5.dev/zh-Hans/#demo-workspace-keys)。

|键|类型|默认值|操作|
| --- | --- | --- | --- |
|`keyEquivalentModifiers`|string[]|`["ctrl", "alt"]`|切换到此工作区。|
|`assignModifiers`|string[]|`["ctrl", "alt", "shift"]`|将当前应用添加到此工作区并切换过来，保留原有分配。|
|`borrowModifiers`|string[]|`["ctrl", "alt", "cmd"]`|将此工作区借到当前工作区旁边。|

修饰键令牌为 `ctrl`、`alt`、`shift`、`cmd`。空数组禁用该动作的按键组合，避免单独按键截获输入。

如果已有的 TOML 文件没有某项修饰键列表，Tatami 会使用**默认值**一列中的组合。新设置则使用 `keyEquivalentModifiers = ["ctrl", "alt", "shift"]` 和 `assignModifiers = ["alt", "shift", "cmd"]`。参阅[推荐快捷键](#recommended-defaults)。

同样三种修饰键也用于**最近、下一个、上一个**目标，各目标有自己的按键。

|键|类型|说明|
| --- | --- | --- |
|`recentWorkspaceKey`|string?|最近工作区按键，与切换、分配或借用修饰键组合。|
|`nextWorkspaceKey`|string?|下一个工作区按键。|
|`previousWorkspaceKey`|string?|上一个工作区按键。|

要单独更改一个操作，请为它录入快捷键。该快捷键会优先于工作区按键与修饰键的组合。

- 每个工作区可指定 `activateShortcut`、`assignAppShortcut`、`borrowShortcut`，见下方工作区部分。
- **每个导航目标：** `switchTo{Recent,Next,Previous}Workspace`、`assign{Recent,Next,Previous}Workspace`、`borrow{Recent,Next,Previous}Workspace`，均使用 skhd 字符串。

工作区按键和显式快捷键只在所属方案内生效，不同方案可复用。全局快捷键仍与所有方案检查冲突，复制操作也会在保存到目标方案前验证所选更改。

如果设置了 `settings.switching.borrowDefaultEdge` 或工作区的 `borrowEdge`，借用时会直接在指定位置打开。否则松开修饰键，再按方向键或 H、J、K、L。这四个字母也能用作工作区按键，只有在等待选择位置时才表示方向。使用 `dismissBorrow` 归还工作区。

<a id="action-shortcuts"></a>
### 操作快捷键

|键|操作|
| --- | --- |
|`focusLeft` / `focusRight` / `focusUp` / `focusDown`|聚焦指定方向的平铺区域，在边缘可跨入借用区域。|
|`swapLeft` / `swapRight` / `swapUp` / `swapDown`|沿指定方向交换聚焦区域。|
|`resizeGrow` / `resizeShrink`|根据父级分割的左右或上下方向，扩大或缩小当前选中窗口的区域|
|`toggleOrientation`|切换聚焦平铺窗口的可见分割方向。全屏窗口保留已保存的位置；只有一个平铺窗口时不会改变。|
|`toggleFullscreen`|把聚焦窗口放大到整个工作区。|
|`balance`|保留当前分割结构，均分行高和列宽。|
|`resetLayout`|按当前平铺区域的顺序，依照 `splitType` 重新分割空间。已堆叠的窗口仍在一起。|
|`cycleNextWindow` / `cyclePreviousWindow`|在可见的 Tatami 工作区内切换应用或窗口。排除 Command-Tab 中无关的运行应用，也能跨越 Command-backtick 的单应用范围。|
|`moveToNextWorkspace` / `moveToPreviousWorkspace`|把聚焦应用移到前后工作区并跟随过去。|
|`dismissBorrow`|归还借用工作区，恢复主工作区占满屏幕。|
|`focusNextDisplay` / `focusPreviousDisplay`|聚焦前后显示器的活动工作区，到边缘后循环。|
|`toggleFloating`|让聚焦应用在当前工作区置顶，需要时加入该工作区。再次执行恢复平铺。|
|`toggleSharedFloating`|让聚焦应用在所有地方置顶，需要时加入共享应用。关闭后变为共享*平铺*，用 `toggleAppInSharedApps` 移除成员关系。|
|`toggleFocusedAppInActiveWorkspace`|已分配到当前工作区的应用会被移除。否则会从当前配置方案的其他工作区移到这里。|
|`toggleAppInSharedApps`|把聚焦应用加入共享应用，在每个工作区平铺；已共享则移除。|
|`toggleSpaceActivated`|暂停或恢复所有显示器上的自动平铺。仍可切换工作区。|

<a id="recommended-defaults"></a>
### 推荐默认值

新配置推荐使用以下组合。窗口操作用 `⌃⌥`，切换工作区用 `⌃⌥⇧`，分配应用用 `⌥⇧⌘`，借用工作区用 `⌃⌥⌘`。可在设置中更改或清除。

现有配置保留均衡快捷键，重置布局的快捷键留空。要使用推荐的快捷键，请在**设置 → 平铺 → 移动与调整大小**中录入 `⌃⌥R`，或在 `[settings.shortcuts]` 下添加 `resetLayout = "ctrl + alt - r"`。

|操作|快捷键|
| --- | --- |
|向左、下、上、右聚焦|`⌃⌥H` · `⌃⌥J` · `⌃⌥K` · `⌃⌥L`|
|向左、下、上、右交换|`⌃⌥←` · `⌃⌥↓` · `⌃⌥↑` · `⌃⌥→`|
|放大、缩小|`⌃⌥=` · `⌃⌥-`|
|切换方向|`⌃⌥S`|
|切换全屏|`⌃⌥⏎`|
|均衡|`⌃⌥E`|
|重置布局|`⌃⌥R`|
|切换到前后窗口|`⌥⇥` · `⌥⇧⇥`|
|切换置顶状态|`⌥⌘⏎`|
|切换共享置顶状态|`⌥⇧⌘⏎`|
|切换平铺暂停|`⌃⌥⇧⌘Z`|
|切换应用的工作区归属|`⌃⌥/`|
|切换应用的共享状态|`⌃⌥⇧/`|
|把应用移到前后工作区|`⌃⌥⇧[` · `⌃⌥⇧]`|
|聚焦前后显示器|`⌃⌥⇧←` · `⌃⌥⇧→`|
|归还借用工作区|`⌃⌥⌘/`|
|最近、下一个、上一个工作区按键|`\` · `.` · `,`|

工作区的**切换、分配、借用**将上面的修饰键与每个工作区按键，以及最近、前后按键组合使用。

<a id="sharedapps"></a>
## `[[sharedApps]]`

这里的应用加入**每个**工作区。`layout` 可为 `tiled`（默认，参与平铺）、`floating`（**置顶**，通过镜像在所有区域上方显示）或 `unmanaged`（**保持原样**，保留成员关系但不移动、平铺或镜像）。可选 `autoOpen`（bool，默认 `false`）在激活工作区且没有屏幕内窗口时启动或重开应用；`iconPath` 是自动写入的管理用字符串，不应手动设置。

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

置顶不需要关闭 SIP。Tatami 用 ScreenCaptureKit 把窗口镜像到置顶面板，需要**屏幕录制**权限（设置 → 通用 → 权限）。应用本身获得焦点时隐藏镜像并停止捕获。`unmanaged` 不操作实际窗口，无需该权限。

使用多台显示器时，每个共享应用的平铺窗口都只归属一台显示器。Tatami 根据窗口与完整屏幕范围的重叠面积选择显示器；面积相同时，保留原来的归属。调整显示器排列或分辨率后，如果窗口留在所有屏幕之外，会将它归到最近的已连接显示器，以便重新平铺。实际平铺仍使用避开菜单栏和程序坞的可用区域。隐藏窗口的位置仍在已连接屏幕内时，不会仅因能读取位置就将其添加为新平铺窗口。无法获取位置信息时，保留原来的归属。

将共享应用的平铺窗口拖到其他显示器，可将它插入该显示器主工作区中某个平铺窗口的上、下、左或右侧。主工作区为空时，会成为第一个平铺窗口。借用区块不能作为目标。跨显示器拖放不会交换位置；同一树内拖到中央仍会交换。在窗口关闭或该显示器断开前，会保留选择的显示器归属，应用恢复旧位置也不会撤销移动。

可在**工作区 → 共享应用**中编辑平铺、置顶或保持原样。

在工作区或**共享应用**设置中创建**堆叠组**，并选择一个或多个应用。所选应用的现有和新建平铺窗口会在每台显示器的工作区中共用一个平铺区块。移除组时，仅拆分自动合并的区块。命名组会在组列表、窗口徽标和窗口切换中使用同一种颜色。

每个应用在同一个工作区或共享应用范围内只能加入一个组。展开**其他组中的应用**即可移动应用。更改在保存时生效。设备端 Apple 智能可用时，会根据所选应用的名称和软件包信息建议活动名称。

开启**将已分配的应用堆叠在一起**后，工作区内已分配的平铺应用共用一个区块。关闭即可恢复使用工作区内自定的堆叠组。置顶和保持原样设置仍然生效。

在工作区内拖动会移动整个堆叠区块。将共享窗口拖到另一台显示器时，只移动选中的窗口。如果目标已有匹配的组，该窗口会加入其中。

工作区的组使用 `[[profiles.workspaces.stackGroups]]`，共享组在顶层使用 `[[sharedStackGroups]]`。要组合所有已分配的平铺应用，请在工作区中设置 `stackAllAssignedApps = true`。

```toml
[[sharedStackGroups]]
id = "67CF7EF3-9976-4CD9-B5E3-2A42C0ABB955"
name = "Reference"
bundleIdentifiers = ["com.apple.Music", "com.example.Reader"]
```


旧 `[[floatingApps]]` 配置在首次读取时自动迁移，每项变为 `layout = "floating"` 的共享应用。1.4 之前的 `floating` bool 也会迁移：`true` → `floating`，否则为 `tiled`。

<a id="hooks"></a>
## `[[hooks]]`

Tatami 发布以下事件时，钩子运行程序：

- `tatamiLaunched`：启动确定活动方案后，每个进程发送一次，传入该方案，不包含 `previousProfile`、`workspace`、`display`。同一进程中后来添加的钩子不会重放此事件。
- `profileChanged`：活动配置方案发生变化。启动时不包含 `previousProfile`。
- `workspaceActivated`：工作区激活已在显示器上发布可见状态，失败或超时不会发送。
- `hud`：已发布简短操作反馈，包含发送给 Tatami 的准确本地化标题、SF Symbol、可选副标题、持续时间、位置、大小和可选目标显示器，供 SketchyBar 等外部界面显示相同反馈。

启动时的 `tatamiLaunched` 和 `profileChanged` 是两个独立事件。根据需要，可以只监听 Tatami 启动或配置方案变化，也可以同时监听两者。

在**设置 → 钩子**中管理钩子。可执行文件、各参数、工作目录、超时和环境变量分别输入，写入下文相同的 `[[hooks]]` 项，因此直接编辑 `config.toml` 仍完整受支持并实时生效。

**运行测试**验证当前编辑草稿，并用示例事件执行一次，不新增或更新钩子，也不写入 `config.toml`。要保留草稿，请另外选择**保存**。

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

|键|类型|默认值|说明|
| --- | --- | --- | --- |
|`id`|string|_（必填）_|唯一诊断标识符，使用 ASCII 字母、数字、`.`、`_` 或 `-`，最长 64 个字符。|
|`event`|string|_（必填）_|`tatamiLaunched`、`profileChanged`、`workspaceActivated` 或 `hud`。|
|`enabled`|bool|`true`|是否运行该钩子。禁用的钩子仍会显示在 `tatami hook list` 中。|
|`command`|string[]|_（必填）_|可执行文件后接参数，每个元素是一个 argv 值。|
|`timeoutMs`|int|`5000`|运行时间上限为 100 至 300000 毫秒。|
|`workingDirectory`|string?|Tatami 配置目录|绝对路径，或以 `~/` 开头的路径。|
|`environment`|table|`{}`|添加到应用继承环境中的值，下方 Tatami 上下文值优先。|

Tatami 直接执行 `command`，不启动 shell、不拆词、不解释引号或展开变量。编辑器中 `command[0]` 是执行文件，每个参数行对应一个 argv。需要 shell 时明确使用 `command = ["/bin/zsh", "-lc", "your pipeline"]`；fish 使用 `which fish` 返回的路径，按 `command = ["/opt/homebrew/bin/fish", "-c", "command ls"]` 分开参数。事件 JSON 通过 stdin 发送。包含 `/` 的执行文件按路径处理并展开开头的 `~/`；裸名称从应用继承的 `PATH` 查找。Finder 启动时，绝对执行路径最可预测。

每个钩子通过 stdin 接收一个带版本的 JSON，包含 `schemaVersion`、`event`、`occurredAt`、`profile`，以及适用时的 `previousProfile`、`workspace`、`display`、`hud`。`hud` 对象包含 `title`、`symbolIconName`、`subtitle`、可选的 `subtitleSymbolIconName`、`durationMs`、`position`、`size`。能识别屏幕时，HUD 事件携带解析后的 `display`；工作区链按受影响显示器分别发送该屏幕的工作区反馈。`durationMs` 是完全可见的停留时间，外部界面另加进入退出动画。还会设置以下便利变量：

- `TATAMI_HOOK_ID`, `TATAMI_HOOK_EVENT`
- `TATAMI_PROFILE_ID`, `TATAMI_PROFILE_NAME`
- 工作区事件包含 `TATAMI_WORKSPACE_ID`、`TATAMI_WORKSPACE_NAME`、`TATAMI_WORKSPACE_KIND`。
- 已知显示器时包含 `TATAMI_DISPLAY_UUID`、`TATAMI_DISPLAY_NAME`。
- `hud` 事件包含 `TATAMI_HUD_TITLE`、`TATAMI_HUD_SYMBOL_ICON_NAME`、`TATAMI_HUD_SUBTITLE`、`TATAMI_HUD_SUBTITLE_SYMBOL_ICON_NAME`、`TATAMI_HUD_DURATION_MS`、`TATAMI_HUD_POSITION`、`TATAMI_HUD_SIZE`。可选值不存在时省略，不设为空字符串。

例如 SketchyBar 桥接可订阅 `event = "hud"`，将 `command` 指向把 `TATAMI_HUD_*` 变量转发给自定义事件的小脚本。stdin 也提供 JSON，需要结构化可选字段时无需解析环境变量约定。钩子自身的失败或恢复反馈不会再次发布为 `hud`，以防失败钩子递归启动自己。

stdout 和 stderr 各限 64 KiB。非零退出、信号、启动错误、输出过量或超时会显示在问题列表，并在启用时写入调试日志，不回滚或阻塞方案、工作区变化。命令运行于独立进程会话；超时或退出时先请求正常终止，再强制结束剩余后代，包括 shell 后台任务组。钩子不能自行脱离为新会话。同一 `id` 仍运行时，新事件独立执行，只有最新调用更新当前问题；修改、禁用或删除会取消旧定义的执行并清除问题。

<a id="profiles-and-workspaces"></a>
## `[[profiles]]` 与工作区

配置方案将多个工作区归为一组。切换配置方案时，Tatami 会重新排列各显示器上的窗口。也可以在连接或断开显示器时自动切换。

当前配置方案、各显示器的工作区历史记录，以及所有显示器上工作区的使用顺序都保存在 `profile-session.json` 中。此文件与 `config.toml` 位于同一目录。切换工作区不会改写 `config.toml`。

如果上次使用的配置方案没有显示器条件，或条件仍然满足，Tatami 启动时会恢复这个方案。否则会根据当前连接的显示器选择最合适的配置方案。如果没有符合条件的方案，则打开列表中的第一个。

要从其他配置方案复制设置，先打开接收设置的配置方案，再点按来源方案名称旁的“复制自…”。Tatami 会比较同名工作区。查看差异后，只勾选需要的更改。

如果只想复制到一个工作区，请打开目标工作区的详情，选择“从其他工作区复制…”。预览中也会列出固定到哪台显示器。要保留当前的显示器设置，请取消勾选这一项。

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

配置方案字段：

|键|类型|说明|
| --- | --- | --- |
|`id`|UUID|稳定标识符。|
|`name`|string|显示名称。|
|`symbolIconName`|string?|侧边栏、菜单栏和切换反馈中的方案 SF Symbol，省略时使用 `rectangle.stack`。|
|`shortcut`|string?|切换到此方案的 skhd 风格快捷键。|
|`autoActivation`|table?|显示器符合下方条件时自动激活，省略则仅手动。表存在但无条件时匹配任何配置。|
|`workspaceChains`|table[]|关联要在不同显示器上同时打开的工作区。切换时才决定显示位置。不使用工作区链时可省略。|

**`[profiles.autoActivation]`：** 所有键均可选，以 AND 组合。多个匹配时选最具体的：`exactly` 高于 `contains`，条件越多越优先，相同时选择排列更前的方案。

|键|类型|说明|
| --- | --- | --- |
|`displayCount`|string?|已连接显示器数量：`"==1"`、`">=2"`、`"<=1"`。|
|`whenConnected`|string[]?|必须连接的显示器（`"<uuid>::<name>"` 或 `"<name>"`）。|
|`whenConnectedMatch`|string|默认 `"contains"` 要求列表中的显示器存在，允许额外显示器；`"exactly"` 要求连接集合与列表完全相同。|
|`whenDisconnected`|string[]?|必须断开的显示器。|

用 `[[profiles.workspaceChains]]` 关联同一配置方案中至少两个不同的普通工作区。选择其中任一个即可启动工作区链。按优先级列出 UUID，工作区改名后仍可保持关联。每个工作区只能加入一条链。

Tatami 先按固定位置、指针和最近工作区的常规规则，为选中的工作区预留显示器。其余工作区先打开，选中的工作区最后打开，以保留键盘焦点。自动打开的工作区不会触发其他链。

Tatami 按 `workspaceIds` 的顺序安排其余工作区。如果固定的显示器未连接或已被占用，就会跳过该工作区。未固定显示器时，会从指针所在的屏幕开始查找空闲屏幕。工作区可以多于显示器。

将已固定的工作区加入 `dynamicWorkspaceIds`，就能在随其他工作区一起打开时使用空闲屏幕。单独选中它时，仍在原来固定的显示器上打开。

安排好工作区链后，如果还有空闲屏幕，Tatami 会依次查找最近用过的工作区、固定在该屏幕上的工作区，以及未固定且尚未使用的工作区。如果某个工作区不存在或同时属于两条链，相关链会保留在列表中，修复后才能运行。

工作区链字段：

|键|类型|说明|
| --- | --- | --- |
|`id`|UUID|稳定链标识符，在配置方案内必须唯一。|
|`name`|string?|设置中显示的可选名称，不影响激活。|
|`workspaceIds`|UUID[]|列出至少两个不同的普通工作区 ID。多个工作区需要同一台显示器时，排在前面的优先。|
|`dynamicWorkspaceIds`|UUID[]?|从 `workspaceIds` 中选出联动打开时可使用下一台空闲显示器的 ID。可省略。|

工作区字段：

|键|类型|说明|
| --- | --- | --- |
|`id`|UUID|稳定标识符。|
|`name`|string|显示名称。|
|`symbolIconName`|string?|菜单栏和侧边栏使用的 SF Symbol。|
|`kind`|string|`normal`（默认）或 `scratchpad`。暂存区**仅供借用**，排除普通切换，不单独激活，借到其他工作区旁边时自动打开应用。|
|`excludeFromCycle`|bool|设为 `true` 时，下一个/上一个工作区切换（以及移至、分配到或借用相邻工作区的操作）会跳过此工作区。你仍可通过快捷键、菜单或 CLI 直接激活它，且它仍可出现在最近工作区中。默认为 `false`。|
|`keyEquivalent`|string?|填写一个按键名称，例如 `3` 或 `delete`。与 `[settings.shortcuts]` 中的修饰键组合，即可切换工作区、添加应用或借用工作区。留空可停用当前工作区的这些组合键。|
|`activateShortcut`|string?|切换组合的显式覆盖。|
|`assignAppShortcut`|string?|分配组合的显式覆盖：添加聚焦应用，保留其他成员关系并切换到此处。|
|`borrowShortcut`|string?|借用组合的显式覆盖。|
|`borrowEdge`|string?|覆盖此工作区的默认借用边缘：`top`、`bottom`、`left`、`right`。省略则使用 `settings.switching.borrowDefaultEdge`，其也未设置时选择方向。|
|`borrowFraction`|double?|覆盖此工作区借用区域的大小（0.1…0.9），省略使用 `settings.switching.borrowFraction`。|
|`appToFocusBundleId`|string?|激活时聚焦的已分配应用包 ID，省略则使用最近应用。|
|`displayHint`|string?|用 `"<uuid>::<name>"` 或 `"<name>"` 固定到显示器。省略则在鼠标所在屏幕打开，固定显示器缺失时回到主屏。动态工作区离开后，原显示器按自身历史补位，只能使用固定到该屏幕的工作区，或未被其他屏幕使用的动态工作区。不会拉入固定到已断开显示器的工作区；无候选时保持空白。|

同一应用可以注册到多个工作区。即使应用显示在其他显示器上，也优先放到最后激活的工作区，注册信息保持不变。其他窗口留在原工作区；没有窗口剩余时，从该显示器的工作区历史中查找替代项。自动显示的替代工作区不会将应用抢回。

此优先权作用于已注册应用的窗口，不用于将单个文档分配到不同工作区。共享应用不受影响，仍会加入每个工作区。优先权在 Tatami 运行期间跟踪，应用归属本身不会跨重启保存。已保存的工作区布局和显示器历史记录会单独持久化。

应用分配字段：

|键|类型|说明|
| --- | --- | --- |
|`bundleIdentifier`|string|应用包 ID。|
|`name`|string|显示名称。|
|`autoOpen`|bool|激活工作区时启动应用，关闭窗口后重新进入时再次打开。|
|`layout`|string|`tiled`（**平铺**）、`floating`（**置顶**，不平铺，以镜像置于上方）或 `unmanaged`（**保持原样**，保留位置和成员关系，无平铺、镜像或屏幕录制）。从 1.4 前的 `floating` bool 迁移。|
|`iconPath`|string?|自动写入的应用图标缓存路径，不应手动设置。|
