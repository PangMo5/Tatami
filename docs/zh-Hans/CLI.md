<!-- LANGUAGE-LINKS:START -->
[English](../CLI.md) · [한국어](../ko/CLI.md) · [日本語](../ja/CLI.md) · [简体中文](CLI.md) · [繁體中文](../zh-Hant/CLI.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami-command-line-reference"></a>
# Tatami 命令行参考

`tatami` 命令控制正在运行的 Tatami。请先启动应用。关闭设置窗口后，Tatami 仍会在菜单栏中运行。

<a id="install"></a>
## 安装

前往**设置 → 通用 → 命令行 → 安装**，在 `/usr/local/bin/tatami` 创建符号链接。安装或移除链接时，macOS 会要求输入管理员密码。在原位置更新应用时，CLI 也会更新。移动应用或更改名称后，请重新安装链接。

同时检查可执行文件和运行中的应用：

```sh
tatami --version     # bundled CLI version, no app connection required
tatami version       # version reported by the running Tatami app
```

用自己的工作区试试[演示脚本](https://tatami.pangmo5.dev/zh-Hans/#demo-cli)。运行第一条命令查看列表，用其中的工作区名称替换 `Design` 和 `Notes`。最后一条命令会将第二个工作区借到第一个工作区旁边。

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

如果 Tatami 询问位置，按方向键或 H、J、K、L 选择。运行 `tatami workspace dismiss-borrow`，归还指针所在显示器上借用的工作区。

<a id="command-overview"></a>
## 命令概览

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

运行 `tatami help` 或 `tatami help <command>`，查看当前版本支持的命令。在命令末尾加上 `--help` 即可查看其用法。

<a id="select-profiles-and-workspaces"></a>
## 选择配置方案和工作区

`<profile>` 和 `<workspace>` 都接受名称或 UUID。未指定 `--profile` 时，Tatami 会在当前配置方案中按名称查找工作区。工作区的 UUID 全局唯一，即使不加 `--profile` 也能选中其他方案的工作区。只有 `workspace borrow from` 命令要求工作区属于当前方案，必要时请先切换方案。

查找范围内名称重复时，不进行更改，返回失败并列出所有候选 UUID。请用其中一个 UUID 重试。

为了兼容已有脚本，旧版命令仍可作为别名使用。顶层帮助只列出按功能分组的新命令。

- `tatami list-workspaces` 等同于对活动配置方案执行 `tatami workspace list`。
- `tatami list-apps <workspace>` 等同于对活动配置方案执行 `tatami workspace apps <workspace>`。
- `tatami activate <workspace>` 等同于对活动配置方案执行 `tatami workspace activate <workspace>`。

重命名和复制以事务方式更新 `config.toml`。复制会先复制保存的布局，再发布新配置；布局复制失败时配置保持不变。

CLI 复制整个项目，不打开选择面板。`workspace duplicate` 的副本处于同一方案，因此清空新工作区按键和显式激活、分配、借用快捷键。`profile duplicate` 清空新方案的切换快捷键和自动激活规则，但保留工作区快捷键，因为它们按方案隔离。要选择单独的工作区、应用、设置或布局，请在应用中复制。

<a id="run-dispatcher-commands-by-domain"></a>

<a id="which-commands-wait-for-a-result"></a>
## 哪些命令会等待操作完成？

按要控制的对象选择命令。`profile`、`workspace`、`window`、`display`、`layout` 和 `app` 命令可以执行与 Tatami 快捷键和触控板手势相同的操作。

`profile activate` 和 `workspace activate` 会等待切换完成。成功时返回 `completed`，失败时报告错误。暂存区只能通过借用打开，请使用 `workspace borrow from <workspace>`。

大多数窗口和布局命令在 Tatami 接受请求后立即返回 `accepted`。窗口可能仍在原位。例如，左侧没有窗口时，执行 `window focus left` 也不会移动焦点。

开关命令超时或中断后，请先检查当前状态再决定是否重试。执行两次可能会撤销第一次更改。

<a id="profiles-and-workspaces"></a>
### 配置方案与工作区

|命令|行为|
| --- | --- |
|`profile activate <profile>`|切换配置方案并等待完成。|
|`workspace activate <workspace> [--profile …]`|激活工作区，必要时激活所属方案，再等待完成。|
|`workspace next` / `previous` / `recent`|按列表顺序切换到下一个或上一个工作区，或返回刚才使用的工作区。|
|`workspace move-app next` / `previous`|把当前应用移到下一个或上一个工作区并切换过去。它会从当前配置方案的其他工作区中移除。|
|`workspace assign-app to <workspace> [--profile …]`|保留现有工作区成员关系并添加聚焦应用，必要时切换方案，再激活目标。|
|`workspace assign-app next` / `previous` / `recent`|保留现有成员关系并添加聚焦应用，然后切换到相对工作区。|
|`workspace borrow from <workspace>`|借用当前配置方案中的工作区。如果已经固定位置，会直接打开。否则 Tatami 会询问放在哪一侧。|
|`workspace borrow next` / `previous` / `recent`|借用下一个、上一个或最近使用的工作区。|
|`workspace dismiss-borrow`|归还指针所在屏幕上借用的工作区。|

默认情况下，更改并保存应用分配或布局的命令会显示确认窗口。确认后才会更改设置，结果会显示在原处。可以在“设置 → 通用”中逐项调整。勾选“不再询问”并确认后，只会跳过这项操作的确认。取消则保持原样。

<a id="windows-and-displays"></a>
### 窗口与显示器

|命令|行为|
| --- | --- |
|`window focus left` / `right` / `up` / `down`|聚焦相邻平铺窗口。|
|`window cycle next` / `previous`|在可见的 Tatami 工作区内循环切换。|
|`window resize grow` / `shrink`|按一个步长调整聚焦的 BSP 分割。|
|`window swap left` / `right` / `up` / `down`|将当前窗口与相邻窗口互换。如果指定方向没有窗口，则调整拆分方式，将窗口放到指定的一侧。|
|`window toggle-fullscreen`|将当前窗口放大到填满工作区。再次运行可恢复原布局。整个过程都在同一个 macOS 桌面上完成。|
|`window toggle-floating`|在此工作区中切换当前应用的置顶和平铺状态。如果应用尚未加入，Tatami 会将其添加到此工作区。取消置顶后应用仍会保留。|
|`window toggle-shared-floating`|在各个工作区中切换置顶状态。如果当前应用还不是共享应用，Tatami 会将其加入共享应用。取消置顶后，应用仍会共享，窗口改为平铺。|
|`display focus next` / `previous`|聚焦相邻显示器的工作区。|

CLI 和手势窗口循环立即执行。按住修饰键的切换会话仅用于实际全局快捷键。

<a id="layout-and-tiling"></a>
### 布局与平铺

|命令|行为|
| --- | --- |
|`layout toggle-orientation`|切换聚焦分割的方向。|
|`layout balance`|保留分割方向、平铺顺序和堆叠关系，均分行高和列宽。此命令不受自动均衡设置影响。|
|`layout reset`|按当前平铺区域的顺序，依照 `splitType` 重新分割空间。已堆叠的窗口仍在一起。|
|`layout toggle-tiling`|暂停或恢复所有显示器上的自动平铺。仍可切换工作区。|

如果脚本以前在关闭自动均衡时用 `tatami layout balance` 重建布局，请将这一步改为 `tatami layout reset`。两条命令均作用于当前聚焦的平铺窗口所在的工作区，包括借用的工作区。如果当前聚焦的窗口不参与平铺，布局不会改变。

<a id="focused-app"></a>
### 聚焦的应用

|命令|行为|
| --- | --- |
|`app toggle-workspace`|如果当前应用已在这个工作区，就将它移出。否则，将它从当前配置方案的其他工作区移到这里，并平铺它的窗口。|
|`app toggle-shared`|把聚焦应用以平铺模式加入共享应用，已共享则移除。|

<a id="hooks"></a>
### 钩子

`tatami hook list` 列出所有配置的钩子，包括禁用和无效项。可在**设置 → 钩子**中管理，或直接编辑 `config.toml` 中的 `[[hooks]]`。手动更改仍受支持并实时生效。

支持 `tatamiLaunched`、`profileChanged`、`workspaceActivated` 和 `hud` 四种事件。每次启动 Tatami，确定当前配置方案后会触发一次 `tatamiLaunched`。事件数据中包含当前方案，省略 `previousProfile`、`workspace`、`display` 和 `hud`。它与启动时的 `profileChanged` 是两个独立事件，可以单独订阅，也可同时订阅。用 `hud` 事件可以把屏幕上的简短提示发送给 SketchyBar 等工具。

编辑器分别保存可执行文件和各参数，直接对应 `command[0]` 与其余 argv。Tatami 不拼接 shell 命令，不按空格拆分、不解释引号或展开变量。需要 shell 语法时，明确选择 `/bin/zsh`，分别传入 `-lc` 和脚本。fish 使用 `which fish` 返回的路径，再分别传入 `-c` 和命令文本。例如 `command ls` 绕过用户定义的 `ls` 函数。钩子事件通过标准输入发送，读取 stdin 的命令会收到该 JSON。

完整事件、标准输入、环境、工作目录和超时约定见[配置参考](https://tatami.pangmo5.dev/zh-Hans/configuration.html#hooks)。

<a id="json-output-and-exit-status"></a>
## JSON 输出与退出状态

请把 `--json` 放在命令末尾，例如 `tatami profile list --json`。像 `tatami --json profile list` 这样把选项放在子命令前会报错。

示例：

```sh
tatami profile list --json
tatami workspace apps "Coding" --profile "Dual" --json
tatami window focus left --json
```

命令成功后，JSON 会写入标准输出。以下是接受操作请求后返回的示例。

```json
{
  "command": "window.focus.left",
  "title": "Focus left",
  "status": "accepted"
}
```

`command` 和 `status` 是稳定脚本字段；`title` 跟随运行中应用的语言，用于显示。配置方案、工作区、应用、钩子和修改命令返回包含标识符与元数据的结构化对象，不包装普通文本。

参数解析后，失败会向标准错误写入 `{"error":"…"}` 并以非零码退出。ArgumentParser 的用法和帮助仍为普通文本。请求 `--json` 时，新 CLI 会拒绝旧应用返回的普通输出，不会静默当成机器可读数据。

<a id="socket-and-development-isolation"></a>
## 套接字与开发隔离

默认情况下，应用和 CLI 共用当前用户 macOS 临时目录中的 `tatami.socket`。要单独运行开发版应用和 CLI，请为两者的 `TATAMI_SOCKET_PATH` 设置相同的绝对路径。

```sh
socket="${TMPDIR%/}/tatami-example.socket"
TATAMI_SOCKET_PATH="$socket" /path/to/Tatami.app/Contents/MacOS/Tatami &
TATAMI_SOCKET_PATH="$socket" /path/to/tatami workspace list
```

套接字由应用持有。应用未运行时，CLI 以非零码退出并提示确认 Tatami 是否正在运行。

<a id="scripting-examples"></a>
## 脚本示例

使用 UUID 选择，并用 `jq` 验证 JSON 约定：

```sh
profile_id="$(tatami profile list --json | jq -r '.[] | select(.isActive).id')"
tatami workspace list --profile "$profile_id" --json \
  | jq -r '.[] | [.id, .name, .kind] | @tsv'
```

脚本继续执行前，先确认 Tatami 已接受请求。

```sh
if ! result="$(tatami layout balance --json)"; then
  printf 'Tatami layout command failed\n' >&2
  exit 1
fi
printf '%s\n' "$result" | jq -e '.status == "accepted"' >/dev/null
```
