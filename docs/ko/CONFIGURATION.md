<!-- LANGUAGE-LINKS:START -->
[English](../CONFIGURATION.md) · [한국어](CONFIGURATION.md) · [日本語](../ja/CONFIGURATION.md) · [简体中文](../zh-Hans/CONFIGURATION.md) · [繁體中文](../zh-Hant/CONFIGURATION.md)
<!-- LANGUAGE-LINKS:END -->

<a id="configuration"></a>
# 설정 가이드

기본 설정 파일은 다음 위치에 있어요.

```
~/.config/tatami/config.toml
```

`$XDG_CONFIG_HOME` 환경 변수를 설정했다면 파일 경로는 `$XDG_CONFIG_HOME/tatami/config.toml`이에요. 처음 실행할 때 파일이 생겨요. 앱에서 바꾼 설정은 이 파일에 저장되고, 텍스트 편집기로 지원되는 항목을 바꾸면 실행 중인 앱에 반영돼요.

설정 → 일반에서 ‘가이드 설정 실행…’을 열고 ‘작업 공간 만들기’를 선택하세요. 기존 구성을 확인하거나 ‘AI로 작업 공간 제안 받기’를 펼쳐 보세요. 처음부터 직접 배치하려면 ‘직접 수동으로 구성하기’를 여세요. 앱을 추가한 뒤에는 ‘작업 공간 직접 수정’에서 수정할 수 있어요.

앱과 작업 방식에 맞는 태그를 고르세요. 설치된 CLI에 요청하거나 기존 대화에 프롬프트를 붙여 넣을 수 있어요. 지원되는 Mac에서는 Apple Intelligence도 쓸 수 있어요. 제안을 적용하기 전에 구성을 확인하세요. 실제 창을 쓰는 실습에는 동의와 손쉬운 사용 권한이 필요해요. 실습 중에는 변경 사항이 바로 저장돼요.

Tatami는 프롬프트를 만들 때 창 제목이나 화면 이미지를 수집하지 않아요. CLI는 프롬프트를 외부 서비스로 보낼 수 있어요. 내용을 먼저 확인하려면 프롬프트를 복사한 뒤 읽어 보고 대화에 붙여 넣으세요.

외부 프로그램에서 설정을 저장할 때는 `NSFileCoordinator`에 참여하거나, 임시 파일에 쓴 뒤 `config.toml` 파일을 원자적으로 교체해야 해요. Tatami가 설정을 저장하는 도중에 다른 프로그램이 파일을 교체하면 충돌을 감지해 변경을 거부해요. `config.toml` 파일을 열어 둔 사이에 다른 프로세스가 경로를 교체해도 기존 파일 디스크립터는 여전히 이전 파일을 가리켜요. 그 상태에서 내용을 지우거나 계속 쓰는 방식은 지원하지 않아요. 임시 파일을 쓴 뒤 원자적으로 교체하는 편집기를 사용하세요.

파일은 네 부분으로 나뉘어요.

- **`[settings.*]`:** 아래에서 설명하는 전체 설정
- `[[sharedApps]]`에는 모든 작업 공간에서 쓸 공용 앱을 넣어요. 앱마다 타일링, 항상 위, 그대로 두기 중 하나를 정할 수 있어요.
- **`[[profiles]]`:** 작업 공간과 앱 배정
- **`[[hooks]]`** · 앱 실행, 프로필이나 작업 공간 전환, 화면 알림을 계기로 실행할 프로그램

<a id="search-settings"></a>
## 설정 검색

설정을 연 상태에서 Command-F를 누르거나 검색창을 사용해요. 현재 화면 언어와 영어 설정 이름, 설명, 지정한 단축키 기호, FFM·MFF 같은 약어로 검색할 수 있어요. 여러 단어를 입력하면 모두 같은 설정 항목에 일치해야 해요. 결과를 선택하면 해당 분류를 열고 항목으로 스크롤해 강조해요. 검색창을 비우거나 검색창에서 Escape를 누르면 분류 목록으로 돌아가요.

설정 항목과 섹션 이름을 검색해요. 작업 공간 이름, 앱 등록 목록, 훅 내용이나 임의의 설정값은 검색하지 않아요.

<a id="shortcut-syntax"></a>
## 단축키 문법

skhd 형식으로 적어요. 보조 키를 여러 개 쓸 때는 `+` 기호로 연결하고, ` - ` 뒤에 키를 적으세요. 보조 키는 생략할 수 있어요.

```
ctrl + alt - h
alt + shift - tab
ctrl + alt + shift + cmd - z
```

보조 키로는 `ctrl`, `alt`(Option), `shift`, `cmd` 중에서 고를 수 있어요. 일반 키로는 문자, 숫자, `tab`, `return`, 방향키(`left`/`right`/`up`/`down`), 문장부호 등을 쓸 수 있어요.

<a id="settingsgeneral"></a>
## `[settings.general]`

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`launchAtLogin`|bool|`false`|로그인할 때 시작하도록 Tatami를 로그인 항목에 등록해요.|
|`updateChannel`|string|`"stable"`|안정 버전만 받으려면 `"stable"`, 공개 미리보기도 받으려면 `"nightly"` 값을 사용하세요. 값이 없거나 올바르지 않으면 `"stable"` 설정을 적용해요.|
|`checkForUpdatesAutomatically`|bool|`true`|선택한 채널에서 새 버전을 주기적으로 확인해요.|
|`checkInterval`|string|`"daily"`|백그라운드 업데이트 확인 주기: `hourly`, `daily`, `weekly`.|
|`debugLogging`|bool|`false`|진단 이벤트를 `~/.config/tatami/tatami.log`에 추가해요. 처음 켤 때 기존 내용은 비워요.|

<a id="update-channels"></a>
### 업데이트 채널

**설정 → 일반 → 업데이트**에서 **안정 버전** 또는 **나이틀리**를 선택하세요. 나이틀리 설치 파일로 앱을 설치해도 채널 설정은 바뀌지 않아요. **안정 버전**으로 돌아가면 나이틀리 안내가 중단돼요. 지금 설치한 버전은 더 새로운 안정 버전이 나올 때까지 그대로 유지돼요.

배포 시스템은 매일 `main` 브랜치를 확인해요. 최신 안정 버전과 직전 나이틀리 모두에 없는 앱 변경 사항이 있을 때만 새 나이틀리를 배포해요. 문서만 바뀐 날에는 배포하지 않아요.

업데이트 채널과 확인 주기는 따로 정할 수 있어요. 자동 확인을 꺼도 **업데이트 확인…** 메뉴에서 언제든 새 버전을 확인할 수 있어요.

<a id="settingsconfirmations"></a>
## `[settings.confirmations]`

동작별로 확인 여부를 고를 수 있어요. 기본으로 모두 켜져 있어요. ‘다시 보지 않기’를 선택하고 실행하면 해당 동작의 확인만 꺼져요. 취소하면 설정을 유지해요. 기존 전체 확인 설정은 각 항목으로 이전하며, 직접 지정한 항목이 우선해요.

|키|기본값|동작|
| --- | --- | --- |
|`addWorkspaceApp`|`true`|작업 공간에 앱 지정|
|`moveWorkspaceApp`|`true`|작업 공간 사이에서 앱 이동|
|`removeWorkspaceApp`|`true`|작업 공간에서 앱 제거|
|`floatWorkspaceApp`|`true`|작업 공간 앱을 항상 위로 변경|
|`tileWorkspaceApp`|`true`|작업 공간 앱을 타일링으로 변경|
|`unmanageWorkspaceApp`|`true`|작업 공간 앱을 그대로 두기로 변경|
|`addSharedApp`|`true`|공용 앱 추가|
|`removeSharedApp`|`true`|공용 앱 제거|
|`floatSharedApp`|`true`|공용 앱을 항상 위로 변경|
|`tileSharedApp`|`true`|공용 앱을 타일링으로 변경|
|`unmanageSharedApp`|`true`|공용 앱을 그대로 두기로 변경|
|`deleteWorkspace`|`true`|작업 공간 삭제|
|`deleteProfile`|`true`|프로필 삭제|
|`deleteWorkspaceChain`|`true`|작업 공간 체인 삭제|
|`deleteHook`|`true`|훅 삭제|
|`removeOverlayException`|`true`|창 표시 예외 제거|
|`copyWorkspace`|`true`|작업 공간 설정 복사|
|`copyProfile`|`true`|프로필 설정 복사|
|`resetSetup`|`true`|설정 안내 처음부터 다시 시작|
|`reloadSetup`|`true`|설정 안내 초안 다시 불러오기|
|`applySetup`|`true`|설정 안내 초안 적용|
|`applySetupRecommendation`|`true`|설정 추천 적용|
|`deleteSetupWorkspace`|`true`|설정 초안에서 작업 공간 삭제|
|`deleteSetupProfile`|`true`|설정 초안에서 프로필 삭제|
|`uninstallCLI`|`true`|명령줄 도구 제거|

<a id="settingsvisibility"></a>
## `[settings.visibility]`

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`overlayAwareApps`|string[]|`[]`|일반 창 위에 조작 창을 띄우는 앱의 번들 ID예요. 등록한 앱의 조작 창이 일반 창과 다른 WindowServer 레이어에 보이고 손쉬운 사용에서 최상위 창으로 확인되면 앱을 숨기지 않아요. 이때 앱의 일반 창은 포커스 이동, 창 전환, 배치, 드래그, 앱 추가 대상에서 빠져요. Mission Control에는 보일 수 있어요.|

앱별로 명시한 예외이며, 모든 떠 있는 창에 적용하는 규칙은 아니에요. 조건에 맞는 최상위 창이 없으면 일반 숨기기를 적용하고, 작업 공간·빌려오기 표시를 바꿀 때마다 다시 확인해요.

```toml
[settings.visibility]
overlayAwareApps = ["notion.id"]
```

증상과 앱 예시, 설정 화면의 조작 순서는 [문제 해결](https://github.com/PangMo5/Tatami/blob/main/docs/ko/TROUBLESHOOTING.md#a-floating-control-disappears-or-brings-its-app-back)에서 확인해요.

<a id="settingsmenubar"></a>
## `[settings.menuBar]`

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`showWorkspaceIcon`|bool|`true`|메뉴 막대에 활성 작업 공간 아이콘을 보여줘요.|
|`showWorkspaceName`|bool|`true`|메뉴 막대에 활성 작업 공간 이름을 보여줘요.|
|`showProfileIcon`|bool|`true`|프로필이 여러 개일 때 활성 프로필 아이콘을 보여줘요.|
|`showProfileName`|bool|`false`|프로필이 여러 개일 때 활성 프로필 이름을 보여줘요.|

<a id="settingshud"></a>
## `[settings.hud]`

동작 결과를 화면에 잠시 보여줘요. 설정 파일에서는 호환성을 위해 `hud` 이름을 그대로 쓰고, 앱에서는 **화면 알림**이라고 불러요. `enabled` 항목에서 모든 알림을 한꺼번에 켜거나 끌 수 있어요. 나머지 항목은 어떤 동작에 알림을 표시할지 정해요.

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`enabled`|bool|`true`|모든 화면 알림의 전체 스위치예요.|
|`workspaceSwitch`|bool|`true`|전환할 때 작업 공간 이름을 보여줘요.|
|`windowCycle`|bool|`true`|창 전환 보조 키를 누르고 있으면 앱·창 목록이 나타나요. 단축키나 화살표로 이동하고 Return·보조 키 해제·클릭으로 선택해요. Escape로 취소하며 짧게 누를 때는 목록을 띄우지 않아요.|
|`profileSwitch`|bool|`true`|수동·자동으로 프로필을 바꿀 때 이름을 보여줘요.|
|`floating`|bool|`true`|작업 공간 앱과 공용 앱의 항상 위 상태 변경을 알려줘요. 키 이름은 호환성을 위해 유지해요.|
|`appMembership`|bool|`true`|앱을 작업 공간이나 공용 앱에 추가·제거했음을 알려줘요.|
|`tilingPaused`|bool|`true`|타일링을 멈추거나 다시 시작할 때 보여줘요.|
|`fullscreen`|bool|`true`|창 확대를 시작하거나 끝냈음을 알려줘요.|
|`borrow`|bool|`true`|빌려오기·돌려보내기와 방향 선택 안내를 보여줘요.|
|`layout`|bool|`true`|배치 균등과 배치 초기화 결과를 화면에 알려줘요.|
|`position`|string|`"top"`|짧은 화면 알림의 위치예요. `topLeading`, `top`, `topTrailing`, `leading`, `center`, `trailing`, `bottomLeading`, `bottom`, `bottomTrailing` 중에서 골라요. 앱·창 선택 목록은 별도로 가운데에 나타나요.|
|`size`|string|`"default"`|짧은 화면 알림의 전체 크기예요. `small`, `default`, `large` 중에서 골라요. 앱·창 선택 목록은 고정 크기를 유지해요.|
|`durationMs`|int|`900`|나타나고 사라지는 애니메이션 사이에 완전히 보이는 시간(ms)이에요. 후속 안내가 있으면 두 배 오래 보여줘요.|

<a id="settingslayout"></a>
## `[settings.layout]`

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`gapInner`|int|`8`|이웃한 타일링 창 사이의 픽셀 간격이에요.|
|`gapOuter`|int|`8`|타일과 화면 가장자리 사이의 픽셀 간격이에요.|
|`autoBalance`|string|`"none"`|창을 추가하거나 제거할 때 자동으로 크기를 맞출 방향을 선택해요. 끄기(`none`), 행(`horizontal`), 열(`vertical`), 양쪽(`both`) 중에서 고를 수 있어요. 복원한 창은 저장된 비율을 유지해요. 이전 설정에서 `true`는 양쪽(`both`), `false`는 끄기(`none`)에 해당해요.|
|`splitType`|string|`"auto"`|새 창을 추가하거나 배치를 초기화할 때 공간을 나누는 방향이에요. `auto` 설정은 남은 공간의 모양에 맞춰 방향을 정해요. 위아래로 나누려면 `horizontal`, 좌우로 나누려면 `vertical` 값을 쓰세요.|
|`windowPlacement`|string|`"second"`|새 창을 분할 영역의 어느 쪽에 놓을지 정해요. 위쪽이나 왼쪽에 두려면 `first`, 아래쪽이나 오른쪽에 두려면 `second` 값을 쓰세요.|
|`adaptToAppMinimumSizes`|bool|`false`|앱이 지정한 크기보다 작아지지 않으면 그에 맞춰 창을 나누는 비율을 자동으로 조절해요. 확인한 최소 크기는 현재 실행 중에만 기억하고 `config.toml`에는 저장하지 않아요.|
|`appMinimumSizes`|table[]|`[]`|앱마다 타일링과 빌려오기에 사용할 최소 창 크기(`[[settings.layout.appMinimumSizes]]`)를 정해요. 각 항목에 `bundleIdentifier` 값을 넣으세요. 필요에 따라 `minWidth`, `minHeight` 값도 포인트 단위로 지정할 수 있어요.|

```toml
[[settings.layout.appMinimumSizes]]
bundleIdentifier = "com.tinyspeck.slackmacgap"
minWidth = 760
```

<a id="balance-and-reset-layout"></a>
### 배치 균등과 배치 초기화

**배치 균등**은 현재 분할 구조를 유지하면서 행 높이와 열 너비를 고르게 맞춰요. 스택은 타일 하나로 세고 전체 화면으로 확대한 창은 제외해요. 타일 세 개가 가로로 나란히 있으면 너비가 모두 같아져요. 왼쪽에 두 개가 위아래로 있고 오른쪽에 한 개가 있으면 양쪽의 너비가 같아지고 왼쪽 타일 두 개의 높이도 같아져요. 창 사이 간격과 창의 최소 크기도 반영해요.

**배치 초기화**는 현재 타일 순서대로 공간을 다시 나눠요. 타일이 두 개 이상이면 첫 타일이 전체 공간의 절반을 차지해요. 그다음부터는 남은 공간을 절반씩 나누고 마지막 타일이 남은 공간을 채워요. 나누는 방향은 `splitType` 설정을 따라요. 두 명령 모두 스택을 그대로 유지하고 `autoBalance` 설정과 관계없이 동작해요.

<a id="window-and-layout-restoration"></a>
### 창과 레이아웃 복원

자동 균등 배치를 켜도 작업 공간에 다시 들어가거나 저장된 창을 복원할 때 직접 조절한 비율을 유지해요. 새 창을 추가할 때는 자동 균등 배치를 적용해요.

빌려오기에서도 같은 저장 배치를 사용해요. 새 기본 배치가 저장값을 덮어쓰지 않도록, 창 알림을 반영하기 전에 저장 배치를 먼저 읽어요. 앱을 다시 실행한 뒤 작업 공간을 빌려와도 분할 방향, 비율, 전체 화면 확대 상태를 유지해요.

Tatami는 작업 공간마다 분할 방향, 비율, 전체 화면 상태를 기억해요. 창이 닫히거나 하나씩 열리는 동안에는 현재 창으로 화면을 채우고, 아직 없는 창의 자리를 보관해요. 다시 열린 창은 보관된 자리로 돌아갈 수 있어요. 크기 조절, 재배치, 전체 화면 전환처럼 직접 레이아웃을 바꾸면 현재 창을 기준으로 새로 기억해요.

어떤 창을 다시 열지는 macOS와 각 앱이 결정해요. Tatami는 열린 창에 기억한 레이아웃을 적용하며, 문서를 직접 다시 열지는 않아요. 다음 macOS 설정은 각각 다른 상황에 적용돼요.

- **시스템 설정 → 데스크탑 및 Dock**의 **응용 프로그램을 종료하면 윈도우 닫기**: 끄면 이 기능을 지원하는 앱이 다음 실행 때 창을 다시 열 수 있어요. 켜면 앱이 새 창을 열 수 있어요.
- 로그아웃·재시동·시스템 종료 대화상자의 **다시 로그인하면 윈도우 다시 열기**: 선택하면 macOS가 다음 로그인 때 앱과 창을 다시 열어요. Tatami의 **로그인 시 실행**을 켜거나 로그인 후 Tatami를 열면 저장한 레이아웃을 적용할 수 있어요.

Tatami는 문서 이름 대신 앱과 창 순서로 자리를 연결해요. 앱이 창을 다시 만드는 순서를 바꾸면 다른 문서가 같은 자리에 놓일 수 있어요. 새 창도 이전 자리를 사용할 수 있어요. 작업 공간의 **자동 열기**는 macOS의 문서 복원과 별개로 앱을 실행하는 설정이에요.

<a id="settingsfocus"></a>
## `[settings.focus]`

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`mouseFollowsFocus`|bool|`false`|포커스를 옮기거나 앱·창·작업 공간을 전환하면 포인터도 선택한 창으로 이동해요. 창을 닫거나 타일 위치를 맞바꿀 때, 분할 방향을 바꾸거나 창을 확대·복원할 때도 따라가요. ‘항상 위’나 ‘그대로 두기’로 설정한 창은 실제 위치를 기준으로 삼아요. Dock이나 Spotlight에서 앱을 열면 macOS가 앞으로 가져온 창을 따라가요. 클릭과 드래그, 창 크기 조절, 배치 균등, 배치 초기화 중에는 포인터가 움직이지 않아요.|
|`mouseHidesOnFocus`|bool|`false`|작업 공간을 바꾸면 마우스를 움직일 때까지 커서를 숨겨요.|
|`focusFollowsMouse`|bool|`false`|커서가 움직이면 그 아래 창으로 포커스를 옮겨요.|
|`refocusOnClose`|bool|`true`|선택한 창을 닫아 그 앱에 창이 하나도 남지 않으면 같은 작업 공간에서 가장 최근에 쓴 다른 창으로 포커스를 옮겨요.|
|`focusFollowsMouseIgnoreFullscreen`|bool|`true`|같은 화면 안에서는 전체 화면이나 최대화한 창으로 포커스를 옮기지 않아요. 다른 화면으로 마우스를 옮기면 포커스도 따라가요.|
|`focusFollowsMouseDisableHotkey`|string|`"Alt"`|마우스에 따른 포커스 이동을 잠시 멈출 보조 키예요. `None`, `Alt`, `Cmd`, `Ctrl`, `Shift` 중에서 골라요.|

FFM과 MFF를 사용하면 작업 공간을 옮기지 않고 화면 사이를 오갈 수 있어요. `focusFollowsMouseIgnoreFullscreen` 옵션을 켜면 같은 디스플레이의 전체 화면 창이나 최대화한 창만 포커스 이동 대상에서 빠져요. 포인터를 다른 디스플레이로 옮기면 그곳의 창으로 포커스가 이동해요. MFF는 손쉬운 사용에서 위치 정보를 아직 받지 못했어도 화면에 보이는 창의 위치를 사용해요. 사라진 창이나 더 이상 선택 대상이 아닌 창으로 포인터를 옮기지 않아요.

<a id="settingsswitching"></a>
## `[settings.switching]`

Tatami는 **모니터마다 일반 macOS 데스크탑 하나를 관리해요**. Tatami의 작업 공간은 그 데스크탑 안에서 앱과 배치를 전환해요. 다른 macOS 데스크탑이나 전체화면도 사용할 수 있어요. Tatami 작업 공간을 직접 호출하면 대상 모니터가 관리 중인 데스크탑으로 돌아와요.

Tatami는 메뉴 막대에서 시작해요. 메뉴에서 설정을 선택하면 메인 창을 열 수 있어요.

각 모니터는 Tatami가 이번 실행 중 처음 정상적으로 확인한 일반 macOS 데스크탑을 사용해요. 다른 데스크탑이나 macOS 전체화면으로 이동하면 배치를 보존하고 해당 모니터의 관리만 멈춰요. 작업 공간을 직접 선택하면 대상 모니터를 관리 중인 데스크탑으로 돌려놓은 뒤 활성화해요. 그 모니터의 다른 일반 데스크탑에 있는 대상 앱과 공용 앱의 창도 관리 중인 데스크탑으로 옮겨요. 전체화면을 해제한 뒤 다른 데스크탑으로 돌아간 창도 포함해요. 모든 데스크탑에 표시하도록 지정한 창은 그 지정을 유지해요. 그 모니터에 있는 대상 작업 공간의 앱과 공용 앱은 macOS 전체화면을 해제해요. 관계없는 앱과 다른 모니터의 전체화면은 유지해요. 앱 포커스에 따른 자동 전환이나 백그라운드 복원은 데스크탑을 돌려놓거나 전체화면을 해제하지 않아요. 전체화면 상태에서 Tatami를 켰다면 처음 작업 공간을 직접 선택할 때 그 모니터의 첫 일반 데스크탑을 사용해요. 데스크탑 이동에는 macOS의 데스크탑 이동 단축키가 설정되어 있어야 하며, 사용 후에는 원래 활성화 상태로 돌려놓아요. 준비에 실패하면 작업 공간 전환을 멈추고 원인을 알려줘요. 관리 중인 데스크탑이 삭제되면 유효한 상태를 확인한 뒤 현재 남아 있는 일반 데스크탑을 사용해요. 스페이스 상태를 확인할 수 없으면 기존 배치와 데스크탑 지정을 유지해요. 데스크탑 지정은 앱을 다시 켜면 새로 정해요.

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`loop`|bool|`true`|마지막 작업 공간 다음에는 처음으로, 처음 이전에는 마지막으로 이어져요.|
|`skipEmpty`|bool|`false`|‘다음’과 ‘이전’으로 전환할 때, 지정한 앱이 하나도 실행 중이지 않은 작업 공간은 건너뛰어요.|
|`followAppFocus`|bool|`true`|앱을 활성화하면 그 앱이 속한 작업 공간으로 이동해요. 모니터별로 macOS 스페이스를 사용할 때, 모니터를 고정하지 않은 작업 공간은 앱이 키보드 입력을 받는 모니터를 따라가요. 작업 공간 단축키를 직접 누르면 포인터가 있는 모니터를 사용해요.|
|`cycleAcrossDisplays`|bool|`false`|포인터가 있는 화면에 관계없이 모든 디스플레이의 작업 공간을 ‘다음’과 ‘이전’으로 오갈 수 있어요. 기존 설정과의 호환성을 위해 키 이름은 유지했어요.|
|`recentAcrossDisplays`|bool|`true`|모든 디스플레이에서 최근 작업 공간 기록을 함께 써요. 대상이 다른 화면에 열려 있으면 그곳으로 포커스만 옮겨요. 화면마다 기록을 따로 두려면 `false` 값으로 설정하세요.|
|`switchToRecentWhenEmpty`|bool|`false`|현재 작업 공간에서 마지막 창을 닫아 타일 창과 이곳에만 둔 ‘항상 위’ 창이 모두 사라지면 직전에 쓰던 작업 공간으로 돌아가요. 공용 앱은 어느 공간에서나 쓸 수 있어 이때 창 개수에 포함하지 않아요.|
|`cycleSameAppWindows`|bool|`false`|다음 창이나 이전 창으로 전환하는 단위를 정해요. 기본값인 `false` 설정에서는 앱마다 마지막으로 쓴 창으로 이동해요. `true` 값으로 바꾸면 같은 앱의 창도 하나씩 전환해요. 현재 작업 공간의 ‘타일링’, ‘항상 위’, ‘그대로 두기’ 창이 모두 대상이에요. 빌려오는 동안에는 두 공간의 타일 창을 함께 전환해요. 설정 키 이름은 호환성을 위해 그대로 유지해요.|
|`includeSharedAppsInWindowSwitcher`|bool|`true`|앱·창 전환에 공용 앱을 포함해요. 빌려오기 중에는 타일링하지 않은 공용 창도 두 타일링 영역과 함께 참여해요. `false`면 어디서나 공용 앱을 전환 목록에서 제외해요.|
|`toggleBorrowOnRepeat`|bool|`true`|같은 작업 공간을 다시 빌려오면 돌려보내고 원래 배치를 복원해요. `false` 값으로 바꾸면 빌려온 공간의 위치를 다시 정해요.|
|`bringScratchpadToPointerDisplay`|bool|`true`|다른 화면에 빌려온 임시 공간을 마우스가 있는 화면으로 옮기고 이전 화면의 원래 배치를 복원해요. 끄면 현재 위치를 유지하고 어느 화면에 열려 있는지 알려줘요.|
|`borrowDefaultEdge`|string?|_(설정 안 함)_|작업 공간을 빌려올 때 기본으로 놓을 위치예요. `top`, `bottom`, `left`, `right` 중에서 고르세요. 비워 두면 단축키를 누른 뒤 H, J, K, L이나 방향키로 정할 수 있어요. 각 작업 공간의 `borrowEdge` 설정이 우선해요.|
|`borrowFraction`|double|`0.4`|빌려온 공간이 분할 방향을 따라 차지하는 비율이에요. 0.1에서 0.9 사이로 정할 수 있어요. 각 작업 공간의 `borrowFraction` 설정이 우선해요.|

`bringScratchpadToPointerDisplay` 설정은 다른 화면에 빌려온 임시 공간에만 적용돼요. 원래 있던 영역을 통째로 옮겨요. 일반 작업 공간이 이미 다른 화면에 열려 있으면 그대로 두고 위치를 알려줘요. 같은 화면에서 단축키를 다시 누르면 `toggleBorrowOnRepeat` 설정을 따라요. 기본 설정에서는 돌려보내고, 이 옵션을 끄면 위치를 다시 정하고 포커스를 옮겨요. 빌려오려는 화면에 작업 공간이 하나 열려 있어야 해요.

임시 공간은 타일링 앱을 자동으로 열어요. 항상 위 또는 그대로 두기로 등록한 앱은 빌려온 영역에 포함하지 않아요. 작업 공간 전환 중에 부르면 전환이 끝날 때까지 기다리고, 호출 당시 선택한 화면을 유지해요. 더 최근의 선택은 대기 중인 포커스를 취소하고, 잠자기·화면 잠금·macOS 기본 전체 화면 중에는 늦게 도착한 결과가 포커스를 옮기지 않아요.

키보드 창 전환은 Tatami가 실행 중인 동안 작업 공간마다 최근 포커스 순서를 따로 기억해요. 다음 창 단축키를 짧게 눌렀다 놓으면 마지막으로 사용한 앱이나 창으로 돌아가요. 보조 키를 누른 채 목록을 고를 수 있고, 키를 놓거나 취소할 때까지 목록 순서는 바뀌지 않아요. 다른 작업 공간으로 이동하거나 창 배치를 바꿔도 각 공간의 기록은 유지돼요. 창 전환 제스처는 배치 순서대로 이동해요.

<a id="settingsgestures"></a>
## `[settings.gestures]`

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`enabled`|bool|`false`|설정한 세 손가락·네 손가락 쓸기를 인식해요.|
|`threshold`|double|`0.3`|동작을 실행하기까지 필요한 쓸기 거리예요. 작을수록 민감하고 소수 둘째 자리까지 저장해요.|
|`threeFinger`|table|왼쪽 → `nextWorkspace`, 오른쪽 → `previousWorkspace`|세 손가락으로 쓸어 넘기는 방향마다 동작을 정해요. `left`, `right`, `up`, `down` 중 생략한 방향에는 `none` 값이 적용돼요.|
|`fourFinger`|table|모든 방향 → `none`|네 손가락 `left`, `right`, `up`, `down` 쓸기의 동작이에요.|

방향마다 동작 문자열 하나를 저장해요. 앱의 하위 메뉴를 쓰면 프로필·작업 공간의 안정적인 UUID를 자동으로 써줘서 쉽게 설정할 수 있어요.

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

사용할 수 있는 고정 동작 문자열이에요.

- **작업 공간:** `nextWorkspace`, `previousWorkspace`, `recentWorkspace`, `moveAppToNextWorkspace`, `moveAppToPreviousWorkspace`, `assignAppToRecentWorkspace`, `assignAppToNextWorkspace`, `assignAppToPreviousWorkspace`
- **포커스와 화면:** `focusNextDisplay`, `focusPreviousDisplay`, `focusLeft`, `focusRight`, `focusUp`, `focusDown`
- **창 전환:** `cycleNextWindow`, `cyclePreviousWindow`
- **배치:** `growWindow`, `shrinkWindow`, `swapLeft`, `swapRight`, `swapUp`, `swapDown`, `toggleOrientation`, `toggleFullscreen`, `balanceLayout`, `resetLayout`
- **앱과 타일링** · `toggleFloating`, `toggleSharedFloating`, `toggleTiling`, `toggleAppInWorkspace`, `toggleAppInSharedApps` 동작을 지원해요. **항상 위** 기능은 호환성을 위해 설정 파일에서 `floating` 이름을 유지해요.
- **빌려오기:** `borrowRecentWorkspace`, `borrowNextWorkspace`, `borrowPreviousWorkspace`, `dismissBorrow`
- **연결 안 함:** `none`

특정 작업 공간이나 프로필을 지정할 때는 `activateWorkspace:<workspace UUID>`, `assignAppToWorkspace:<workspace UUID>`, `borrowWorkspace:<workspace UUID>`, `activateProfile:<profile UUID>` 형식으로 식별자를 붙이세요. 다른 프로필의 작업 공간을 열거나 앱을 추가하면 해당 프로필로 먼저 전환할 수 있어요. 빌려오기는 현재 프로필의 작업 공간에만 쓸 수 있어요.

예전 `fingerCount = 3`, `4` 설정은 자동으로 옮겨져요. 해당 손가락 수의 좌우는 기존 다음·이전 작업 공간 동작을 유지하고, 나머지 방향과 손가락 수는 연결하지 않아요.

<a id="settingsmarker"></a>
## `[settings.marker]`

창 모서리의 표시로 창 상태를 확인할 수 있어요. 사람 두 명 모양의 배지는 공용 앱을 뜻해요. 다른 창이 그 모서리를 가리면 표시도 함께 숨겨지고, 모서리가 다시 보이면 표시도 돌아와요.

업데이트하면 예전 기본색과 일치하는 색만 Catppuccin Mocha 기본색으로 자동으로 바뀌어요. 그 외에 저장된 색은 유지해요.

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`fullscreenEnabled`|bool|`true`|작업 공간을 가득 채우도록 확대한 창에 점을 표시해요.|
|`fullscreenColorHex`|string|`"#89B4FA"`|확대 표시의 색상(`#RRGGBB`)이에요.|
|`stackEnabled`|bool|`true`|스택 그룹에서 같은 타일을 쓰는 창에 배지를 표시해요.|
|`stackColorHex`|string|`"#A6E3A1"`|전체 앱 스택 색상(`#RRGGBB`).|
|`floatingEnabled`|bool|`true`|‘항상 위’로 설정한 창에 점을 표시해요.|
|`floatingColorHex`|string|`"#FAB387"`|항상 위 표시의 색상(`#RRGGBB`)이에요.|
|`borrowEnabled`|bool|`true`|빌려온 창에 원래 작업 공간의 아이콘을 표시해요.|
|`borrowColorHex`|string|`"#CBA6F7"`|빌려오기 표시의 색상(`#RRGGBB`)이에요.|
|`sharedEnabled`|bool|`true`|공용 앱 배지를 별도로 표시해요.|
|`sharedColorHex`|string|`"#94E2D5"`|공용 앱 배지 색상(`#RRGGBB`).|
|`size`|double|`14`|점의 지름을 포인트로 정해요. 빌려오기 표시는 아이콘이 잘 보이도록 더 크게 그려요.|
|`corner`|string|`"bottomTrailing"`|점을 놓을 창 모서리예요. `topLeading`, `topTrailing`, `bottomLeading`, `bottomTrailing` 중에서 골라요.|
|`hideOnHover`|bool|`true`|포인터를 올리면 표시가 잠시 사라져요.|

<a id="settingsshortcuts"></a>
## `[settings.shortcuts]`

대부분의 값은 위에서 설명한 skhd 형식으로 적어요. 항목을 생략하면 그 동작에 단축키가 지정되지 않아요. `config.toml` 파일이 없어서 처음 설정할 때는 [권장 단축키](#recommended-defaults)가 적용돼요. 단축키는 언제든 바꾸거나 지울 수 있어요. 아래의 `*Modifiers` 배열 세 개는 작업 공간마다 정해 둔 **키 하나**와 함께 쓸 보조 키 조합이에요.

<a id="workspace-keys-switch--assign--borrow"></a>
### 작업 공간 키: 전환·배정·빌려오기

작업 공간마다 `keyEquivalent` 항목에 키 하나를 지정하세요. 함께 누르는 보조 키에 따라 작업 공간으로 전환하거나, 앱을 추가하거나, 그 공간을 빌려올 수 있어요. [세 동작을 영상으로 비교해 보세요](https://tatami.pangmo5.dev/ko/#demo-workspace-keys).

|키|타입|기본값|동작|
| --- | --- | --- | --- |
|`keyEquivalentModifiers`|string[]|`["ctrl", "alt"]`|이 작업 공간으로 전환해요.|
|`assignModifiers`|string[]|`["ctrl", "alt", "shift"]`|선택한 앱을 이 작업 공간에도 추가하고 전환해요. 다른 공간의 배정은 유지해요.|
|`borrowModifiers`|string[]|`["ctrl", "alt", "cmd"]`|지금 쓰는 공간 옆에 이 작업 공간을 빌려와요.|

보조 키는 `ctrl`, `alt`, `shift`, `cmd` 중에서 고르세요. 배열을 비우면 해당 조합이 꺼져서 글자를 입력할 때 단축키가 실행되지 않아요.

기존 TOML 파일에서 보조 키 항목을 생략하면 **기본값** 열의 조합을 써요. 새로 설정할 때는 `keyEquivalentModifiers = ["ctrl", "alt", "shift"]`, `assignModifiers = ["alt", "shift", "cmd"]` 두 조합으로 시작해요. [권장 단축키](#recommended-defaults)도 확인해 보세요.

**최근·다음·이전 작업 공간**에도 각각 키 하나를 지정하고, 같은 세 가지 보조 키 조합을 쓸 수 있어요.

|키|타입|설명|
| --- | --- | --- |
|`recentWorkspaceKey`|string?|최근 작업 공간 키예요. 전환·배정·빌려오기 보조 키와 함께 눌러요.|
|`nextWorkspaceKey`|string?|다음 작업 공간 키예요.|
|`previousWorkspaceKey`|string?|이전 작업 공간 키예요.|

한 동작에만 다른 조합을 쓰고 싶다면 그 동작의 단축키를 직접 등록하세요. 작업 공간 키와 보조 키 조합보다 우선해요.

- 각 작업 공간의 `activateShortcut`, `assignAppShortcut`, `borrowShortcut` 항목에 단축키를 따로 지정할 수 있어요. 아래 작업 공간 설정을 참고하세요.
- **이동 대상별:** `switchTo{Recent,Next,Previous}Workspace`, `assign{Recent,Next,Previous}Workspace`, `borrow{Recent,Next,Previous}Workspace`. 모두 skhd 문자열을 사용해요.

작업 공간 키와 별도 단축키는 소속 프로필에서만 활성화돼요. 다른 프로필은 같은 키를 쓸 수 있어요. 전역 단축키는 모든 프로필과 충돌 여부를 확인해요. 복사·복제도 대상 프로필에 저장하기 전에 선택한 키 변경을 검증해요.

`settings.switching.borrowDefaultEdge` 항목이나 작업 공간의 `borrowEdge` 항목에 위치를 지정하면 그쪽에 바로 열려요. 비워 뒀다면 보조 키에서 손을 떼고 방향키나 H, J, K, L을 누르세요. 이 네 글자도 작업 공간 키로 쓸 수 있어요. 위치를 고를 때만 방향으로 인식해요. 돌려보낼 때는 `dismissBorrow` 동작을 사용하세요.

<a id="action-shortcuts"></a>
### 동작 단축키

|키|동작|
| --- | --- |
|`focusLeft` / `focusRight` / `focusUp` / `focusDown`|해당 방향의 타일로 포커스를 옮겨요. 가장자리에서는 빌려온 영역으로 넘어가요.|
|`swapLeft` / `swapRight` / `swapUp` / `swapDown`|선택한 타일을 해당 방향으로 교체해요.|
|`resizeGrow` / `resizeShrink`|선택한 창이 속한 영역의 분할 방향에 따라 너비나 높이를 조절해요.|
|`toggleOrientation`|선택한 타일 창의 보이는 분할 방향을 바꿔요. 전체 화면 창의 저장된 위치는 유지해요. 타일 창이 하나뿐이면 바뀌지 않아요.|
|`toggleFullscreen`|선택한 창을 작업 공간에 가득 채워요.|
|`balance`|현재 분할 구조를 유지하면서 행 높이와 열 너비를 고르게 맞춰요.|
|`resetLayout`|타일 순서를 유지하고 `splitType` 설정에 따라 공간을 다시 나눠요. 한 타일에 모아 둔 창은 계속 함께 표시해요.|
|`cycleNextWindow` / `cyclePreviousWindow`|현재 Tatami 작업 공간 안에서 앱이나 창을 전환해요. Command-Tab처럼 관련 없는 앱을 포함하지 않고, Command-backtick처럼 한 앱에만 머물지도 않아요.|
|`moveToNextWorkspace` / `moveToPreviousWorkspace`|선택한 앱을 다음·이전 작업 공간으로 옮기고 따라가요.|
|`dismissBorrow`|빌려온 작업 공간을 돌려보내고 원래 공간을 화면 전체로 복원해요.|
|`focusNextDisplay` / `focusPreviousDisplay`|다음·이전 화면의 활성 작업 공간으로 포커스를 옮겨요. 끝에서는 처음으로 돌아가요.|
|`toggleFloating`|선택한 앱을 현재 공간에서 항상 위에 둬요. 필요하면 공간에 추가해요. 다시 실행하면 타일링으로 돌아가요.|
|`toggleSharedFloating`|선택한 앱을 모든 작업 공간에서 항상 위에 둬요. 공용 앱에 없다면 추가해요. 다시 누르면 공용 앱으로 남고 창이 타일로 배치돼요. 공용 앱 목록에서 빼려면 `toggleAppInSharedApps` 동작을 사용하세요.|
|`toggleFocusedAppInActiveWorkspace`|이 공간에 지정한 앱이면 목록에서 빼요. 아니면 현재 프로필의 다른 작업 공간에서 이곳으로 옮겨요.|
|`toggleAppInSharedApps`|선택한 앱을 공용 앱으로 추가해 모든 공간에 타일링해요. 이미 공용이면 제거해요.|
|`toggleSpaceActivated`|모든 디스플레이에서 타일링을 일시 정지하거나 재개해요. 작업 공간 전환은 계속 사용할 수 있어요.|

<a id="recommended-defaults"></a>
### 권장 기본값

처음 설정할 때 권장하는 보조 키 조합이에요. 창을 조작할 때는 `⌃⌥`, 작업 공간을 전환할 때는 `⌃⌥⇧`, 앱을 추가할 때는 `⌥⇧⌘`, 빌려올 때는 `⌃⌥⌘` 조합을 써요. 단축키는 설정에서 바꾸거나 지울 수 있어요.

기존 설정에는 배치 균등 단축키가 그대로 남고 배치 초기화 단축키는 비어 있어요. 권장 단축키를 쓰려면 **설정 → 타일링 → 이동과 크기 조절**에서 `⌃⌥R` 조합을 등록하거나 `[settings.shortcuts]` 아래에 `resetLayout = "ctrl + alt - r"` 항목을 추가하세요.

|동작|단축키|
| --- | --- |
|왼쪽·아래·위·오른쪽으로 포커스|`⌃⌥H` · `⌃⌥J` · `⌃⌥K` · `⌃⌥L`|
|왼쪽·아래·위·오른쪽과 교체|`⌃⌥←` · `⌃⌥↓` · `⌃⌥↑` · `⌃⌥→`|
|늘리기·줄이기|`⌃⌥=` · `⌃⌥-`|
|방향 전환|`⌃⌥S`|
|전체 화면 전환|`⌃⌥⏎`|
|배치 균등|`⌃⌥E`|
|배치 초기화|`⌃⌥R`|
|다음·이전 창으로 전환|`⌥⇥` · `⌥⇧⇥`|
|항상 위 전환|`⌥⌘⏎`|
|공용 앱 항상 위 전환|`⌥⇧⌘⏎`|
|타일링 일시 정지/재개|`⌃⌥⇧⌘Z`|
|현재 작업 공간에 앱 추가 또는 제거|`⌃⌥/`|
|공용 앱에 추가 또는 제거|`⌃⌥⇧/`|
|앱을 이전·다음 작업 공간으로 이동|`⌃⌥⇧[` · `⌃⌥⇧]`|
|이전·다음 화면으로 포커스|`⌃⌥⇧←` · `⌃⌥⇧→`|
|빌려온 작업 공간 돌려보내기|`⌃⌥⌘/`|
|최근·다음·이전 작업 공간 키|`\` · `.` · `,`|

작업 공간 **전환·배정·빌려오기**는 위 보조 키와 각 작업 공간 키, 최근·다음·이전 키를 조합해요.

<a id="sharedapps"></a>
## `[[sharedApps]]`

여기에 등록한 앱은 **모든 작업 공간**에서 쓸 수 있어요. 앱마다 `layout` 값으로 표시 방식을 정하세요. `tiled` 설정은 기본값으로, 각 작업 공간의 배치에 맞춰 창을 나눠요. `floating` 값을 선택하면 **항상 위**로 표시해요. 창을 타일에서 빼고 실시간 복제본을 다른 창 위에 띄워요. `unmanaged`은 **그대로 두기**예요. 작업 공간에 계속 속하지만 타일로 배치하거나 복제하지 않고 위치와 크기를 유지해요. `autoOpen` 옵션을 켜면 작업 공간으로 전환할 때 화면에 창이 없는 앱을 열거나 다시 열어요. 기본값은 `false`예요. `iconPath` 항목은 Tatami가 관리하는 문자열이니 직접 수정할 필요가 없어요.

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

SIP를 끄지 않아도 창을 항상 위에 둘 수 있어요. ScreenCaptureKit 미러를 별도 패널에 표시하므로 **화면 기록** 권한이 필요해요(설정 → 일반 → 권한). 앱 자체에 포커스가 있으면 미러를 숨기고 캡처를 멈춰요. `unmanaged` 앱은 실제 창을 건드리지 않아 이 권한이 필요하지 않아요.

모니터가 여러 개여도 공용 앱의 타일링 창은 각각 하나의 모니터에 배치해요. 창과 가장 넓게 겹치는 전체 화면 영역을 기준으로 정하고, 겹치는 면적이 같으면 기존 모니터를 유지해요. 배치나 해상도를 바꾼 뒤 창이 모든 화면 밖에 남으면 가장 가까운 연결된 모니터로 가져와 다시 타일링해요. 실제 타일링에는 메뉴 막대와 Dock을 제외한 작업 영역을 사용해요. 연결된 화면 안에 있는 숨긴 창은 위치 정보만으로 새 타일에 추가하지 않아요. 위치 정보를 확인할 수 없으면 기존 소속을 유지해요.

공용 타일링 창을 다른 모니터로 드래그하면 그 모니터의 기본 작업 공간에서 타일의 위·아래·왼쪽·오른쪽에 넣을 수 있어요. 기본 작업 공간이 비어 있으면 첫 타일로 들어가요. 빌려온 블록은 드롭 대상에서 제외해요. 모니터 간 이동은 자리 바꾸기를 하지 않고, 같은 트리 안의 가운데 드롭은 기존처럼 자리를 바꿔요. 창을 닫거나 해당 모니터를 분리할 때까지 선택한 모니터에 소속되므로, 앱이 예전 위치를 복원해도 이동이 취소되지 않아요.

앱의 **작업 공간 → 공용 앱**에서 타일링·항상 위·그대로 두기를 편집할 수 있어요.

작업 공간이나 **공용 앱** 설정에서 **스택 그룹**을 만들고 앱을 하나 이상 선택하세요. 선택한 앱의 기존 창과 새 타일링 창이 화면별 작업 공간에서 타일 하나를 공유해요. 그룹을 삭제하면 자동으로 합친 타일만 다시 나눠요. 이름 있는 그룹은 그룹 목록, 창 배지, 창 전환에 같은 색으로 표시돼요.

앱은 같은 작업 공간이나 공용 앱 설정 안에서 그룹 하나에 속해요. 앱을 옮기려면 **다른 그룹에 있는 앱**을 펼치세요. 변경은 저장할 때 적용돼요. 기기에서 Apple Intelligence를 사용할 수 있으면 선택한 앱의 이름과 번들 정보를 바탕으로 작업 이름을 제안해요.

**등록 앱을 한 타일에 모으기**를 켜면 작업 공간에 등록한 모든 타일링 앱이 타일 하나를 공유해요. 끄면 작업 공간에 만든 스택 그룹을 다시 사용해요. 항상 위와 그대로 두기 설정은 계속 적용돼요.

작업 공간 안에서 드래그하면 스택 타일 전체가 움직여요. 공용 앱 창을 화면 사이로 드래그하면 선택한 창만 옮겨지고, 도착한 화면에 같은 그룹이 있으면 그 타일에 합류해요.

작업 공간별 그룹은 `[[profiles.workspaces.stackGroups]]` 항목에, 공용 그룹은 최상위의 `[[sharedStackGroups]]` 항목에 적으세요. 이 작업 공간의 타일링 앱을 한 타일에 모두 넣으려면 `stackAllAssignedApps = true` 설정을 추가하세요.

```toml
[[sharedStackGroups]]
id = "67CF7EF3-9976-4CD9-B5E3-2A42C0ABB955"
name = "Reference"
bundleIdentifiers = ["com.apple.Music", "com.example.Reader"]
```


예전 설정의 `[[floatingApps]]` 항목은 처음 읽을 때 `layout = "floating"` 설정이 적용된 공용 앱으로 바뀌어요. 1.4 이전 버전에서 앱과 공용 앱에 쓰던 `floating` 옵션도 자동으로 바뀌어요. `true` 값은 `floating` 값으로, 나머지는 `tiled` 값으로 변환해요.

<a id="hooks"></a>
## `[[hooks]]`

Tatami가 다음 이벤트를 알리면 훅이 프로그램을 실행해요.

- `tatamiLaunched` 이벤트는 시작할 때 사용할 프로필을 정한 뒤 프로세스마다 한 번 발생해요. 해당 프로필을 전달하며 `previousProfile`, `workspace`, `display` 필드는 포함하지 않아요. 같은 프로세스에서 나중에 추가한 훅에는 다시 보내지 않아요.
- `profileChanged` 이벤트는 현재 프로필이 바뀌면 발생해요. 시작할 때는 `previousProfile` 필드가 없어요.
- `workspaceActivated`: 작업 공간이 화면에 표시 상태를 반영했어요. 활성화가 실패하거나 시간이 초과되면 보내지 않아요.
- `hud`: 짧은 화면 알림을 보냈어요. Tatami에 전달한 것과 같은 다국어 제목, SF Symbol, 선택 부제, 시간, 위치, 크기와 대상 화면을 담아요. SketchyBar 같은 도구도 같은 알림을 보여줄 수 있어요.

시작할 때 발생하는 `tatamiLaunched`, `profileChanged` 이벤트는 서로 별개예요. 앱이 시작될 때와 프로필이 바뀔 때 중 필요한 쪽만 받거나 둘 다 받을 수 있어요.

**설정 → 훅**에서 훅을 추가하거나 수정·삭제하고, 켜거나 끌 수 있어요. 실행 파일, 각 인자, 작업 폴더, 제한 시간, 환경 변수를 따로 입력하세요. 이 값은 아래의 `[[hooks]]` 항목에 저장돼요. `config.toml` 파일을 직접 수정해도 바로 반영돼요.

**테스트 실행**은 현재 초안을 검증하고 예시 이벤트로 한 번 실행해요. 훅을 추가·수정하거나 `config.toml`에 쓰지는 않아요. 초안을 남기려면 별도로 **저장**하세요.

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

|키|타입|기본값|설명|
| --- | --- | --- | --- |
|`id`|string|_(필수)_|로그에서 훅을 구분하는 고유 ID예요. ASCII 영문자, 숫자와 `.`, `_`, `-` 기호를 조합해 64자 이내로 적으세요.|
|`event`|string|_(필수)_|`tatamiLaunched`, `profileChanged`, `workspaceActivated`, `hud` 중 하나예요.|
|`enabled`|bool|`true`|훅 실행 여부예요. 꺼져 있어도 `tatami hook list`에서 볼 수 있어요.|
|`command`|string[]|_(필수)_|실행 파일 뒤에 인자를 적어요. 각 요소는 argv 값 하나예요.|
|`timeoutMs`|int|`5000`|실행 제한 시간은 100~300000ms예요.|
|`workingDirectory`|string?|Tatami 설정 폴더|절대 경로 또는 `~/` 기호로 시작하는 경로를 입력하세요.|
|`environment`|table|`{}`|앱이 물려받은 환경에 추가할 값이에요. 아래 Tatami 맥락 값이 우선해요.|

Tatami는 `command` 항목에 지정한 프로그램을 직접 실행해요. 셸을 거치지 않아 공백으로 다시 나누거나 따옴표와 변수를 해석하지 않아요. 설정 화면에서도 실행 파일은 `command[0]`에 들어가고 인자 한 줄이 argv 값 하나가 돼요. 셸 문법이 필요하면 `command = ["/bin/zsh", "-lc", "your pipeline"]`처럼 셸을 직접 지정하세요. fish는 `which fish` 명령으로 경로를 확인하고 `command = ["/opt/homebrew/bin/fish", "-c", "command ls"]`처럼 옵션과 명령을 따로 넣으세요. 표준 입력으로는 이벤트 JSON이 전달돼요. 실행 파일 이름에 `/` 기호가 있으면 경로로 보고, 맨 앞의 `~/` 부분은 홈 폴더 경로로 바꿔요. 이름만 지정하면 앱이 물려받은 `PATH` 경로에서 찾아요. Finder에서 Tatami를 열었다면 실행 파일의 절대 경로를 지정하는 게 가장 확실해요.

각 훅은 표준 입력으로 버전 정보가 담긴 JSON 객체 하나를 받아요. 기본 필드는 `schemaVersion`, `event`, `occurredAt`, `profile`이고, 이벤트에 따라 `previousProfile`, `workspace`, `display`, `hud` 필드도 포함돼요. `hud` 객체에는 `title`, `symbolIconName`, `subtitle`, `subtitleSymbolIconName`(선택 사항), `durationMs`, `position`, `size` 필드가 있어요. 화면을 확인할 수 있으면 화면 알림 이벤트마다 `display` 정보도 보내요. 작업 공간 체인을 전환할 때는 바뀐 화면마다 해당 작업 공간의 알림을 하나씩 보내요. `durationMs` 값은 알림이 완전히 표시된 시간이에요. 외부 도구의 등장·퇴장 애니메이션은 이 시간에 포함되지 않아요. 다음 환경 변수도 함께 설정해요.

- `TATAMI_HOOK_ID`, `TATAMI_HOOK_EVENT`
- `TATAMI_PROFILE_ID`, `TATAMI_PROFILE_NAME`
- 작업 공간 이벤트에 포함되는 변수는 `TATAMI_WORKSPACE_ID`, `TATAMI_WORKSPACE_NAME`, `TATAMI_WORKSPACE_KIND` 세 가지예요.
- 화면을 확인할 수 있으면 `TATAMI_DISPLAY_UUID`, `TATAMI_DISPLAY_NAME` 변수도 전달해요.
- `hud` 이벤트에는 `TATAMI_HUD_TITLE`, `TATAMI_HUD_SYMBOL_ICON_NAME`, `TATAMI_HUD_SUBTITLE`, `TATAMI_HUD_SUBTITLE_SYMBOL_ICON_NAME`, `TATAMI_HUD_DURATION_MS`, `TATAMI_HUD_POSITION`, `TATAMI_HUD_SIZE` 변수가 있어요. 선택 항목에 값이 없으면 변수 자체를 생략해요.

예를 들어 SketchyBar와 연결하려면 `event = "hud"` 설정으로 알림을 구독하세요. `command` 항목에 `TATAMI_HUD_*` 변수를 SketchyBar의 사용자 지정 이벤트로 보내는 스크립트를 지정하면 돼요. 선택 필드를 다루는 도구에서는 환경 변수를 직접 해석하는 대신 표준 입력으로 JSON을 읽을 수도 있어요. 실패한 훅이 자기 자신을 반복해서 호출하지 않도록 훅의 실패·복구 알림은 `hud` 이벤트로 다시 보내지 않아요.

표준 출력과 표준 오류는 각각 64 KiB까지 허용해요. 0이 아닌 종료 코드, 신호, 실행 실패, 출력 한도 초과, 시간 초과는 문제 목록에 표시해요. 디버그 로깅을 켜 두면 로그에도 남아요. 훅이 실패해도 프로필이나 작업 공간 전환은 그대로 진행돼요. 훅은 별도 프로세스 세션에서 실행돼요. 시간이 초과되거나 앱이 종료되면 먼저 정상 종료를 요청한 뒤, 셸의 백그라운드 작업 그룹을 포함해 남은 하위 프로세스를 강제로 종료해요. 훅에서 다른 세션으로 분리하지 마세요. 같은 `id` 값을 가진 훅이 실행 중이어도 새 이벤트는 독립적으로 실행해요. 문제 목록에는 가장 최근 실행 결과만 반영해요. 훅을 수정하거나 끄거나 삭제하면 이전 실행을 취소하고 문제를 지워요.

<a id="profiles-and-workspaces"></a>
## `[[profiles]]` 설정과 작업 공간

프로필은 여러 작업 공간을 하나로 묶어 둔 거예요. 프로필을 바꾸면 각 화면의 창을 새로 배치해요. 모니터를 연결하거나 분리할 때 자동으로 전환하도록 설정할 수도 있어요.

현재 프로필, 화면별 작업 공간 기록, 모든 화면에서 최근에 쓴 작업 공간 순서는 `profile-session.json` 파일에 저장해요. 이 파일은 `config.toml`과 같은 폴더에 있어요. 작업 공간을 바꿔도 `config.toml` 파일은 그대로예요.

마지막으로 쓴 프로필에 디스플레이 조건이 없거나 지금도 조건이 맞으면 그 프로필로 시작해요. 조건이 달라졌다면 지금 연결한 화면에 가장 잘 맞는 프로필을 골라요. 맞는 조건이 하나도 없으면 목록의 첫 프로필을 열어요.

다른 프로필의 설정을 쓰려면 먼저 설정을 받을 프로필을 여세요. 원본 프로필 이름 옆의 ‘다음에서 복사…’를 누르면 이름이 같은 작업 공간끼리 비교해요. 차이를 확인하고 필요한 항목만 선택하세요.

한 작업 공간에만 복사하려면 설정을 받을 작업 공간을 열고 ‘다른 작업 공간에서 복사…’를 선택하세요. 미리보기에는 디스플레이 고정 설정도 포함돼요. 지금 쓰는 화면에 계속 두려면 이 항목의 체크를 해제하세요.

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

프로필 항목:

|키|타입|설명|
| --- | --- | --- |
|`id`|UUID|안정적인 식별자예요.|
|`name`|string|표시할 이름이에요.|
|`symbolIconName`|string?|사이드바, 메뉴 막대, 전환 알림에 표시할 프로필의 SF Symbol이에요. 생략하면 기본 아이콘으로 `rectangle.stack` 모양을 써요.|
|`shortcut`|string?|이 프로필로 전환할 skhd 형식 단축키예요.|
|`autoActivation`|table?|아래 화면 조건이 맞으면 자동 활성화해요. 생략하면 수동으로만 선택해요. 표는 있지만 조건이 없으면 모든 구성을 만족해요.|
|`workspaceChains`|table[]|여러 화면에 함께 열 작업 공간을 묶어요. 어느 화면에 열지는 전환할 때 정해요. 체인을 쓰지 않으면 생략하세요.|

**`[profiles.autoActivation]`** · 모든 항목은 선택 사항이에요. 지정한 조건을 모두 만족해야 해요. 여러 프로필이 일치하면 `contains` 조건보다 `exactly` 조건을 우선하고, 다음으로 조건이 많은 프로필을 선택해요. 그래도 같으면 목록에서 먼저 나오는 프로필을 써요.

|키|타입|설명|
| --- | --- | --- |
|`displayCount`|string?|연결한 화면 수: `"==1"`, `">=2"`, `"<=1"`.|
|`whenConnected`|string[]?|반드시 연결되어야 하는 화면(`"<uuid>::<name>"` 또는 `"<name>"`)이에요.|
|`whenConnectedMatch`|string|기본값인 `"contains"` 설정에서는 목록의 디스플레이가 모두 연결돼 있으면 다른 디스플레이가 더 있어도 돼요. `"exactly"` 설정에서는 연결된 디스플레이와 목록이 정확히 일치해야 해요.|
|`whenDisconnected`|string[]?|연결되어 있으면 안 되는 화면이에요.|

`[[profiles.workspaceChains]]` 항목에서 같은 프로필의 일반 작업 공간을 두 개 이상 연결하세요. 어느 공간에서든 체인을 시작할 수 있어요. 이름을 바꿔도 연결이 유지되도록 공간마다 고유한 UUID를 우선순위대로 적으세요. 같은 프로필에서 한 작업 공간은 체인 하나에만 넣을 수 있어요.

먼저 직접 선택한 작업 공간이 열릴 화면을 확보해요. 평소처럼 화면 고정, 포인터 위치, 최근 작업 공간 설정을 따라요. 나머지 공간을 먼저 열고 선택한 공간을 마지막에 열어서 키보드 포커스를 유지해요. 함께 열린 공간이 다른 체인을 실행하지는 않아요.

나머지 작업 공간은 `workspaceIds` 순서대로 배치해요. 고정된 화면이 연결되지 않았거나 이미 사용 중이면 그 작업 공간은 건너뛰어요. 화면을 고정하지 않았다면 포인터가 있는 화면부터 빈자리를 찾아요. 화면보다 작업 공간이 많아도 괜찮아요.

고정한 작업 공간도 `dynamicWorkspaceIds`에 추가하면 다른 공간과 함께 열 때는 빈 화면을 사용해요. 해당 공간을 직접 선택하면 원래 고정한 화면에 열려요.

체인을 배치하고 남은 화면에는 최근에 쓴 작업 공간, 해당 화면에 고정한 작업 공간, 화면을 고정하지 않았고 아직 열지 않은 작업 공간 순으로 배치해요. 삭제된 공간이 있거나 같은 공간이 두 체인에 속하면 해당 체인은 실행되지 않아요. 목록에서 구성을 고칠 수 있어요.

작업 공간 체인 항목:

|키|타입|설명|
| --- | --- | --- |
|`id`|UUID|프로필 안에서 고유한 안정적인 체인 식별자예요.|
|`name`|string?|설정에 보여줄 선택 이름이에요. 활성화에는 영향을 주지 않아요.|
|`workspaceIds`|UUID[]|서로 다른 일반 작업 공간 ID를 두 개 이상 적어요. 같은 화면을 쓰려는 공간이 여럿이면 먼저 적은 공간이 우선해요.|
|`dynamicWorkspaceIds`|UUID[]?|체인에서 함께 열릴 때 다음 빈 화면을 쓸 수 있는 ID를 `workspaceIds`에서 골라 적어요. 생략할 수 있어요.|

작업 공간 항목:

|키|타입|설명|
| --- | --- | --- |
|`id`|UUID|안정적인 식별자예요.|
|`name`|string|표시할 이름이에요.|
|`symbolIconName`|string?|메뉴 막대와 사이드바에 표시할 SF Symbol이에요.|
|`kind`|string|기본값은 `normal`이에요. `scratchpad` 값으로 만든 임시 공간은 **빌려오기로만** 열 수 있어요. 일반 전환 순서에 나오지 않고 단독으로 열리지도 않아요. 다른 공간 옆으로 불러오면 앱이 자동으로 열려요.|
|`excludeFromCycle`|bool|`true` 설정에서는 다음이나 이전 작업 공간으로 전환할 때 이 공간을 건너뛰어요. 옆 작업 공간으로 앱을 옮기거나 추가할 때, 옆 공간을 빌려올 때도 마찬가지예요. 단축키, 메뉴, CLI로 직접 열거나 최근 작업 공간으로 돌아갈 때는 선택할 수 있어요. 기본값은 `false`예요.|
|`keyEquivalent`|string?|`3`, `delete`처럼 키 이름을 하나 적으세요. `[settings.shortcuts]` 항목의 보조 키와 조합해 작업 공간 전환, 앱 추가, 빌려오기에 사용해요. 키를 생략하면 이 작업 공간에서는 해당 조합이 꺼져요.|
|`activateShortcut`|string?|전환 조합 대신 사용할 별도 단축키예요.|
|`assignAppShortcut`|string?|선택한 앱을 여기에 추가하고 전환하는 단축키를 따로 정해요. 기존 작업 공간에서도 계속 사용할 수 있어요.|
|`borrowShortcut`|string?|빌려오기 조합 대신 사용할 별도 단축키예요.|
|`borrowEdge`|string?|이 작업 공간을 빌려올 위치로 `top`, `bottom`, `left`, `right` 중 하나를 정하세요. 생략하면 `settings.switching.borrowDefaultEdge` 설정을 따라요. 둘 다 비어 있으면 빌려올 때마다 위치를 선택해요.|
|`borrowFraction`|double?|이 작업 공간을 빌려왔을 때 차지할 비율을 0.1에서 0.9 사이로 정하세요. 생략하면 `settings.switching.borrowFraction` 설정을 따라요.|
|`appToFocusBundleId`|string?|활성화할 때 포커스할 배정 앱의 번들 ID예요. 생략하면 최근에 쓴 앱을 선택해요.|
|`displayHint`|string?|디스플레이를 고정하려면 `"<uuid>::<name>"` 또는 `"<name>"` 형식으로 적으세요. 비워 두면 포인터가 있는 화면에 열려요. 고정한 모니터가 연결되지 않았을 때 직접 열면 주 화면에 나타나요. 위치가 고정되지 않은 작업 공간을 다른 화면으로 옮기면, 이전 화면은 자체 사용 기록에서 다시 열 공간을 찾아요. 그 화면에 고정한 공간과 다른 화면에서 쓰지 않는 동적 공간만 후보가 돼요. 연결되지 않은 모니터에 고정한 공간은 제외해요. 조건에 맞는 공간이 없으면 화면을 비워 둬요.|

한 앱을 여러 작업 공간에 등록할 수 있어요. 다른 화면에 떠 있어도 마지막으로 활성화한 작업 공간이 해당 앱을 우선 사용해요. 등록 정보는 바뀌지 않아요. 이전 작업 공간의 다른 창은 유지하고, 아무 창도 남지 않으면 그 화면의 작업 공간 이력에서 대신 표시할 공간을 찾아요. 자동으로 대신 표시한 작업 공간이 앱을 다시 가져오지는 않아요.

이 우선권은 앱의 등록된 창에 적용하며, 문서별로 서로 다른 작업 공간을 지정하는 기능은 아니에요. 공용 앱은 제외하며 계속 모든 작업 공간에 참여해요. 우선권은 Tatami 실행 중에 관리하고, 앱 소유권 자체는 앱을 다시 실행할 때 복원하지 않아요. 저장된 작업 공간 배치와 화면 이력은 별도로 유지해요.

앱 배정 항목:

|키|타입|설명|
| --- | --- | --- |
|`bundleIdentifier`|string|앱의 번들 ID예요.|
|`name`|string|표시할 이름이에요.|
|`autoOpen`|bool|작업 공간을 활성화하면 앱을 열어요. 창을 닫았더라도 다시 들어가면 열어줘요.|
|`layout`|string|`tiled`(**타일링**), `floating`(**항상 위**, 타일링하지 않고 미러로 위에 표시), `unmanaged`(**그대로 두기**, 소속과 위치를 유지하며 타일링·미러·화면 기록을 사용하지 않음)예요. 1.4 이전 `floating` bool에서 자동으로 옮겨져요.|
|`iconPath`|string?|자동으로 저장한 앱 아이콘 경로예요. 직접 설정하지 않아요.|
