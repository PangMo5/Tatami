<!-- LANGUAGE-LINKS:START -->
[English](../CLI.md) · [한국어](CLI.md) · [日本語](../ja/CLI.md) · [简体中文](../zh-Hans/CLI.md) · [繁體中文](../zh-Hant/CLI.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami-command-line-reference"></a>
# Tatami 명령줄 가이드

`tatami` 명령은 실행 중인 Tatami 앱을 제어해요. 먼저 앱을 여세요. 설정 창을 닫아도 메뉴 막대에서 계속 실행돼요.

<a id="install"></a>
## 설치

**설정 → 일반 → 명령줄 → 설치**를 선택하면 `/usr/local/bin/tatami`에 심볼릭 링크가 생겨요. 링크를 설치하거나 제거할 때 macOS가 관리자 암호를 요청해요. 같은 위치에서 앱을 업데이트하면 CLI도 함께 업데이트돼요. 앱을 옮기거나 이름을 바꾸면 링크를 다시 설치하세요.

실행 파일과 실행 중인 앱을 모두 확인해요.

```sh
tatami --version     # bundled CLI version, no app connection required
tatami version       # version reported by the running Tatami app
```

내 작업 공간에서 [영상 속 스크립트](https://tatami.pangmo5.dev/ko/#demo-cli)를 써 보세요. 첫 명령으로 목록을 확인한 뒤 예시 이름 `Design`, `Notes` 대신 내 작업 공간 이름을 넣으세요. 마지막 명령은 두 번째 공간을 첫 번째 공간 옆에 빌려와요.

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

어느 쪽에 둘지 물으면 방향키나 H, J, K, L로 고르세요. 포인터가 있는 화면에서 빌려온 작업 공간을 돌려보내려면 `tatami workspace dismiss-borrow` 명령을 실행하세요.

<a id="command-overview"></a>
## 명령 개요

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

설치한 버전에서 쓸 수 있는 명령은 `tatami help` 또는 `tatami help <command>`로 확인하세요. 특정 명령의 사용법을 보려면 명령 끝에 `--help`를 붙이세요.

<a id="select-profiles-and-workspaces"></a>
## 프로필과 작업 공간 선택

`<profile>`, `<workspace>` 자리에는 현재 이름이나 UUID를 넣으세요. 작업 공간 이름은 `--profile` 옵션을 생략하면 현재 프로필에서 찾아요. 작업 공간 UUID는 전체에서 고유하므로 `--profile` 옵션 없이도 다른 프로필의 작업 공간을 지정할 수 있어요. 다만 `workspace borrow from` 명령으로는 현재 프로필의 작업 공간만 빌려올 수 있어요. 필요한 경우 먼저 프로필을 바꾸세요.

검색 범위 안에서 이름이 겹치면 아무것도 바꾸지 않고 실패하며 후보 UUID를 모두 보여줘요. 그중 하나로 다시 실행해주세요.

기존 스크립트를 위해 예전 명령도 호환 별칭으로 남겨뒀어요. 새 사용법은 분야별로 익힐 수 있도록 최상위 도움말에서는 숨겨요.

- 현재 프로필에서 `tatami list-workspaces` 명령을 실행하면 `tatami workspace list` 명령과 같은 결과가 나와요.
- 현재 프로필에서 `tatami list-apps <workspace>` 명령을 실행하면 `tatami workspace apps <workspace>` 명령과 같은 결과가 나와요.
- 현재 프로필에서 `tatami activate <workspace>` 명령을 실행하면 `tatami workspace activate <workspace>` 명령과 같은 결과가 나와요.

프로필이나 작업 공간의 이름을 바꾸거나 복제할 때는 변경 사항을 `config.toml` 파일에 한 번에 저장해요. 복제할 때는 저장해 둔 창 배치도 먼저 복사해요. 복사에 실패하면 설정은 그대로예요.

CLI에서 복제하면 항목 전체를 복사해요. `workspace duplicate` 명령은 같은 프로필에 복사본을 만들기 때문에 작업 공간 키와 전환·앱 추가·빌려오기 단축키를 비워 둬요. `profile duplicate` 명령은 새 프로필의 전환 단축키와 자동 전환 규칙만 비워 둬요. 작업 공간 단축키는 프로필마다 따로 쓰므로 그대로 유지해요. 작업 공간이나 앱, 설정, 저장한 배치를 골라서 복사하려면 앱에서 ‘복제’를 사용하세요.

<a id="run-dispatcher-commands-by-domain"></a>

<a id="which-commands-wait-for-a-result"></a>
## 전환이 끝날 때까지 기다리는 명령

제어할 대상에 맞게 명령을 고르세요. `profile`, `workspace`, `window`, `display`, `layout`, `app` 명령은 단축키와 트랙패드 제스처로 실행하는 동작을 지원해요.

`profile activate`, `workspace activate` 두 명령은 전환이 끝날 때까지 기다려요. 성공하면 `completed` 상태를 반환하고 실패하면 오류를 알려줘요. 임시 공간은 빌려오기로만 열 수 있으니 `workspace borrow from <workspace>` 명령을 사용하세요.

대부분의 창 조작·배치 명령은 Tatami가 요청을 받는 즉시 `accepted` 상태를 반환해요. 화면에 변화가 없을 수도 있어요. 예를 들어 왼쪽에 창이 없으면 `window focus left` 명령을 실행해도 포커스가 옮겨가지 않아요.

전환 명령이 중간에 끊기거나 시간 제한을 넘기면 현재 상태부터 확인하세요. 켜고 끄는 명령은 두 번 실행하면 원래 상태로 돌아갈 수 있어요.

<a id="profiles-and-workspaces"></a>
### 프로필과 작업 공간

|명령|동작|
| --- | --- |
|`profile activate <profile>`|프로필을 바꾸고 전환이 끝날 때까지 기다려요.|
|`workspace activate <workspace> [--profile …]`|필요하면 먼저 해당 프로필로 전환한 뒤, 작업 공간이 열릴 때까지 기다려요.|
|`workspace next` / `previous` / `recent`|목록에서 다음이나 이전 작업 공간으로 이동하거나, 직전에 쓴 작업 공간으로 돌아가요.|
|`workspace move-app next` / `previous`|선택한 앱을 다음이나 이전 작업 공간으로 옮기고 그곳으로 전환해요. 현재 프로필의 다른 작업 공간에서는 이 앱이 빠져요.|
|`workspace assign-app to <workspace> [--profile …]`|선택한 앱을 다른 작업 공간에도 추가하고 그곳으로 전환해요. 필요하면 프로필도 바꿔요. 기존 작업 공간에서도 이 앱을 계속 쓸 수 있어요.|
|`workspace assign-app next` / `previous` / `recent`|선택한 앱을 다음, 이전 또는 최근 작업 공간에도 추가하고 그곳으로 전환해요. 기존 배정은 그대로예요.|
|`workspace borrow from <workspace>`|현재 프로필의 작업 공간을 빌려와요. 방향을 정해 뒀다면 바로 열리고, 정하지 않았다면 어느 쪽에 둘지 물어요.|
|`workspace borrow next` / `previous` / `recent`|다음 작업 공간, 이전 작업 공간 또는 직전에 쓴 작업 공간을 빌려와요.|
|`workspace dismiss-borrow`|포인터가 있는 화면에서 빌려온 작업 공간을 돌려보내요.|

앱 배정이나 창 표시 방식을 저장하는 명령은 기본적으로 확인창을 띄워요. 확인해야 설정이 바뀌고 같은 창에서 결과를 볼 수 있어요. **설정 → 일반 → 변경 전 확인**에서 동작별로 정할 수 있어요. ‘다시 보지 않기’를 선택하고 확인하면 그 동작만 다음부터 바로 실행돼요. 취소하면 계속 물어봐요.

<a id="windows-and-displays"></a>
### 창과 화면

|명령|동작|
| --- | --- |
|`window focus left` / `right` / `up` / `down`|이웃한 타일링 창으로 포커스를 옮겨요.|
|`window cycle next` / `previous`|현재 보이는 Tatami 작업 공간 안에서 창을 전환해요.|
|`window resize grow` / `shrink`|선택한 창이 속한 영역의 분할 비율을 한 단계 조절해요.|
|`window swap left` / `right` / `up` / `down`|선택한 창을 이웃한 창과 맞바꿔요. 그쪽에 창이 없으면 분할 방식을 바꿔 원하는 쪽에 배치해요.|
|`window toggle-fullscreen`|선택한 창을 작업 공간에 가득 채워요. 한 번 더 실행하면 원래 배치로 돌아와요. macOS 데스크탑은 바뀌지 않아요.|
|`window toggle-floating`|이 작업 공간에서 선택한 앱을 항상 위에 두거나 타일링해요. 아직 작업 공간에 없는 앱은 추가해요. 항상 위를 꺼도 이 공간에 남아요.|
|`window toggle-shared-floating`|여러 작업 공간에서 선택한 앱을 항상 위에 둬요. 공용 앱이 아니면 공용 앱에 추가해요. 다시 실행하면 공용 앱으로 유지하면서 창을 타일링해요.|
|`display focus next` / `previous`|옆 디스플레이에 열려 있는 작업 공간으로 포커스를 옮겨요.|

CLI나 제스처로 창을 전환하면 바로 다음 창으로 이동해요. 보조 키를 누르는 동안 창 목록을 보려면 전역 단축키를 사용하세요.

<a id="layout-and-tiling"></a>
### 배치와 타일링

|명령|동작|
| --- | --- |
|`layout toggle-orientation`|선택한 창이 속한 영역을 나누는 방향을 바꿔요.|
|`layout balance`|분할 방향과 타일 순서, 스택을 유지하면서 행 높이와 열 너비를 고르게 맞춰요. 자동 균등 배치 설정과 관계없이 동작해요.|
|`layout reset`|타일 순서를 유지하고 `splitType` 설정에 따라 공간을 다시 나눠요. 한 타일에 모아 둔 창은 계속 함께 표시해요.|
|`layout toggle-tiling`|모든 디스플레이에서 타일링을 일시 정지하거나 재개해요. 작업 공간 전환은 계속 사용할 수 있어요.|

자동 균등 배치를 끄고 `tatami layout balance` 명령으로 배치를 다시 만들었다면 스크립트의 해당 명령을 `tatami layout reset` 명령으로 바꿔 주세요. 두 명령 모두 선택한 타일이 속한 작업 공간에 적용돼요. 빌려온 작업 공간도 마찬가지예요. 타일링 대상이 아닌 창에 포커스가 있으면 배치가 바뀌지 않아요.

<a id="focused-app"></a>
### 선택한 앱

|명령|동작|
| --- | --- |
|`app toggle-workspace`|현재 작업 공간에 이미 추가한 앱이면 여기서 빼요. 그 외에는 같은 프로필의 다른 작업 공간에서 이곳으로 옮기고 창을 타일로 배치해요.|
|`app toggle-shared`|선택한 앱을 공용 앱에 추가해 타일로 배치해요. 이미 공용 앱이면 목록에서 빼요.|

<a id="hooks"></a>
### 훅

`tatami hook list` 명령으로 꺼 둔 훅과 설정에 오류가 있는 훅까지 모두 확인할 수 있어요. **설정 → 훅**에서 훅을 추가하거나 수정·삭제하고, 켜거나 끌 수 있어요. `config.toml` 파일에서 `[[hooks]]` 항목을 직접 수정해도 바로 반영돼요.

지원하는 이벤트는 네 가지예요. `tatamiLaunched`, `profileChanged`, `workspaceActivated`, `hud` 중에서 고르세요. `tatamiLaunched` 이벤트는 앱이 시작되면서 사용할 프로필을 정한 뒤 프로세스마다 한 번 발생해요. 이벤트 데이터에는 선택한 프로필이 들어가고 `previousProfile`, `workspace`, `display`, `hud` 필드는 빠져요. 시작할 때 발생하는 `profileChanged` 이벤트와 별개라서 둘 다 받거나 하나만 받을 수 있어요. `hud` 이벤트로 SketchyBar 같은 도구에 짧은 화면 알림을 전달할 수 있어요.

설정에서 실행 파일과 인자를 각각 다른 칸에 입력하세요. 실행 파일은 `command[0]`에, 인자는 그 뒤에 입력한 순서대로 들어가요. Tatami는 이 값을 셸 명령으로 합치거나 공백으로 다시 나누지 않아요. 따옴표와 변수도 입력한 그대로 전달해요. 셸 문법을 쓰려면 실행 파일로 `/bin/zsh` 경로를 지정하고 `-lc` 옵션과 스크립트를 별도 인자로 넣으세요. fish는 `which fish` 명령으로 경로를 확인한 뒤 `-c` 옵션과 명령문을 따로 넣으세요. 예를 들어 `command ls` 명령은 사용자가 정의한 `ls` 함수를 건너뛰어요. 표준 입력을 읽는 명령에는 훅 이벤트가 JSON으로 전달돼요.

이벤트와 표준 입력, 환경 변수, 작업 폴더, 시간 제한에 관해서는 [설정 가이드](https://tatami.pangmo5.dev/ko/configuration.html#hooks)를 확인하세요.

<a id="json-output-and-exit-status"></a>
## JSON 출력과 종료 상태

`--json` 옵션은 `tatami profile list --json`처럼 명령 끝에 붙이세요. `tatami --json profile list`처럼 하위 명령 앞에 두면 사용법 오류가 나요.

예시:

```sh
tatami profile list --json
tatami workspace apps "Coding" --profile "Dual" --json
tatami window focus left --json
```

명령이 성공하면 표준 출력으로 JSON을 보내요. 아래는 창 조작 요청을 받았을 때의 응답이에요.

```json
{
  "command": "window.focus.left",
  "title": "Focus left",
  "status": "accepted"
}
```

스크립트에서는 `command`, `status` 필드를 기준으로 결과를 판단하세요. `title` 필드는 앱 언어에 따라 달라지는 표시용 문구예요. 프로필, 작업 공간, 앱, 훅을 조회하거나 설정을 변경하는 명령은 식별자와 관련 정보가 담긴 객체를 반환해요.

인자를 해석한 뒤 오류가 나면 표준 오류에 `{"error":"…"}` 형식으로 기록하고 0이 아닌 코드로 종료해요. ArgumentParser의 사용법과 도움말은 일반 텍스트로 표시돼요. `--json` 옵션을 지정했는데 실행 중인 구버전 앱이 일반 텍스트를 보내면 새 CLI는 오류를 반환해요.

<a id="socket-and-development-isolation"></a>
## 소켓과 개발 환경 분리

기본적으로 앱과 CLI는 현재 사용자의 macOS 임시 폴더에 있는 `tatami.socket` 소켓을 함께 써요. 개발용 앱과 CLI를 따로 실행하려면 양쪽 모두 `TATAMI_SOCKET_PATH`에 같은 절대 경로를 지정하세요.

```sh
socket="${TMPDIR%/}/tatami-example.socket"
TATAMI_SOCKET_PATH="$socket" /path/to/Tatami.app/Contents/MacOS/Tatami &
TATAMI_SOCKET_PATH="$socket" /path/to/tatami workspace list
```

소켓은 앱이 소유해요. 앱이 꺼져 있으면 CLI는 실패 코드로 끝나고 Tatami 실행 여부를 확인하라고 알려줘요.

<a id="scripting-examples"></a>
## 스크립트 예시

UUID로 대상을 지정하고 `jq` 명령으로 JSON 응답을 확인해요.

```sh
profile_id="$(tatami profile list --json | jq -r '.[] | select(.isActive).id')"
tatami workspace list --profile "$profile_id" --json \
  | jq -r '.[] | [.id, .name, .kind] | @tsv'
```

스크립트의 다음 단계로 넘어가기 전에 Tatami가 요청을 받았는지 확인해요.

```sh
if ! result="$(tatami layout balance --json)"; then
  printf 'Tatami layout command failed\n' >&2
  exit 1
fi
printf '%s\n' "$result" | jq -e '.status == "accepted"' >/dev/null
```
