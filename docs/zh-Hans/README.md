<!-- LANGUAGE-LINKS:START -->
[English](../../README.md) · [한국어](../ko/README.md) · [日本語](../ja/README.md) · [简体中文](README.md) · [繁體中文](../zh-Hant/README.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami"></a>
# Tatami <img src="../../Resources/Marketing/app-icon.png" align="right" height="128" />

[![最新版本](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest) [![下载](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest) ![macOS 14 或更新版本](https://img.shields.io/badge/macOS-14%2B-blue) [![许可证：AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](../../LICENSE)

一款 macOS 原生工作区管理器，使用 BSP 自动平铺窗口。

按一次快捷键，编辑器、终端和预览就回到原位。想看一眼消息？把聊天工作区借到旁边。

每个工作区都会记住窗口的排列方式。Tatami 得名于拼合起来铺满房间的榻榻米（畳）。可用快捷键或触控板手势操作，继续使用调度中心，并保持系统完整性保护（SIP）开启。

<a id="see-tatami-in-action"></a>
## 看看 Tatami 的实际操作

[![借用聊天工作区，修改并检查海报](../../web/media/zh-Hans/tour.jpg)](https://tatami.pangmo5.dev/zh-Hans/#demo)

初次使用 Tatami？不妨先看看[如何用 AI 创建第一个工作区](https://tatami.pangmo5.dev/zh-Hans/#demo-ai-start)。也可以[按任务查看演示](https://tatami.pangmo5.dev/zh-Hans/#workspaces)，展开视频下方的**步骤与快捷键**，直接跳到感兴趣的步骤。

使用 macOS 虚拟机中的 Tatami 实际录制。应用、内容和快捷键均为示例。

<details>
<summary>设置与引导设置截图</summary>

<p align="center">
  <img src="../../Resources/Marketing/screenshots/zh-Hans/overview.png" alt="Tatami 设置、借用的便笺和引导设置中的工作区草稿" width="100%">
</p>

<p align="center"><sub><a href="../../Resources/Marketing/screenshots/zh-Hans/welcome.png">欢迎预览</a> ·
<a href="../../Resources/Marketing/screenshots/zh-Hans/guided-setup.png">引导设置</a> ·
<a href="../../Resources/Marketing/screenshots/zh-Hans/workspaces.png">工作区</a> ·
<a href="../../Resources/Marketing/screenshots/zh-Hans/borrow.png">借用</a></sub></p>

</details>

<a id="why-tatami"></a>
## 为什么选择 Tatami？

一个工作区可以只放一个编辑器。如果你交替使用两个浏览器，可以用堆叠组在同一位置切换。写作时需要一直看预览，就把它放在编辑器旁边。

查资料和审查代码都要用同一个浏览器？可以把它同时添加到两个工作区。只想查一下资料时，借用浏览器所在的工作区，用完再归还。

给每个工作区分配一个按键。演示中用 `3` 表示聊天工作区，搭配不同的修饰键即可执行不同操作。

|操作|演示快捷键|效果|
| --- | --- | --- |
|切换|`⌃⌥⇧3`|打开聊天工作区并恢复其布局。|
|借用|`⌃⌥⌘3`|将聊天工作区借到编辑器旁边，用完归还。|
|分配|`⌥⇧⌘3`|将当前应用添加到聊天工作区并切换过去。应用仍保留在原来的工作区中。|

[对比这三种操作](https://tatami.pangmo5.dev/zh-Hans/#demo-workspace-keys)。在**设置 → 工作区按键**中更改修饰键。如果借用时询问位置，请按方向键选择。[快捷键指南](CONFIGURATION.md#settingsshortcuts)

> [!NOTE]
> Tatami 在每台显示器的一个 macOS 桌面内管理窗口。切换工作区会改变此桌面上的应用和布局。你仍可以前往其他桌面或使用系统全屏。
>
> 切换到其他桌面时，Tatami 只暂停管理该显示器，并保留布局。主动选择工作区时，会把其中的应用和共享应用带回受管理的桌面。这些应用可能会在该显示器上退出系统全屏。随焦点自动切换时不会执行这些操作。

<a id="why-i-built-tatami"></a>
## 我为什么开发 Tatami

我喜欢 yabai 的速度，但当时有些我想用的功能需要关闭部分 SIP 保护。我常用调度中心，当时的 AeroSpace 不太适合我的习惯。后来我用 FlashSpace 切换应用组合，用 Rectangle 排列窗口。

[参与 FlashSpace 的开发](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5)时，我[提议把窗口布局与工作区关联起来](https://github.com/wojciech-kulik/FlashSpace/discussions/9)。维护者希望把平铺交给其他工具。我还是想用一个快捷键找回应用和原来的布局，于是开发了 Tatami。

<a id="features"></a>
## 主要功能

<a id="workspaces"></a>
### 工作区

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-workspaces" title="观看视频"><img align="right" src="../../web/media/zh-Hans/workspaces.jpg" alt="切换任务再返回" width="160"></a>

- **按任务组合应用**　编程和写作可以用同一个编辑器，两个工作区分别保留各自的布局。
- **切换工作区**　用快捷键或触控板手势切换工作区，也可以直接返回刚才的工作区。
- **触控板手势**　为三指或四指轻扫的每个方向分配操作，也可以直接切换到常用的工作区或配置方案。
- **自定义快捷键**　最近、下一个和上一个工作区也用同样的修饰键。每个操作都可单独设置快捷键。
- **切换方式**　可以从最后一个工作区回到第一个、跳过空工作区，或在切换应用时自动切换工作区。
- **自动打开应用**　选择进入工作区时要打开的应用。即使关闭了窗口，下次回来时也能重新打开。
- **各显示器上的工作区**　把工作区固定到指定显示器，或在指针所在的屏幕上打开。重新启动 Tatami 后，每台显示器仍记得当前和上次使用的工作区。切换到上一个或下一个工作区时，可以只在当前显示器上切换，也可以跨显示器切换。返回最近使用的工作区时，范围可以单独设置。
- **工作区链**　关联同一配置方案内的工作区。焦点留在选中的工作区，其他工作区按优先级在指定或下一台空闲显示器上打开。
- **跨显示器移动**　将键盘焦点移到另一台显示器，或把当前应用移到其他工作区。
- **共享应用**　把日历等常用应用加入所有工作区。
- **在两台显示器上使用同一个应用**　如果两个工作区都有这个应用，主动选择的工作区会接管它的窗口。其他应用保留原位。空出的显示器使用自己的工作区历史记录。

<br clear="right">

<a id="window-tiling-bsp"></a>
### 窗口平铺（BSP）

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-tiling" title="观看视频"><img align="right" src="../../web/media/zh-Hans/tiling.jpg" alt="再开一个窗口" width="160"></a>

- **自动平铺（BSP）**　打开新窗口时，Tatami 会拆分指定的目标区域或当前焦点所在的区域。如果两者都没有，就选择拆分次数最少的区域。
- **堆叠组**　将相关窗口放在同一平铺区域，即使它们来自不同应用。切换窗口时，同组窗口会以相同颜色标识。[观看示例](https://tatami.pangmo5.dev/zh-Hans/#demo-stack-groups)
- **窗口角标**　打开角标，区分堆叠、共享、借用、置顶或已放大的窗口。
- **键盘操作**　使用推荐的快捷键时，按住 `ctrl + alt`，再按 `h`、`j`、`k` 或 `l` 移动焦点，按方向键交换位置，按 `=` 或 `-` 调整当前区域的大小。
- **窗口切换列表**　轻按快捷键即可切换。按住修饰键，可以查看指针所在屏幕上的应用和窗口。查看各窗口的状态后，用键盘或指针选择。也可以在列表中显示共享应用。
- **放大和分割方向**　让一个窗口占满工作区，或改变分割方向。
- **编辑布局**　在编辑器中旋转或镜像布局。**均衡布局**保留分割结构，均分行高和列宽。**重置布局**按当前平铺区域的顺序重新分割空间。两种操作都会保留堆叠的窗口。
- **拖动排列**　把标题栏拖到另一个窗口中央可以交换位置，拖到边缘可以插入。拖动分隔线调整比例。
- **保留布局**　切换工作区、重新启动 Tatami 或唤醒 Mac 后，各工作区仍保留原来的分割方向和比例。
- **间距**　分别调整窗口之间的间距和屏幕边缘的留白。

<br clear="right">

<a id="profiles"></a>
### 配置方案

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-profiles" title="观看视频"><img align="right" src="../../web/media/zh-Hans/profiles.jpg" alt="切换配置方案" width="160"></a>

- **按使用场景分组**　为每个配置方案分别设置工作区、应用和快捷键，一次切换整套设置。
- **切换配置方案**　从菜单栏选择配置方案或按下快捷键，Tatami 就会重新排列各显示器上的窗口。重新启动后仍会记住选中的配置方案。
- **显示器连接规则**　根据显示器数量或指定显示器的连接与断开自动切换配置方案。优先级相同的规则重叠时，Tatami 会提醒你。
- **配置方案图标**　选择一个 SF Symbol，显示在边栏、菜单栏以及切换配置方案时的提示中。
- **复制已有设置**　选择“复制自…”或“复制”即可预览结果。应用更改前，选出要保留的工作区、应用、设置和已保存的布局。

<br clear="right">

<a id="borrow-compose-two-workspaces"></a>
### 借用：组合两个工作区

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-borrow" title="观看视频"><img align="right" src="../../web/media/zh-Hans/borrow.jpg" alt="临时借用聊天工作区" width="160"></a>

借用只会带来设为“平铺”的窗口，不包括“置顶”和“保持原样”的窗口。如果工作区已在另一台显示器上打开，Tatami 会告诉你它的位置。暂存区则可以跟随指针移到其他屏幕。

- **并排使用**　把另一个工作区借到屏幕上方、下方、左侧或右侧。两边的窗口分别在各自的区域内排列。
- **调整借用窗口的大小**　在借来的工作区中调整窗口大小，归还后仍会保留新的比例。
- **选择位置**　提示选择借用位置时，松开修饰键，再按 `h`、`j`、`k`、`l` 或方向键选择位置。按 `esc` 取消。可以为所有工作区或单个工作区设置默认位置和大小。
- **在两边切换窗口**　两边平铺的窗口会出现在同一份切换列表中。可以从中选择窗口，也可以按方向移动焦点。开启 MFF 后，指针也会跟着移动。直接选择借来的工作区会切换过去。默认情况下，再按一次借用快捷键即可归还。
- **识别借用的窗口**　在借用的窗口上显示工作区图标，方便区分两组窗口。
- **暂存区**　把临时要用的清单或终端放在暂存区。暂存区不参与普通工作区切换，只能借到其他工作区旁边。借用时会自动打开设为平铺的应用。
- **移到指针所在的屏幕**　在另一台显示器上再次调用暂存区时，原来的窗口会移到指针所在的屏幕，第一台显示器则恢复原来的布局。关闭此选项即可让暂存区留在原位。

<br clear="right">

<a id="always-on-top"></a>
### 置顶

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-shared" title="观看视频"><img align="right" src="../../web/media/zh-Hans/shared.jpg" alt="跨工作区查看状态" width="160"></a>

- **选择显示范围**　可以只在一个工作区置顶窗口，也可以将应用添加到共享应用，在所有工作区置顶。
- **屏幕录制权限**　Tatami 使用 ScreenCaptureKit 将窗口的实时画面显示在其他应用上方。点击和拖动都作用于原窗口。无需关闭系统完整性保护（SIP）。
- **窗口前后顺序**　多个窗口同时置顶时，最近使用的窗口排在最前面。
- **保持原样**　保留窗口的位置和大小。应用仍能随工作区自动打开，也能在指针移入时获得焦点，或从窗口切换列表中选取。此模式无需屏幕录制权限。

<br clear="right">

<a id="focus--cursor"></a>
### 焦点与指针

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-focus" title="观看视频"><img align="right" src="../../web/media/zh-Hans/focus.jpg" alt="焦点与指针" width="160"></a>

- **指针和键盘焦点**　开启 FFM 后，可以直接在指针所在的窗口中输入。开启 MFF 后，切换窗口时指针也会跟着移动。置顶窗口（包括置顶的共享应用）和设为“保持原样”的窗口也支持此操作。
- **关闭窗口后**　焦点会回到仍然打开的窗口中最近使用的那一个。
- **隐藏指针**　切换工作区时可以隐藏指针。

<br clear="right">

<a id="interface--config"></a>
### 界面与配置

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-cli" title="观看视频"><img align="right" src="../../web/media/zh-Hans/cli.jpg" alt="从终端开始工作" width="160"></a>

- **界面语言**　Tatami 使用你在 macOS 中为它设置的语言，支持英语、韩语、日语、简体中文和繁体中文。
- **菜单栏**　显示当前工作区的名称或图标，也可以同时显示配置方案的名称或图标。
- **操作反馈**　切换工作区或配置方案时，操作结果会显示在相应屏幕上。添加应用、排列窗口、置顶或借用工作区时也会显示提示。有九个位置和三种大小可选，还可以通过钩子将相同内容发送给其他工具。
- **工作区图标**　为每个工作区选择 SF Symbol。
- **在应用内设置**　可直接在应用中配置快捷键、显示器规则和钩子，无需打开配置文件。
- **搜索设置**　在设置中按 Command-F。可以搜索名称、说明、已分配的快捷键或 FFM、MFF 等缩写。选择结果后会跳到对应设置并突出显示。
- **快捷键写法**　按 skhd 格式填写快捷键，例如 `ctrl + alt - h`。
- **TOML 配置文件**　配置文件的默认位置是 `~/.config/tatami/config.toml`。Tatami 支持 XDG 路径，部分设置保存后立即生效。
- **编辑钩子**　在**设置 → 钩子**中管理响应应用事件和操作反馈的钩子。为每个钩子设置可执行文件、参数、环境变量、工作目录和超时时间。暂时不用时可以停用。
- **用 CLI 自动化**　在脚本中使用 `tatami workspace activate <workspace>` 和 `tatami workspace list` 等命令。
- **更新渠道**　选择只接收稳定版，或同时试用每夜版。更新由 Sparkle 处理。

<br clear="right">

<a id="guided-setup"></a>
### 引导设置

<a href="https://tatami.pangmo5.dev/zh-Hans/#demo-guided-setup" title="观看视频"><img align="right" src="../../web/media/zh-Hans/guided-setup.jpg" alt="用示例窗口试一试" width="160"></a>

选择“创建工作区”。初次设置时，AI 选项已展开。如果已经分配了应用，可以先查看当前配置，需要新建议时再展开“获取 AI 工作区建议”。

选择常用应用后，Tatami 会显示更多相关标签。还可以在备注中写下自己的习惯，例如“编辑器和预览要并排显示，聊天消息只需偶尔查看”。

如果已安装 Codex、Claude Code 或 Antigravity 的 CLI，选择对应的工具即可直接请求草稿。想沿用之前的对话内容，可以把提示词粘贴到该对话中，再将回复粘贴回 Tatami。

[查看通过 Codex CLI 获取草稿的过程](https://tatami.pangmo5.dev/zh-Hans/#demo-ai-start)。视频使用真实的 CLI 和本地测试服务器预先准备的回复。你也可以[从已有对话中导入回复](https://tatami.pangmo5.dev/zh-Hans/#demo-ai-draft)，或在支持的 Mac 上使用 Apple 智能。

要[手动配置工作区](https://tatami.pangmo5.dev/zh-Hans/#demo-first-workspaces)，请展开“改为手动配置”。如果已有配置，请选择“自定义工作区”。在每个工作区中点按“添加应用”，先各放一个应用就可以。

示例窗口只在引导设置内移动。用自己的窗口练习前需要确认并允许辅助功能访问。开始后，Tatami 可以打开或隐藏应用、排列窗口。对工作区和快捷键的更改会即时保存。

提示词可能包含应用名称、套装 ID、用途、显示器名称、可用屏幕尺寸、窗口数量和大小，以及你选择的标签和输入的备注。选择具体应用可以缩小范围。

Tatami 不会为生成提示词而采集窗口标题或截屏。CLI 可能将提示词发送给服务提供商。若想先检查内容，可以复制提示词，阅读后再粘贴到对话中。

<br clear="right">

<a id="requirements"></a>
## 系统要求

- macOS 14.0 或更新版本
- Tatami 需要“辅助功能”权限才能移动窗口、调整大小和切换焦点。在 Tatami 的“设置 → 通用 → 权限”中授权。
- 只有使用“置顶”时才需要在同一位置允许“屏幕录制”。授予新权限后，请重新启动 Tatami。

<a id="installation"></a>
## 安装

<a id="homebrew"></a>
### Homebrew

```sh
brew install --cask pangmo5/tap/tatami
```

也可从[最新版本](https://github.com/PangMo5/Tatami/releases/latest)下载已签名并公证的 `.dmg`。每个版本都链接到对应的准确源代码归档。

<a id="update-channels"></a>
### 更新渠道

通过 Homebrew 或官网的下载按钮安装的都是稳定版。要在同一个已签名的应用中抢先体验新功能，请在**设置 → 通用 → 更新**的**更新渠道**中选择**每夜版**。两个渠道都会提供更新的稳定版。切换回**稳定版**后，你将停止接收每夜版更新，当前版本会保留到有更新的稳定版发布为止。

<a id="build-from-source"></a>
### 从源代码构建

请使用带有 Swift 6.4 的 Xcode 27.2 构建 Tatami。应用可在 macOS 14 及以上版本运行。

```sh
mise install
make run
make test
```

`make build` 创建 `.build/app/debug/Tatami.app`，但不启动应用。本地 构建使用 Apple Development 证书签名，以在重新构建后保留权限。要选择特定 证书，请在 `.mise.local.toml` 中设置 `CODESIGN_IDENTITY`。在 Xcode 中打开 `Package.swift`，即可浏览软件包。

<a id="configuration-and-automation"></a>
## 配置与自动化

<a id="configuration"></a>
### 配置指南

Tatami 默认将设置、配置方案、应用分配和共享应用保存在 `~/.config/tatami/config.toml`。在**设置 → 钩子**或 `[[hooks]]` 中管理钩子。请分别填写可执行文件路径和各个参数。支持的更改会在运行时生效。

各配置项的默认值和快捷键语法请参阅[配置指南](CONFIGURATION.md)。

关于各应用的窗口行为，包括浮动会议控件和跨工作区的画中画，请参阅[故障排查](TROUBLESHOOTING.md)。

<a id="command-line"></a>
### 命令行

在**设置 → 通用 → 命令行 → 安装**中安装随应用提供的 `tatami` 命令。Tatami 会请求管理员密码，在 `/usr/local/bin` 创建链接。请保持 Tatami 运行，用 `tatami workspace list` 查看工作区名称。

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

将 `Design` 和 `Notes` 换成你的工作区名称。要归还借用的工作区，请运行 `tatami workspace dismiss-borrow`。

有关 JSON 输出、钩子、退出码和脚本的说明，请参阅 [CLI 指南](CLI.md)或[网站](https://tatami.pangmo5.dev/zh-Hans/cli.html)。

<a id="tech-stack"></a>
## 技术栈

- **Swift Package Manager**　产品构建、依赖项和测试
- **The Composable Architecture（TCA）**　应用架构
- **swift-sharing**　跨功能状态共享
- **swift-collections**　用于平铺布局的有序集合、字典和双端队列
- **swift-toml**　配置持久化
- **swift-subprocess**　可取消且有时间边界的钩子执行
- **swift-yyjson**　布局存储和 CLI 协议中的快速 JSON
- **Magnet**　基于 Carbon 的全局快捷键
- **SFSafeSymbols**　类型安全的 SF Symbol 目录
- **Sparkle**　应用更新

<a id="acknowledgements"></a>
## 致谢

Tatami 受到 Wojciech Kulik 的 [FlashSpace]（虚拟工作区切换概念）和 koekeishiya 的 [yabai]（窗口平铺模型）启发。署名见 [NOTICE.md](NOTICE.md)，依赖许可证见 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)。

<a id="support-development"></a>
## 支持开发

如果 Tatami 对你有帮助，可以请我喝杯咖啡，支持后续开发。

<a href="https://buymeacoffee.com/pangmo5"><img src="https://pangmo5.dev/buy-me-a-coffee.png" alt="在 Buy Me a Coffee 上支持开发" width="144"></a>

<a id="license"></a>
## 许可证

[AGPL-3.0-only](../../LICENSE)。

[FlashSpace]: https://github.com/wojciech-kulik/FlashSpace
[yabai]: https://github.com/koekeishiya/yabai
