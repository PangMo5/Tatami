<!-- LANGUAGE-LINKS:START -->
[English](../CONFIGURATION.md) · [한국어](../ko/CONFIGURATION.md) · [日本語](CONFIGURATION.md) · [简体中文](../zh-Hans/CONFIGURATION.md) · [繁體中文](../zh-Hant/CONFIGURATION.md)
<!-- LANGUAGE-LINKS:END -->

<a id="configuration"></a>
# 設定ガイド

設定は初期状態で次の場所に保存されます。

```
~/.config/tatami/config.toml
```

`$XDG_CONFIG_HOME`を設定した場合は`$XDG_CONFIG_HOME/tatami/config.toml`を使います。ファイルは初回起動時に作成されます。アプリでの変更はこのファイルに保存され、テキストエディタで変更した対応項目は起動中のアプリに反映されます。

「設定」→「一般」→「ガイド設定を開始…」で「ワークスペースを作る」を選びます。今の配置を確認するか、「AIでワークスペースを提案」を開きます。初めて自分で配置する場合は「手動で設定する」、アプリを追加した後は「ワークスペースを調整」を使います。

アプリと作業に合うタグを選びます。インストール済みのCLIに依頼するか、いつものチャットにプロンプトを貼り付けます。対応するMacではApple Intelligenceも使えます。提案を確認してから適用します。実際のウインドウでの練習には同意とアクセシビリティの許可が必要です。練習中の変更はすぐに保存されます。

Tatamiはプロンプトにウインドウのタイトルや画面の画像を含めません。CLIがプロンプトを提供元に送信する場合があります。先に内容を確認したい場合は、プロンプトをコピーして、チャットに貼り付ける前に読み返してください。

外部から書く場合は `NSFileCoordinator` に参加するか、一時ファイルを書いて `config.toml` を原子的に置き換えます。設定トランザクションと競合する置き換えは拒否します。`config.toml` を開いたまま名前変更後も同じ記述子へ書く方法は未対応です。POSIX rename は開いた記述子を新しいファイルへ付け替えません。一時ファイルから原子的に保存するエディタを使えます。

ファイルは4つのセクションに分かれています。

- **`[settings.*]`：** 以下で説明する全体設定
- `[[sharedApps]]`には全ワークスペースで使う共有アプリを登録します。アプリごとにタイル表示、常に手前、そのままを選べます。
- **`[[profiles]]`：** ワークスペースとアプリの割り当て
- **`[[hooks]]`：** 状態や操作フィードバックで実行するプログラム

<a id="search-settings"></a>
## 設定を検索

設定を開いて Command-F を押すか、検索欄を使います。現在の表示言語、英語の設定名、説明、設定済みのショートカット記号、FFM・MFF などの略語で検索できます。複数の単語はすべて同じ設定項目に一致する必要があります。結果を選ぶとカテゴリを開き、対象までスクロールして強調表示します。検索欄を空にするか、その欄で Escape を押すとカテゴリ一覧に戻ります。

検索対象は設定項目とセクション名です。ワークスペース名、アプリの割り当て、フックの内容、任意の設定値は検索しません。

<a id="shortcut-syntax"></a>
## ショートカットの書き方

skhd 形式を使います。0 個以上の修飾キーを `+` で結び、` - ` の後にキーを書きます。

```
ctrl + alt - h
alt + shift - tab
ctrl + alt + shift + cmd - z
```

修飾キーは `ctrl`、`alt`（option）、`shift`、`cmd`。キーには文字、数字、`tab`、`return`、矢印（`left`/`right`/`up`/`down`）、記号などを使えます。

<a id="settingsgeneral"></a>
## `[settings.general]`

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`launchAtLogin`|bool|`false`|ログイン時に起動するよう、Tatami をログイン項目に登録します。|
|`updateChannel`|string|`"stable"`|安定版のみを受け取るには `"stable"`、公開プレビューも受け取るには `"nightly"` を指定します。値が未指定または無効な場合は `"stable"` になります。|
|`checkForUpdatesAutomatically`|bool|`true`|選択したチャンネルで定期的にアップデートを確認します。|
|`checkInterval`|string|`"daily"`|バックグラウンドの更新確認頻度：`hourly`、`daily`、`weekly`。|
|`debugLogging`|bool|`false`|診断イベントを `~/.config/tatami/tatami.log` に追記します。初めて有効にすると既存内容を空にします。|

<a id="update-channels"></a>
### アップデートチャンネル

**設定 → 一般 → アップデート**で**安定版**または**ナイトリー版**を選びます。ナイトリー版のディスクイメージからインストールしてもチャンネルの設定は変わりません。**安定版**に戻すとナイトリー版の案内が止まり、より新しい安定版が出るまで現在のバージョンが維持されます。

リリース用のワークフローが毎日 1 回、`main` ブランチの変更を確認します。アプリの内容が最新の安定版とも前回公開したナイトリー版とも異なる場合のみ、新しいナイトリー版を公開します。ドキュメントだけの変更では公開しません。

アップデートチャンネルと確認頻度は別々に設定できます。自動確認をオフにしても、メニューの「**アップデートを確認…**」からいつでも確認できます。

<a id="settingsconfirmations"></a>
## `[settings.confirmations]`

操作ごとに確認を設定できます。初期状態ではすべてオンです。「次回から確認しない」を選んで確定すると、その操作の確認だけがオフになります。キャンセルでは設定を変更しません。従来の一括設定は各項目に移行し、個別に指定した値を優先します。

|キー|デフォルト|操作|
| --- | --- | --- |
|`addWorkspaceApp`|`true`|ワークスペースにアプリを割り当てる|
|`moveWorkspaceApp`|`true`|ワークスペース間でアプリを移動|
|`removeWorkspaceApp`|`true`|ワークスペースからアプリを削除|
|`floatWorkspaceApp`|`true`|ワークスペースのアプリを常に手前に表示|
|`tileWorkspaceApp`|`true`|ワークスペースのアプリをタイル表示|
|`unmanageWorkspaceApp`|`true`|ワークスペースのアプリをそのままにする|
|`addSharedApp`|`true`|共有アプリを追加|
|`removeSharedApp`|`true`|共有アプリを削除|
|`floatSharedApp`|`true`|共有アプリを常に手前に表示|
|`tileSharedApp`|`true`|共有アプリをタイル表示|
|`unmanageSharedApp`|`true`|共有アプリをそのままにする|
|`deleteWorkspace`|`true`|ワークスペースを削除|
|`deleteProfile`|`true`|プロファイルを削除|
|`deleteWorkspaceChain`|`true`|ワークスペースチェーンを削除|
|`deleteHook`|`true`|フックを削除|
|`removeOverlayException`|`true`|ウインドウ表示の例外を削除|
|`copyWorkspace`|`true`|ワークスペース設定をコピー|
|`copyProfile`|`true`|プロファイル設定をコピー|
|`resetSetup`|`true`|セットアップを最初からやり直す|
|`reloadSetup`|`true`|セットアップの下書きを読み込み直す|
|`applySetup`|`true`|セットアップの下書きを適用|
|`applySetupRecommendation`|`true`|セットアップの提案を適用|
|`deleteSetupWorkspace`|`true`|セットアップの下書きからワークスペースを削除|
|`deleteSetupProfile`|`true`|セットアップの下書きからプロファイルを削除|
|`uninstallCLI`|`true`|コマンドラインツールを削除|

<a id="settingsvisibility"></a>
## `[settings.visibility]`

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`overlayAwareApps`|string[]|`[]`|常に浮いているコントロールを持つアプリの ID です。登録したプロセスが非ゼロレイヤーの最上位 AX ウインドウを表示している場合は隠さず、通常ウインドウを各自動操作から外します。Mission Control には表示されることがあります。|

アプリごとの明示的な例外で、浮いたウインドウ全体への規則ではありません。条件に合う最上位ウインドウがなければ通常どおり隠し、ワークスペースや借りる表示を変えるたびに確認します。

```toml
[settings.visibility]
overlayAwareApps = ["notion.id"]
```

症状、アプリ例、設定での操作は[トラブルシューティング](https://github.com/PangMo5/Tatami/blob/main/docs/ja/TROUBLESHOOTING.md#a-floating-control-disappears-or-brings-its-app-back)を参照してください。

<a id="settingsmenubar"></a>
## `[settings.menuBar]`

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`showWorkspaceIcon`|bool|`true`|現在のワークスペースのアイコンをメニューバーに表示します。|
|`showWorkspaceName`|bool|`true`|現在のワークスペース名をメニューバーに表示します。|
|`showProfileIcon`|bool|`true`|複数のプロファイルがある場合、現在のアイコンを表示します。|
|`showProfileName`|bool|`false`|複数のプロファイルがある場合、現在の名前を表示します。|

<a id="settingshud"></a>
## `[settings.hud]`

操作の結果を短く示すフィードバックです。互換性のためテーブル名 `hud` を保ちますが、アプリでは**操作フィードバック**と呼びます。`enabled` が全体スイッチで、ほかのキーは対象の操作を選びます。

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`enabled`|bool|`true`|すべての操作フィードバックの主スイッチです。|
|`workspaceSwitch`|bool|`true`|切り替え時にワークスペース名を表示します。|
|`windowCycle`|bool|`true`|切り替え修飾キーを保持すると一覧が出ます。キーや矢印で移動し、Return、修飾キーを離す、クリックで確定します。Escape で取り消し、短押しでは表示しません。|
|`profileSwitch`|bool|`true`|手動・自動のプロファイル切り替えで名前を表示します。|
|`floating`|bool|`true`|ワークスペースのアプリと共有アプリで「常に手前」の状態を変えたときに表示します。互換性のためキー名は従来のままです。|
|`appMembership`|bool|`true`|ワークスペースや共有アプリへの追加・削除を示します。|
|`tilingPaused`|bool|`true`|タイル表示を一時停止／再開しました。|
|`fullscreen`|bool|`true`|ワークスペースズームの開始・終了を示します。|
|`borrow`|bool|`true`|借りる・返す操作と方向選択のヒントを表示します。|
|`layout`|bool|`true`|均等化とレイアウトのリセットの結果を表示します。|
|`position`|string|`"top"`|短いフィードバックの位置です。`topLeading`、`top`、`topTrailing`、`leading`、`center`、`trailing`、`bottomLeading`、`bottom`、`bottomTrailing` から選びます。対話式の一覧は独立して中央に表示します。|
|`size`|string|`"default"`|短いフィードバックの大きさです。`small`、`default`、`large` から選び、対話式一覧は固定サイズを保ちます。|
|`durationMs`|int|`900`|出入りのアニメーションの間、完全に表示する時間（ms）です。次の操作のヒントがある場合は 2 倍になります。|

<a id="settingslayout"></a>
## `[settings.layout]`

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`gapInner`|int|`8`|隣接するタイル間のピクセル間隔です。|
|`gapOuter`|int|`8`|タイルと画面の端のピクセル間隔です。|
|`autoBalance`|string|`"none"`|ウインドウの追加・削除時に自動でそろえる方向を、オフ（`none`）、行（`horizontal`）、列（`vertical`）、両方（`both`）から選びます。復元したウインドウは保存時の比率を保ちます。従来の `true` は `both`、`false` は `none` として読み込みます。|
|`splitType`|string|`"auto"`|新しいウインドウの追加時とレイアウトのリセット時の分割方向です。`auto` は空き領域の縦横比に従い、`horizontal` は上下、`vertical` は左右に分割します。|
|`windowPlacement`|string|`"second"`|新しい分割のどちらへ入れるかを選びます。`first` は上・左、`second` は下・右です。|
|`adaptToAppMinimumSizes`|bool|`false`|アプリがタイル枠のサイズまで縮まらない場合、このセッション中は分割比率を自動で調整します。検出された最小サイズはメモリ内にのみ保持され、`config.toml` には書き込まれません。|
|`appMinimumSizes`|table[]|`[]`|タイル表示と借りる配置で考慮されるアプリごとの最小ウインドウサイズ指定（`[[settings.layout.appMinimumSizes]]`）です。各項目には `bundleIdentifier` と、任意のポイント単位の `minWidth`・`minHeight` を指定します。|

```toml
[[settings.layout.appMinimumSizes]]
bundleIdentifier = "com.tinyspeck.slackmacgap"
minWidth = 760
```

<a id="balance-and-reset-layout"></a>
### 均等化とレイアウトのリセット

**均等化**は現在の分割を保ったまま、行の高さと列の幅をそろえます。スタックは 1 つのタイルとして数え、全画面ズーム中のウインドウは除外します。タイルが横に 3 つ並んでいれば、すべて同じ幅になります。左列に上下 2 つ、右列に 1 つある場合は、左右の列に幅を半分ずつ割り当て、左列の 2 つを同じ高さにします。間隔とウインドウの最小サイズも考慮します。

**レイアウトをリセット**はタイルの順序を保って領域を分割し直します。タイルが 2 つ以上ある場合、最初のタイルに領域の半分を割り当て、残りの領域を順に半分に分けます。最後のタイルが残りの領域を埋めます。分割方向は `splitType` に従います。どちらのコマンドもスタックを維持し、`autoBalance` の設定には左右されません。

<a id="window-and-layout-restoration"></a>
### ウインドウとレイアウトの復元

自動均等配置が有効でも、ワークスペースに戻るときや保存済みのウインドウを復元するときは、手動で調整した比率を維持します。新しいウインドウを追加するときには自動均等配置を適用します。

借りる場合も同じ保存済みレイアウトを使います。新しい初期配置で上書きされないよう、ウインドウ通知を反映する前に保存済みレイアウトを読み込みます。再起動後にワークスペースを借りても、分割方向、比率、全画面拡大の状態を維持します。

Tatami はワークスペースごとに分割方向、比率、全画面表示の状態を記憶します。ウインドウが閉じられたり、順番に開いたりするときは、現在のウインドウで画面を使いながら、まだないウインドウの位置を保持します。再び開いたウインドウはその位置に戻れます。サイズ変更、配置変更、全画面表示の切り替えなどを行うと、現在のウインドウをもとに配置を記憶し直します。

どのウインドウを開き直すかは、macOS と各アプリが決めます。Tatami は開いたウインドウに記憶した配置を適用し、書類そのものは開き直しません。次の macOS 設定は、それぞれ異なる場面で使われます。

- **システム設定 → デスクトップと Dock**の**アプリケーションを終了するときにウインドウを閉じる**：オフにすると、対応するアプリは次の起動時にウインドウを開き直せます。オンの場合は、新しいウインドウが開くことがあります。
- ログアウト、再起動、システム終了のダイアログにある**再ログイン時にウインドウを再度開く**：選択すると、次のログイン時に macOS がアプリとウインドウを開き直します。Tatami の**ログイン時に起動**を有効にするか、ログイン後に Tatami を開くと、配置を適用できます。

Tatami は書類名ではなく、アプリとウインドウの順序で配置を対応付けます。アプリがウインドウを作り直す順序を変えると、別の書類が保存された位置に入ることがあります。新しいウインドウも以前の位置を使えます。ワークスペースの**自動で開く**は、macOS の書類復元とは別にアプリを起動する設定です。

<a id="settingsfocus"></a>
## `[settings.focus]`

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`mouseFollowsFocus`|bool|`false`|フォーカスの移動、アプリ・ウインドウ・ワークスペースの切り替え、フォーカス中のウインドウを閉じたとき、タイルの入れ替え、分割方向の変更、全画面ズームの切り替えに合わせてポインタを移動します。「常に手前」と「そのまま」では実際のウインドウの位置を使います。Dock や Spotlight からアプリを選ぶと、macOS が手前に表示したウインドウに移ります。クリック、ドラッグ（入れ替え、分割、元の位置への復帰を含む）、拡大・縮小、均等化、レイアウトのリセットではポインタを移動しません。|
|`mouseHidesOnFocus`|bool|`false`|ワークスペースの切り替え後、マウスを動かすまでカーソルを隠します。|
|`focusFollowsMouse`|bool|`false`|カーソルの移動に合わせ、その下のウインドウを選びます。|
|`refocusOnClose`|bool|`true`|選んだウインドウを閉じてそのアプリに窓がなくなったら、同じワークスペースの残りから使用履歴順にフォーカスを移します。|
|`focusFollowsMouseIgnoreFullscreen`|bool|`true`|同じ画面内では全画面や最大化したウインドウにフォーカスを移しません。別の画面へポインタを動かすとフォーカスも移ります。|
|`focusFollowsMouseDisableHotkey`|string|`"Alt"`|FFM を一時停止する修飾キーです。`None`、`Alt`、`Cmd`、`Ctrl`、`Shift` から選びます。|

FFMとMFFはワークスペースを移動せずにディスプレイ間で使えます。`focusFollowsMouseIgnoreFullscreen` がオンの場合、同じディスプレイにあるフルスクリーンまたは最大化したウインドウだけが対象から外れます。別のディスプレイにポインタを移すと、そちらのウインドウにフォーカスが移ります。アクセシビリティから位置情報をまだ取得できない場合も、MFFは画面上のウインドウの位置を使います。ウインドウが閉じられたり、対象が変わったりした場合、以前の位置にポインタを移動することはありません。

<a id="settingsswitching"></a>
## `[settings.switching]`

Tatamiは**モニターごとに通常のmacOSデスクトップを1つ管理します**。ワークスペースは、そのデスクトップ内でアプリと配置を切り替えます。他のmacOSデスクトップやフルスクリーンも使えます。Tatamiのワークスペースを直接呼び出すと、対象モニターが管理対象のデスクトップに戻ります。

Tatamiはメニューバーから起動します。メインウインドウを開くには、メニューの「設定」を選んでください。

各ディスプレイでは、今回の起動中にTatamiが最初に正常に確認した通常のmacOSデスクトップを使います。別のデスクトップやmacOSのフルスクリーンに移動すると、配置を保持し、そのディスプレイの管理だけを一時停止します。ワークスペースを直接選ぶと、対象ディスプレイを管理対象のデスクトップに戻してからアクティブにします。そのディスプレイの別の通常デスクトップにある対象アプリと共有アプリのウインドウも、管理対象のデスクトップに移動します。フルスクリーン解除後に別のデスクトップに戻ったウインドウも対象です。すべてのデスクトップに表示する指定は維持します。そのディスプレイにある対象ワークスペースのアプリと共有アプリのウインドウはフルスクリーンを解除します。関係のないアプリや他のディスプレイのフルスクリーンは維持します。アプリのフォーカスに伴う自動切り替えやバックグラウンドでの復元では、デスクトップへの復帰やフルスクリーン解除を行いません。フルスクリーン中にTatamiを起動した場合、最初にワークスペースを直接選んだとき、そのディスプレイの最初の通常デスクトップを使います。デスクトップの移動にはmacOSのデスクトップ切り替えショートカットの設定が必要です。使用後は元の有効・無効の状態に戻します。準備に失敗した場合は切り替えを中止し、失敗を通知します。管理対象のデスクトップが削除された場合は、有効な状態を確認してから、現在表示されている残りの通常デスクトップを使います。スペースの状態を確認できない場合は配置とデスクトップの指定を保持します。指定はアプリの再起動でリセットされます。

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`loop`|bool|`true`|最後のワークスペースから先頭へ、先頭から最後へループします。|
|`skipEmpty`|bool|`false`|次・前への移動で、実行中アプリのないワークスペースを飛ばします。|
|`followAppFocus`|bool|`true`|アプリをアクティブにすると、そのアプリが属するワークスペースに切り替わります。ディスプレイごとに別のmacOSスペースを使う場合、ディスプレイを固定していないワークスペースは、アプリがキーボード入力を受け取るディスプレイに配置されます。ワークスペースのショートカットを直接使う場合は、引き続きポインタのあるディスプレイを使います。|
|`cycleAcrossDisplays`|bool|`false`|「次」と「前」の切り替え対象を全ディスプレイのワークスペースに広げます。既存の設定でも使えるようにキー名は維持されています。|
|`recentAcrossDisplays`|bool|`true`|全画面で直前のワークスペース履歴を共有します。対象が別画面に見えていれば移動せずそこで選びます。画面別に分けるには `false` にします。|
|`switchToRecentWhenEmpty`|bool|`false`|最後の窓を閉じ、タイルやワークスペース固有の手前ウインドウがなくなったら直前のワークスペースへ移ります。全ワークスペースにいる共有アプリは数えません。|
|`cycleSameAppWindows`|bool|`false`|切り替えの単位です。既定の `false` はアプリごとに最近の窓を選び、`true` は同じアプリの窓も一つずつ訪ねます。ワークスペース内のタイル・手前・そのままが参加し、借りている間は両側のタイルが一つの順番になります。キー名は互換性のため維持します。|
|`includeSharedAppsInWindowSwitcher`|bool|`true`|共有アプリを一覧に含めます。借りている間はタイル外の共有窓も両側のタイルと一緒に参加し、`false` ならすべての共有アプリを除外します。|
|`toggleBorrowOnRepeat`|bool|`true`|すでに横にあるワークスペースを再度借りると返して元に戻します。`false` では借りたワークスペースを移動します。|
|`bringScratchpadToPointerDisplay`|bool|`true`|別の画面に借りている一時スペースをポインタのある画面へ移し、元のワークスペースの配置を戻します。オフにすると位置を変えず、開いている画面を表示します。|
|`borrowDefaultEdge`|string?|_（未設定）_|既定の借りる位置です。`top`、`bottom`、`left`、`right` を使えます。未設定ならキー操作の後に h/j/k/l または矢印を待ち、ワークスペースの `borrowEdge` を優先します。|
|`borrowFraction`|double|`0.4`|分割方向で借りた領域が占める割合（0.1〜0.9）です。ワークスペースの `borrowFraction` が優先されます。|

`bringScratchpadToPointerDisplay` は別の画面に借りている一時スペースだけに適用されます。複製を作らず既存の領域を移します。別画面に表示中の通常ワークスペースはその場に残し、場所を案内します。同じ画面で再度呼び出す場合は `toggleBorrowOnRepeat` に従います。既定では返却し、オフなら配置を変更してフォーカスします。移動先の画面には現在のホストワークスペースが必要です。

一時スペースはタイル表示のアプリを自動で開きます。「常に手前」や「そのまま」の割り当ては借りた領域に含まれません。ワークスペース切替中の呼び出しは完了を待ち、呼び出し時の画面を維持します。新しい選択は待機中のフォーカスを取り消し、スリープ、画面ロック、macOS 標準の全画面中は遅れて届いた結果でフォーカスを移しません。

キーボードでのウインドウ切り替えは、Tatami の実行中、ワークスペースごとに最近フォーカスした順序を記憶します。「次のウインドウ」のショートカットを押してすぐ離すと、直前に使ったアプリやウインドウに戻ります。修飾キーを押したまま一覧を選べます。キーを離すかキャンセルするまで一覧の順序は変わりません。ワークスペースの切り替えやタイルの並べ替えでも履歴は維持されます。ウインドウ切り替えのジェスチャは配置順に移動します。

<a id="settingsgestures"></a>
## `[settings.gestures]`

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`enabled`|bool|`false`|設定した 3 本指・4 本指のスワイプを認識します。|
|`threshold`|double|`0.3`|操作を実行するまでのスワイプ距離です。小さいほど敏感で、小数点以下 2 桁で保存します。|
|`threeFinger`|table|左 → `nextWorkspace`、右 → `previousWorkspace`|3 本指の `left`、`right`、`up`、`down` の操作です。省略した方向は `none` です。|
|`fourFinger`|table|全方向 → `none`|4 本指の `left`、`right`、`up`、`down` の操作です。|

各方向に操作文字列を一つ保存します。アプリの階層メニューを使うと安定した UUID を書くため、ワークスペースやプロファイルを簡単に指定できます。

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

使用できる固定の操作文字列です。

- **ワークスペース：** `nextWorkspace`、`previousWorkspace`、`recentWorkspace`、`moveAppToNextWorkspace`、`moveAppToPreviousWorkspace`、`assignAppToRecentWorkspace`、`assignAppToNextWorkspace`、`assignAppToPreviousWorkspace`
- **フォーカスと画面：** `focusNextDisplay`、`focusPreviousDisplay`、`focusLeft`、`focusRight`、`focusUp`、`focusDown`
- **ウインドウ切り替え：** `cycleNextWindow`、`cyclePreviousWindow`
- **配置：** `growWindow`、`shrinkWindow`、`swapLeft`、`swapRight`、`swapUp`、`swapDown`、`toggleOrientation`、`toggleFullscreen`、`balanceLayout`、`resetLayout`
- **アプリとタイル表示：** `toggleFloating`、`toggleSharedFloating`、`toggleTiling`、`toggleAppInWorkspace`、`toggleAppInSharedApps`。**常に手前**の設定識別子は `floating` を保ちます。
- **借りる：** `borrowRecentWorkspace`、`borrowNextWorkspace`、`borrowPreviousWorkspace`、`dismissBorrow`
- **未割り当て：** `none`

特定の対象には `activateWorkspace:<workspace UUID>`、`assignAppToWorkspace:<workspace UUID>`、`borrowWorkspace:<workspace UUID>`、`activateProfile:<profile UUID>` のように安定した ID を付けます。借りる操作は所属プロファイルが有効な間に使え、有効化・割り当てでは先にそのプロファイルへ切り替えられます。

以前の `fingerCount = 3`、`4` は自動移行します。その指の本数の左右は従来の次・前を保ち、ほかの方向と本数は未割り当てになります。

<a id="settingsmarker"></a>
## `[settings.marker]`

ウインドウの隅にあるマーカーで、ウインドウの状態を確認できます。2人のアイコンは共有アプリを表します。ほかのウインドウがその隅を覆うとマーカーも隠れ、隅が見えると再び表示されます。

アップデート時に、以前の標準色と一致するマーカーの色だけが自動でCatppuccin Mochaに変わります。ほかの保存済みの色は維持します。

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`fullscreenEnabled`|bool|`true`|ワークスペースいっぱいに拡大したウインドウにドットを表示します。|
|`fullscreenColorHex`|string|`"#89B4FA"`|ズームの点の色（`#RRGGBB`）です。|
|`stackEnabled`|bool|`true`|スタックグループで同じタイルを共有するウインドウにバッジを表示します。|
|`stackColorHex`|string|`"#A6E3A1"`|全アプリのスタック色（`#RRGGBB`）。|
|`floatingEnabled`|bool|`true`|「常に手前」に設定したウインドウにドットを表示します。|
|`floatingColorHex`|string|`"#FAB387"`|「常に手前」のウインドウに付く点の色です（`#RRGGBB`）。|
|`borrowEnabled`|bool|`true`|借りている間、各窓に所属ワークスペースのアイコンを表示します。|
|`borrowColorHex`|string|`"#CBA6F7"`|借りるバッジの色（`#RRGGBB`）です。|
|`sharedEnabled`|bool|`true`|共有アプリ専用のバッジを表示します。|
|`sharedColorHex`|string|`"#94E2D5"`|共有アプリバッジの色（`#RRGGBB`）。|
|`size`|double|`14`|点の直径をポイントで指定します。借りるバッジは記号が読めるよう大きく描きます。|
|`corner`|string|`"bottomTrailing"`|点を置く窓の角です。`topLeading`、`topTrailing`、`bottomLeading`、`bottomTrailing` から選びます。|
|`hideOnHover`|bool|`true`|ポインタを重ねている間、マーカーを非表示にします。|

<a id="settingsshortcuts"></a>
## `[settings.shortcuts]`

多くは skhd 形式で、省略した操作は未割り当てです。`config.toml` がない新規設定には[推奨値](#recommended-defaults)を入れます。すべて変更・削除でき、下の三つの `*Modifiers` 配列だけはワークスペースの**キー**を定める別の仕組みです。

<a id="workspace-keys-switch--assign--borrow"></a>
### ワークスペースのキー：切り替え・割り当て・借りる

各ワークスペースのキーを`keyEquivalent`で1つ決めます。修飾キーを変えて、切り替え、アプリの割り当て、借りる操作を使い分けます。[3つの操作を動画で見る](https://tatami.pangmo5.dev/ja/#demo-workspace-keys)。

|キー|型|デフォルト|操作|
| --- | --- | --- | --- |
|`keyEquivalentModifiers`|string[]|`["ctrl", "alt"]`|このワークスペースに切り替えます。|
|`assignModifiers`|string[]|`["ctrl", "alt", "shift"]`|今のアプリをこのワークスペースにも追加して切り替えます。元の割り当ては保たれます。|
|`borrowModifiers`|string[]|`["ctrl", "alt", "cmd"]`|今のワークスペースの隣に借ります。|

修飾キーは `ctrl`、`alt`、`shift`、`cmd` です。空配列は組み合わせを無効にし、文字入力が奪われないようにします。

既存のTOMLファイルで修飾キーを省略すると、**デフォルト**列の値を使います。新規設定では`keyEquivalentModifiers = ["ctrl", "alt", "shift"]`と`assignModifiers = ["alt", "shift", "cmd"]`を使います。[おすすめのショートカット](#recommended-defaults)もご覧ください。

同じ三つの修飾キーで、個別のキーを持つ**直前・次・前**へも移れます。

|キー|型|説明|
| --- | --- | --- |
|`recentWorkspaceKey`|string?|直前のワークスペースのキーです。切り替え・割り当て・借りる修飾キーと使います。|
|`nextWorkspaceKey`|string?|次のワークスペースのキーです。|
|`previousWorkspaceKey`|string?|前のワークスペースのキーです。|

1つの操作だけ変更するには、その操作にショートカットを登録します。ワークスペースキーと修飾キーの組み合わせより優先されます。

- ワークスペースごとに `activateShortcut`、`assignAppShortcut`、`borrowShortcut` を指定できます。後のワークスペース項目を参照してください。
- **移動先ごと：** `switchTo{Recent,Next,Previous}Workspace`、`assign{Recent,Next,Previous}Workspace`、`borrow{Recent,Next,Previous}Workspace`。すべて skhd 形式です。

ワークスペースのキーと上書きは所属プロファイル内だけで有効なので、別のプロファイルで再利用できます。グローバルキーは全体と照合し、コピー・複製も保存前に選んだ変更を検証します。

`settings.switching.borrowDefaultEdge`またはワークスペースの`borrowEdge`を指定すると、その側にすぐ開きます。未設定なら修飾キーを離してから矢印キーかH、J、K、Lを押します。この4文字もワークスペースキーに使えます。方向として扱うのは位置を選ぶときだけです。返すには`dismissBorrow`を使います。

<a id="action-shortcuts"></a>
### 操作ショートカット

|キー|操作|
| --- | --- |
|`focusLeft` / `focusRight` / `focusUp` / `focusDown`|指定方向のタイルを選びます。端では借りた領域へ移ります。|
|`swapLeft` / `swapRight` / `swapUp` / `swapDown`|選んだタイルを指定方向に入れ替えます。|
|`resizeGrow` / `resizeShrink`|選択中のウインドウを含む分割の向きに合わせ、左右または上下に領域を拡大・縮小|
|`toggleOrientation`|フォーカス中のタイルの表示されている分割方向を切り替えます。全画面ウインドウの保存済み位置は維持します。タイルが1つだけの場合は変更しません。|
|`toggleFullscreen`|選んだ窓をワークスペース全体に広げます。|
|`balance`|現在の分割を保ち、行の高さと列の幅をそろえます。|
|`resetLayout`|現在のタイル順で `splitType` に従って分割し直します。スタックは維持します。|
|`cycleNextWindow` / `cyclePreviousWindow`|今のワークスペース内でアプリや窓を切り替えます。Command-Tab のように無関係なアプリは含まず、Command-backtick のように一つのアプリにも限定されません。|
|`moveToNextWorkspace` / `moveToPreviousWorkspace`|アプリを次・前のワークスペースへ移して、そこへ切り替えます。|
|`dismissBorrow`|借りたワークスペースを返し、元のワークスペースを画面全体に戻します。|
|`focusNextDisplay` / `focusPreviousDisplay`|次・前の画面のワークスペースへフォーカスを移し、端では循環します。|
|`toggleFloating`|選んだアプリを現在のワークスペースで手前に置き、必要なら追加します。もう一度実行するとタイル表示に戻ります。|
|`toggleSharedFloating`|アプリをどこでも手前に置き、必要なら共有へ追加します。オフにすると共有の*タイル表示*になり、所属を外すには `toggleAppInSharedApps` を使います。|
|`toggleFocusedAppInActiveWorkspace`|ここに登録済みなら外します。未登録なら現在のプロファイルのほかのワークスペースからここに移します。|
|`toggleAppInSharedApps`|アプリを共有に追加して全ワークスペースでタイル表示し、すでに共有なら外します。|
|`toggleSpaceActivated`|すべてのディスプレイで自動タイル表示を一時停止または再開します。ワークスペースの切り替えは引き続き使えます。|

<a id="recommended-defaults"></a>
### 推奨の初期設定

新規設定でのおすすめです。ウインドウ操作には`⌃⌥`、ワークスペースの切り替えには`⌃⌥⇧`、アプリの割り当てには`⌥⇧⌘`、借りる操作には`⌃⌥⌘`を使います。設定で変更や解除ができます。

既存の設定では均等化のショートカットが維持され、レイアウトのリセットにはキーが割り当てられません。推奨キーを使うには、**設定 → タイル表示 → 移動とサイズ変更**で `⌃⌥R` を登録するか、`[settings.shortcuts]` に `resetLayout = "ctrl + alt - r"` を追加してください。

|操作|ショートカット|
| --- | --- |
|左・下・上・右へフォーカス|`⌃⌥H` · `⌃⌥J` · `⌃⌥K` · `⌃⌥L`|
|左・下・上・右と入れ替え|`⌃⌥←` · `⌃⌥↓` · `⌃⌥↑` · `⌃⌥→`|
|拡大・縮小|`⌃⌥=` · `⌃⌥-`|
|方向を切り替え|`⌃⌥S`|
|フルスクリーンを切り替え|`⌃⌥⏎`|
|均等化|`⌃⌥E`|
|レイアウトをリセット|`⌃⌥R`|
|次・前のウインドウへ切り替え|`⌥⇥` · `⌥⇧⇥`|
|「常に手前」を切り替え|`⌥⌘⏎`|
|共有アプリの「常に手前」を切り替え|`⌥⇧⌘⏎`|
|タイル表示を一時停止／再開|`⌃⌥⇧⌘Z`|
|ワークスペースへの所属を切り替え|`⌃⌥/`|
|共有アプリへの所属を切り替え|`⌃⌥⇧/`|
|アプリを前・次のワークスペースへ移動|`⌃⌥⇧[` · `⌃⌥⇧]`|
|前・次の画面へフォーカス|`⌃⌥⇧←` · `⌃⌥⇧→`|
|借りたワークスペースを戻す|`⌃⌥⌘/`|
|直前・次・前のワークスペースキー|`\` · `.` · `,`|

ワークスペースの**切り替え・割り当て・借りる**は、上の修飾キーを各ワークスペースキーや直前・次・前のキーと組み合わせます。

<a id="sharedapps"></a>
## `[[sharedApps]]`

ここにあるアプリは**全ワークスペース**に属します。`layout` は `tiled`（既定のタイル）、`floating`（**常に手前**、ミラーで全ワークスペースの上へ）、`unmanaged`（**そのまま**、所属だけ保ち配置もミラーもしない）です。窓がなければ開く `autoOpen`（bool、既定 `false`）も選べます。`iconPath` は自動管理の文字列なので手で設定しません。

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

SIP を無効にせず、ScreenCaptureKit のミラーを手前のパネルに表示します。**画面収録**の許可が必要です（設定 → 一般 → 権限）。アプリ自体にフォーカスがある間はミラーを隠して収録を止めます。`unmanaged` は実際の窓を触らないため不要です。

複数のディスプレイを使う場合も、共有アプリのタイル表示ウインドウはそれぞれ1台のディスプレイに配置します。画面全体の範囲との重なりが最も大きいディスプレイを選び、重なる面積が同じなら元のディスプレイを維持します。配置や解像度の変更後にウインドウがすべての画面の外に残った場合は、接続中の最も近いディスプレイに戻してタイル表示します。実際の配置には、メニューバーとDockの領域を除いた作業領域を使います。接続中の画面内に位置する非表示ウインドウは、位置情報があるだけでは新しいタイルに追加しません。位置情報を確認できない場合は、現在の所属を維持します。

共有アプリのタイル表示ウインドウを別のモニターにドラッグすると、そのモニターのホストワークスペース内で、タイルの上下左右に挿入できます。空のホストには最初のタイルとして配置します。借りたブロックはドロップ先になりません。モニター間では入れ替えず、同じツリー内の中央へのドロップは従来どおり入れ替えます。ウインドウを閉じるかモニターを外すまで配置先を保持するため、アプリが古い位置を復元しても移動は取り消されません。

アプリの**ワークスペース → 共有アプリ**で、タイル・手前・そのままを設定できます。

ワークスペースまたは **共有アプリ** で **スタックグループ** を作り、1つ以上のアプリを選びます。既存と新規のタイル表示ウインドウは、ディスプレイごとのワークスペースで1つのタイルを共有します。グループを削除すると、自動でまとめたタイルが分かれます。名前付きのグループは、グループ一覧、ウインドウバッジ、ウインドウ切り替えで同じ色になります。

各アプリは、同じワークスペースまたは共有アプリ内で1つのグループに入ります。アプリを移動するには **ほかのグループのアプリ** を開きます。変更は保存時に適用されます。オンデバイスの Apple Intelligence を使用できる場合、選んだアプリの名前とバンドル情報を基に、作業内容に合った名前を提案します。

**登録したアプリを1つのタイルにまとめる** をオンにすると、ワークスペースに登録したタイル表示のアプリが1つのタイルを共有します。オフにすると個別のグループに戻ります。常に手前とそのままの設定も引き続き適用されます。

同じワークスペース内でドラッグするとタイル全体が移動します。別のディスプレイに共有アプリのウインドウをドラッグするとそのウインドウだけが移動し、移動先に該当するグループがあればそこに重なります。

ワークスペースのグループに `[[profiles.workspaces.stackGroups]]`、共有グループにトップレベルの `[[sharedStackGroups]]` を使います。登録したタイル表示のアプリをすべてまとめるには、ワークスペースに `stackAllAssignedApps = true` を設定します。

```toml
[[sharedStackGroups]]
id = "67CF7EF3-9976-4CD9-B5E3-2A42C0ABB955"
name = "Reference"
bundleIdentifiers = ["com.apple.Music", "com.example.Reader"]
```


以前の `[[floatingApps]]` は初回読込時に `layout = "floating"` の共有アプリへ移行します。1.4 より前の `floating` bool も、`true` → `floating`、それ以外 → `tiled` に変換します。

<a id="hooks"></a>
## `[[hooks]]`

次のイベントを発行すると、フックがプログラムを実行します。

- `tatamiLaunched`：起動時にプロファイルを決めた後、各プロセスで一度発行します。そのプロファイルを渡し、`previousProfile`、`workspace`、`display` はありません。後で追加したフックには再送しません。
- `profileChanged`：現在のプロファイルが変わりました。起動時は `previousProfile` がありません。
- `workspaceActivated`：ワークスペースが画面へ表示状態を反映しました。失敗・時間切れでは発行しません。
- `hud`：短いフィードバックを発行しました。Tatami と同じ翻訳済みタイトル、SF Symbol、任意の副題、時間、位置、サイズ、任意の対象画面を渡し、SketchyBar などでも同じ内容を表示できます。

起動時の `tatamiLaunched` と `profileChanged` は別です。プロセス起動かプロファイル変更か、必要に応じて片方・両方を設定します。

**設定 → フック**で追加、編集、削除、有効・無効化できます。実行ファイル、引数、作業フォルダ、時間制限、環境を別々に入力します。下記と同じ `[[hooks]]` を保存するので、`config.toml` の手編集も即時反映します。

**テスト実行**は編集中の下書きを検証し、サンプルイベントで一度動かします。フックの追加・更新や `config.toml` への書き込みはせず、残すには別途**保存**します。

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

|キー|型|デフォルト|説明|
| --- | --- | --- | --- |
|`id`|string|_（必須）_|ASCII の英数字、`.`、`_`、`-` を使う一意の診断 ID です。最大 64 文字です。|
|`event`|string|_（必須）_|`tatamiLaunched`、`profileChanged`、`workspaceActivated`、`hud` のいずれかです。|
|`enabled`|bool|`true`|フックを実行するかを指定します。無効でも `tatami hook list` には表示されます。|
|`command`|string[]|_（必須）_|実行ファイルの後に引数を指定します。各要素が一つの argv です。|
|`timeoutMs`|int|`5000`|実行時間の上限は 100〜300000 ms です。|
|`workingDirectory`|string?|Tatami の設定フォルダ|絶対パス、または `~/` で始まるパスです。|
|`environment`|table|`{}`|アプリが引き継いだ環境へ追加する値です。下の Tatami の値が優先されます。|

Tatami は `command` を直接実行し、シェル起動、単語分割、引用符解釈、変数展開をしません。編集画面でも `command[0]` が実行ファイルで各行が一つの argv です。シェルが必要なら `command = ["/bin/zsh", "-lc", "your pipeline"]` と明示します。fish は `which fish` のパスを使い、`command = ["/opt/homebrew/bin/fish", "-c", "command ls"]` のように分けます。標準入力にはイベント JSON を送ります。`/` を含む実行名はパスとして先頭の `~/` を展開し、名前だけなら `PATH` から探します。Finder 起動では絶対パスが確実です。

各フックへバージョン付き JSON を一つ stdin で送ります。`schemaVersion`、`event`、`occurredAt`、`profile` と、該当時は `previousProfile`、`workspace`、`display`、`hud` を含みます。`hud` には `title`、`symbolIconName`、`subtitle`、任意の `subtitleSymbolIconName`、`durationMs`、`position`、`size` があります。画面が特定できれば `display` を渡し、チェーンでは影響した画面ごとにそのワークスペースの情報を送ります。`durationMs` は完全表示の時間で、外部側は前後のアニメーションを別途加えます。次の環境変数も設定します。

- `TATAMI_HOOK_ID`, `TATAMI_HOOK_EVENT`
- `TATAMI_PROFILE_ID`, `TATAMI_PROFILE_NAME`
- ワークスペースイベントには `TATAMI_WORKSPACE_ID`、`TATAMI_WORKSPACE_NAME`、`TATAMI_WORKSPACE_KIND` があります。
- 画面を特定できれば `TATAMI_DISPLAY_UUID`、`TATAMI_DISPLAY_NAME` を渡します。
- `hud` イベントには `TATAMI_HUD_TITLE`、`TATAMI_HUD_SYMBOL_ICON_NAME`、`TATAMI_HUD_SUBTITLE`、`TATAMI_HUD_SUBTITLE_SYMBOL_ICON_NAME`、`TATAMI_HUD_DURATION_MS`、`TATAMI_HUD_POSITION`、`TATAMI_HUD_SIZE` があります。任意値がなければ空文字にせず省略します。

SketchyBar なら `event = "hud"` を購読し、`command` に `TATAMI_HUD_*` を独自イベントへ渡すスクリプトを指定できます。stdin の JSON を使えば任意フィールドの環境変数規則を解析する必要もありません。フック自身の失敗・復旧は `hud` に再発行せず、再帰的な起動を防ぎます。

標準出力と標準エラー出力の上限はそれぞれ64 KiBです。終了コードが0以外の場合やシグナルによる終了、起動失敗、出力超過、タイムアウトは問題一覧に表示され、デバッグログがオンならログにも残ります。フックの失敗でプロファイルやワークスペースの切り替えが止まったり、元に戻ったりすることはありません。フックは独立したセッションで実行されます。タイムアウトやアプリ終了時には、まず終了を要求し、シェルのバックグラウンドジョブを含め、残った子孫プロセスを強制終了します。フックを別のセッションに切り離さないでください。同じ `id` のフックが実行中でも、新しいイベントは別に実行されます。問題一覧には最後の実行結果だけが反映されます。フックを変更、無効化、削除すると、変更前の実行は中止され、問題の表示も消えます。

<a id="profiles-and-workspaces"></a>
## `[[profiles]]` とワークスペース

プロファイルは、複数のワークスペースを1つの名前でまとめたものです。切り替えると、各ディスプレイのウインドウが並び替わります。モニタの接続や取り外しに合わせて自動で切り替えることもできます。

現在のプロファイル、画面ごとのワークスペースの履歴、全画面を通じた使用順は `profile-session.json` に保存します。保存先は `config.toml` と同じフォルダです。ワークスペースを切り替えても `config.toml` は書き換えません。

起動時には、前回のプロファイルにディスプレイの条件がない場合、または引き続き条件を満たす場合に、そのプロファイルを復元します。条件が合わなくなった場合は、接続中のディスプレイに最も合うプロファイルを選びます。どれも一致しなければ、リストの先頭のプロファイルを開きます。

別のプロファイルから設定をコピーするには、まずコピー先を開きます。コピー元のプロファイル名の横にある「コピー元を選択…」を押すと、同名のワークスペースを比較できます。差分を確認し、必要な変更だけを選びます。

1つのワークスペースだけにコピーする場合は、コピー先の詳細を開いて「別のワークスペースからコピー…」を選びます。プレビューにはディスプレイの固定先も含まれます。今の固定先を変えたくない場合は、その項目のチェックを外してください。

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

プロファイルの項目：

|キー|型|説明|
| --- | --- | --- |
|`id`|UUID|安定した識別子です。|
|`name`|string|表示する名前です。|
|`symbolIconName`|string?|プロファイルのサイドバー、メニュー、切り替えに使う SF Symbol です。省略時は `rectangle.stack` です。|
|`shortcut`|string?|このプロファイルへ切り替える skhd 形式のキーです。|
|`autoActivation`|table?|下の画面条件が合うと自動で有効化します。省略は手動のみ、条件のないテーブルはすべてに一致します。|
|`workspaceChains`|table[]|複数の画面に一緒に開くワークスペースをまとめます。表示先は切り替え時に決まります。使わないときは省略できます。|

**`[profiles.autoActivation]`：** 全キーは任意で AND 結合です。複数が一致すると具体的なものを優先し、`exactly` は `contains` より上、条件が多いものが上、同じなら先のプロファイルを使います。

|キー|型|説明|
| --- | --- | --- |
|`displayCount`|string?|接続画面数：`"==1"`、`">=2"`、`"<=1"`。|
|`whenConnected`|string[]?|接続が必要な画面（`"<uuid>::<name>"` または `"<name>"`）です。|
|`whenConnectedMatch`|string|既定の `"contains"` は一覧の画面があれば追加も許可します。`"exactly"` は接続集合が一覧と完全一致する必要があります。|
|`whenDisconnected`|string[]?|接続されていてはいけない画面です。|

`[[profiles.workspaceChains]]`で同じプロファイル内の異なる通常のワークスペースを2つ以上つなぎます。どのワークスペースからでもチェーンを開始できます。名前を変えても連動するように、UUIDを優先順に並べます。1つのワークスペースは1つのチェーンだけに登録できます。

選んだワークスペースの表示先を最初に確保します。固定先、ポインタの位置、直前のワークスペースに関する通常の設定が使われます。ほかのワークスペースを先に開き、選択したものを最後に開くので、キーボードのフォーカスはそこに残ります。自動で開いたワークスペースが別のチェーンを起動することはありません。

残りのワークスペースを`workspaceIds`の順に配置します。固定先の画面が未接続または使用中なら、そのワークスペースは飛ばします。固定先がなければ、ポインタのある画面から空きを探します。画面の数より多くのワークスペースを登録できます。

固定したワークスペースを`dynamicWorkspaceIds`に追加すると、ほかのワークスペースと一緒に開くときは空き画面を使えます。直接選んだときは、通常の固定先に開きます。

チェーンの配置後に空きがあれば、最近使ったワークスペース、その画面に固定したワークスペース、固定先のない未使用のワークスペースの順に開きます。登録したワークスペースが見つからない場合や、2つのチェーンに重複している場合、該当するチェーンは一覧に残りますが、修正するまで実行されません。

ワークスペースチェーンの項目：

|キー|型|説明|
| --- | --- | --- |
|`id`|UUID|プロファイル内で一意の、安定したチェーン ID です。|
|`name`|string?|設定に表示する任意の名前です。有効化には影響しません。|
|`workspaceIds`|UUID[]|異なる通常のワークスペースIDを2つ以上指定します。表示先が重なった場合は、先に書いた方が優先されます。|
|`dynamicWorkspaceIds`|UUID[]?|連動して開くときに次の空き画面を使えるIDを`workspaceIds`から選びます。省略できます。|

ワークスペースの項目：

|キー|型|説明|
| --- | --- | --- |
|`id`|UUID|安定した識別子です。|
|`name`|string|表示する名前です。|
|`symbolIconName`|string?|メニューバーとサイドバーの SF Symbol です。|
|`kind`|string|`normal`（既定）または `scratchpad` です。一時スペースは**借りる専用**で、通常切り替えや単独有効化には入らず、借りるとアプリを開きます。|
|`excludeFromCycle`|bool|`true` の場合、次/前のワークスペース切り替え（および隣接ワークスペースへの移動・割り当て・借りる操作）でこのワークスペースをスキップします。ショートカット、メニュー、CLI から直接開くことができ、最近のワークスペースでも引き続き利用できます。既定値は `false` です。|
|`keyEquivalent`|string?|`3` や `delete` のようにキー名を1つ指定します。`[settings.shortcuts]` の修飾キーと組み合わせて、切り替え、アプリの割り当て、ワークスペースを借りる操作に使います。省略すると、このワークスペースではこれらの組み合わせが無効になります。|
|`activateShortcut`|string?|切り替えの組み合わせを上書きするキーです。|
|`assignAppShortcut`|string?|元の所属を保ってアプリを追加し、ここへ切り替える割り当てキーの上書きです。|
|`borrowShortcut`|string?|借りる組み合わせを上書きするキーです。|
|`borrowEdge`|string?|このワークスペースの位置を `top`、`bottom`、`left`、`right` で上書きします。省略時は `settings.switching.borrowDefaultEdge`、それもなければ方向を選びます。|
|`borrowFraction`|double?|このワークスペースの借りる割合（0.1〜0.9）を上書きし、省略時は `settings.switching.borrowFraction` を使います。|
|`appToFocusBundleId`|string?|有効化時に選ぶ割り当て済みアプリの ID です。省略時は最近使ったものを選びます。|
|`displayHint`|string?|`"<uuid>::<name>"` または `"<name>"` で画面に固定します。省略ならポインタの画面、固定先不在なら主画面です。動的ワークスペースが離れた画面は自身の履歴から、その画面の固定ワークスペースか他画面が使っていない動的ワークスペースだけで補います。未接続画面への固定は呼び込まず、候補がなければ空にします。|

同じアプリを複数のワークスペースに登録できます。別の画面に表示されていても、最後に有効にしたワークスペースを優先します。登録内容は変わりません。ほかのウインドウは元のワークスペースに残り、何も残らない場合は、その画面の履歴から代わりのワークスペースを探します。自動的に表示したワークスペースがアプリを取り戻すことはありません。

この優先権は登録アプリのウインドウ単位に適用され、文書ごとに異なるワークスペースを指定する機能ではありません。共有アプリは対象外で、引き続きすべてのワークスペースに参加します。優先権は Tatami の実行中に管理され、アプリの所有先自体は再起動後に復元しません。ワークスペースの保存済み配置と画面の履歴は別に保持します。

アプリ割り当ての項目：

|キー|型|説明|
| --- | --- | --- |
|`bundleIdentifier`|string|アプリのバンドル ID です。|
|`name`|string|表示する名前です。|
|`autoOpen`|bool|ワークスペースを有効にすると起動し、閉じた窓も入り直すと開きます。|
|`layout`|string|`tiled`（**タイル表示**）、`floating`（**常に手前**、ミラーで上に表示）、`unmanaged`（**そのまま**、所属と位置を保ちタイル・ミラー・画面収録なし）です。1.4 より前の `floating` bool から移行します。|
|`iconPath`|string?|自動保存するアプリアイコンのパスです。手では設定しません。|
