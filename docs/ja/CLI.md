<!-- LANGUAGE-LINKS:START -->
[English](../CLI.md) · [한국어](../ko/CLI.md) · [日本語](CLI.md) · [简体中文](../zh-Hans/CLI.md) · [繁體中文](../zh-Hant/CLI.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami-command-line-reference"></a>
# Tatami コマンドラインリファレンス

`tatami`コマンドは起動中のTatamiを操作します。先にアプリを起動してください。設定ウインドウを閉じても、メニューバーで動作します。

<a id="install"></a>
## インストール

**設定 → 一般 → コマンドライン → インストール**を選ぶと、`/usr/local/bin/tatami`にシンボリックリンクが作成されます。作成や削除には管理者パスワードが必要です。同じ場所でアプリを更新するとCLIも更新されます。アプリを移動したり名前を変更したりしたら、リンクを再作成してください。

実行ファイルと起動中のアプリを両方確認します。

```sh
tatami --version     # bundled CLI version, no app connection required
tatami version       # version reported by the running Tatami app
```

[動画のスクリプト](https://tatami.pangmo5.dev/ja/#demo-cli)を自分の環境で試してみましょう。最初のコマンドに表示された名前で`Design`と`Notes`を置き換えます。最後のコマンドで、2つ目のワークスペースを隣に借ります。

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

位置を尋ねられたら、矢印キーかH、J、K、Lを押します。ポインタのある画面で借りたワークスペースを返すには`tatami workspace dismiss-borrow`を実行します。

<a id="command-overview"></a>
## コマンドの概要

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

インストールしたバージョンで使えるコマンドは、`tatami help`か`tatami help <command>`で確認できます。個別の使い方は、コマンドの末尾に`--help`を付けて確認してください。

<a id="select-profiles-and-workspaces"></a>
## プロファイルとワークスペースを選ぶ

`<profile>` と `<workspace>` は現在の名前か UUID で選べます。名前は `--profile` がなければ現在のプロファイル内で探します。UUID は全体で一意なので `--profile` なしで別のプロファイルも指定できます。ただし `workspace borrow from` は現在のプロファイル内だけで、必要なら先に切り替えます。

範囲内に同名があると何も変えずに失敗し、候補の UUID をすべて表示します。その UUID でやり直してください。

既存スクリプト向けに以前のフラットなコマンドも別名として残しています。新しい使い方を分類ごとに学べるよう、ルートのヘルプでは非表示にしています。

- `tatami list-workspaces` は現在のプロファイルに対する `tatami workspace list` です。
- `tatami list-apps <workspace>` は現在のプロファイルに対する `tatami workspace apps <workspace>` です。
- `tatami activate <workspace>` は現在のプロファイルに対する `tatami workspace activate <workspace>` です。

名前変更と複製は `config.toml` をトランザクションとして更新します。複製では設定の公開前に保存済み配置もコピーし、そのコピーに失敗すると設定を変えません。

CLI は選択シートを開かず全体を複製します。`workspace duplicate` は同じプロファイルに作るため、ワークスペースキーと有効化・割り当て・借りるキーを空にします。`profile duplicate` はプロファイルの切り替えと自動規則を空にし、ワークスペースキーはプロファイル別なので保ちます。一部だけ選ぶ場合はアプリの複製を使ってください。

<a id="run-dispatcher-commands-by-domain"></a>

<a id="which-commands-wait-for-a-result"></a>
## 完了まで待つコマンド

操作したい対象に合わせてコマンドを選びます。`profile`、`workspace`、`window`、`display`、`layout`、`app`では、ショートカットやトラックパッドのジェスチャと同じ操作を実行できます。

`profile activate`と`workspace activate`は切り替えが終わるまで待ちます。成功時は`completed`を返し、失敗時はエラーを知らせます。一時スペースは借りるときだけ開きます。`workspace borrow from <workspace>`を使ってください。

多くのウインドウ操作や配置コマンドは、Tatamiが受け付けた時点で`accepted`を返します。画面が変わらない場合もあります。たとえば左にタイルがなければ、`window focus left`を実行してもフォーカスは移りません。

切り替えコマンドがタイムアウトしたり中断されたりしたら、再実行の前に現在の状態を確認してください。2回実行すると最初の変更が元に戻る場合があります。

<a id="profiles-and-workspaces"></a>
### プロファイルとワークスペース

|コマンド|動作|
| --- | --- |
|`profile activate <profile>`|プロファイルを切り替え、完了するまで待ちます。|
|`workspace activate <workspace> [--profile …]`|ワークスペースと必要なら所属プロファイルを有効化し、完了を待ちます。|
|`workspace next` / `previous` / `recent`|一覧の次または前のワークスペースに切り替えるか、直前に使ったワークスペースに戻ります。|
|`workspace move-app next` / `previous`|選択中のアプリを次または前のワークスペースに移して切り替えます。現在のプロファイルにあるほかのワークスペースからは外れます。|
|`workspace assign-app to <workspace> [--profile …]`|既存の所属を残してアプリを追加し、必要ならプロファイルを変えて対象を開きます。|
|`workspace assign-app next` / `previous` / `recent`|既存の所属を残して追加し、相対位置のワークスペースに切り替えます。|
|`workspace borrow from <workspace>`|現在のプロファイルからワークスペースを借ります。位置を固定していればすぐに開き、それ以外の場合は方向を選びます。|
|`workspace borrow next` / `previous` / `recent`|次、前、または直前に使ったワークスペースを借ります。|
|`workspace dismiss-borrow`|ポインタがある画面で、借りているワークスペースを戻します。|

アプリの割り当てや表示方法を保存するコマンドは、初期設定では確認画面を表示します。確定すると設定が変わり、同じ場所に結果が表示されます。設定の「一般」で操作ごとに確認の有無を選べます。「次回から確認しない」を選んで確定すると、その操作だけ次回から確認を省きます。キャンセルすると引き続き確認します。

<a id="windows-and-displays"></a>
### ウインドウと画面

|コマンド|動作|
| --- | --- |
|`window focus left` / `right` / `up` / `down`|隣のタイルウインドウへフォーカスを移します。|
|`window cycle next` / `previous`|表示中の Tatami ワークスペース内で順に切り替えます。|
|`window resize grow` / `shrink`|選んだ BSP 分割を一段階調整します。|
|`window swap left` / `right` / `up` / `down`|選んだウインドウと隣のウインドウを入れ替えます。指定した方向にウインドウがない場合は、分割を調整してその方向に配置します。|
|`window toggle-fullscreen`|現在のmacOSデスクトップのまま、選んだウインドウをワークスペースいっぱいに広げます。もう一度実行すると元の配置に戻ります。|
|`window toggle-floating`|このワークスペースで、選んだアプリを「常に手前」と「タイル表示」で切り替えます。未登録なら追加し、「常に手前」を解除しても登録は残ります。|
|`window toggle-shared-floating`|ワークスペースをまたいで「常に手前」を切り替えます。選んだアプリが共有アプリに未登録なら追加します。解除しても共有したままタイル表示になります。|
|`display focus next` / `previous`|隣の画面のワークスペースへフォーカスを移します。|

CLI とジェスチャの切り替えは即時に行います。修飾キーを押し続ける一覧は、実際のグローバルショートカット専用です。

<a id="layout-and-tiling"></a>
### 配置とタイル表示

|コマンド|動作|
| --- | --- |
|`layout toggle-orientation`|選んだ分割の向きを切り替えます。|
|`layout balance`|分割方向、タイルの順序、スタックを保ち、行の高さと列の幅をそろえます。自動均等化の設定には左右されません。|
|`layout reset`|現在のタイル順で `splitType` に従って分割し直します。スタックは維持します。|
|`layout toggle-tiling`|すべてのディスプレイで自動タイル表示を一時停止または再開します。ワークスペースの切り替えは引き続き使えます。|

自動均等化をオフにして `tatami layout balance` でレイアウトを組み直していたスクリプトでは、その処理を `tatami layout reset` に変更してください。どちらのコマンドも、借りたワークスペースを含め、フォーカス中のタイルがあるワークスペースに適用されます。フォーカス中のウインドウがタイル表示の対象外の場合、配置は変わりません。

<a id="focused-app"></a>
### フォーカス中のアプリ

|コマンド|動作|
| --- | --- |
|`app toggle-workspace`|現在のワークスペースに所属していれば外し、そうでなければ同じプロファイルの別のワークスペースから移してタイル表示にします。|
|`app toggle-shared`|選んだアプリをタイル表示の共有アプリに追加し、すでに共有なら外します。|

<a id="hooks"></a>
### フック

`tatami hook list` は無効・不正な項目も含め全フックを表示します。**設定 → フック**で管理するか、`config.toml` の `[[hooks]]` を編集できます。手での変更も即時に反映します。

イベントは `tatamiLaunched`、`profileChanged`、`workspaceActivated`、`hud` です。`tatamiLaunched` は起動後にプロファイルを決めてから各プロセスで一度発生し、プロファイルを含み `previousProfile`、`workspace`、`display`、`hud` は省きます。起動時の `profileChanged` とは別で、両方を購読できます。`hud` は SketchyBar などへ短い操作情報を渡します。

実行ファイルと各引数は別フィールドで、先頭は `command[0]`、残りは argv になります。シェル結合、空白分割、引用符解釈、変数展開は行いません。必要なら `/bin/zsh` を選び、`-lc` とスクリプトを別引数にします。fish は `which fish` のパスに `-c` と本文を渡します。`command ls` はユーザーの `ls` 関数を避けます。標準入力を読むコマンドにはフックの JSON イベントが届きます。

イベント、標準入力、環境、作業フォルダ、時間制限の詳しい規則は[設定ガイド](https://tatami.pangmo5.dev/ja/configuration.html#hooks)にあります。

<a id="json-output-and-exit-status"></a>
## JSON 出力と終了状態

`--json`はコマンドの末尾に付けます。`tatami profile list --json`のように指定してください。`tatami --json profile list`のようにサブコマンドの前に付けるとエラーになります。

例：

```sh
tatami profile list --json
tatami workspace apps "Coding" --profile "Dual" --json
tatami window focus left --json
```

コマンドが成功するとJSONが標準出力に書き出されます。以下は操作を受け付けたときの例です。

```json
{
  "command": "window.focus.left",
  "title": "Focus left",
  "status": "accepted"
}
```

スクリプトでは`command`と`status`を使います。`title`は表示用で、起動中のアプリの言語によって変わります。プロファイル、ワークスペース、アプリ、フックの照会や変更では、識別子と関連情報を含むオブジェクトが返されます。

引数解析後の失敗は標準エラーに `{"error":"…"}` を書き、非ゼロで終了します。ArgumentParser の案内は平文です。`--json` の要求に古いアプリが平文を返す場合、新しい CLI は機械可読データとして扱わず拒否します。

<a id="socket-and-development-isolation"></a>
## ソケットと開発環境の分離

既定では両プロセスがユーザーの Darwin 一時フォルダの `tatami.socket` を使います。開発用に分けるには `TATAMI_SOCKET_PATH` を絶対パスにし、アプリと CLI に同じ値を渡します。

```sh
socket="${TMPDIR%/}/tatami-example.socket"
TATAMI_SOCKET_PATH="$socket" /path/to/Tatami.app/Contents/MacOS/Tatami &
TATAMI_SOCKET_PATH="$socket" /path/to/tatami workspace list
```

ソケットはアプリが持ちます。起動していない場合、CLI は非ゼロで終了して Tatami の起動確認を案内します。

<a id="scripting-examples"></a>
## スクリプトの例

UUID で選び、`jq` で JSON の規則を確認します。

```sh
profile_id="$(tatami profile list --json | jq -r '.[] | select(.isActive).id')"
tatami workspace list --profile "$profile_id" --json \
  | jq -r '.[] | [.id, .name, .kind] | @tsv'
```

スクリプトの次の処理に進む前に、Tatamiがリクエストを受け付けたことを確認します。

```sh
if ! result="$(tatami layout balance --json)"; then
  printf 'Tatami layout command failed\n' >&2
  exit 1
fi
printf '%s\n' "$result" | jq -e '.status == "accepted"' >/dev/null
```
