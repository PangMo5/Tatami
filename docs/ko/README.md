<!-- LANGUAGE-LINKS:START -->
[English](../../README.md) · [한국어](README.md) · [日本語](../ja/README.md) · [简体中文](../zh-Hans/README.md) · [繁體中文](../zh-Hant/README.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami"></a>
# Tatami <img src="../../Resources/Marketing/app-icon.png" align="right" height="128" />

[![최신 릴리스](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest) [![다운로드](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest) ![macOS 14 이상](https://img.shields.io/badge/macOS-14%2B-blue) [![라이선스: AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](../../LICENSE)

작업별로 앱을 묶고 BSP 방식으로 창을 자동 배치하는 macOS 앱이에요.

단축키 한 번으로 편집기, 터미널, 미리보기를 함께 불러오세요. 메시지만 잠깐 확인할 땐 채팅을 옆에 띄워 두면 돼요.

작업 공간마다 창이 어떻게 나뉘어 있었는지 기억해요. 방에 맞춰 자리를 짜는 다다미(畳)에서 이름을 따왔어요. 단축키와 트랙패드 제스처를 쓸 수 있고, Mission Control과 시스템 무결성 보호(SIP)도 그대로 유지할 수 있어요.

<a id="see-tatami-in-action"></a>
## Tatami 사용 모습

[![채팅에서 약속 시간을 확인하고 포스터를 고친 뒤 검토하기](../../web/media/ko/tour.jpg)](https://tatami.pangmo5.dev/ko/#demo)

Tatami가 처음이라면 [AI와 첫 작업 공간 만들기](https://tatami.pangmo5.dev/ko/#demo-ai-start)부터 보세요. [기능별 영상](https://tatami.pangmo5.dev/ko/#workspaces) 아래의 **장면별 설명과 단축키**를 열면 원하는 장면부터 볼 수 있어요.

macOS 가상 머신에서 실제 Tatami로 녹화했어요. 앱과 내용, 단축키는 데모용으로 준비했어요.

<details>
<summary>앱 설정 화면과 첫 실행 안내 보기</summary>

<p align="center">
  <img src="../../Resources/Marketing/screenshots/ko/overview.png" alt="Tatami 설정, 옆에 빌려온 메모, 설정 안내의 작업 공간 초안" width="100%">
</p>

<p align="center"><sub><a href="../../Resources/Marketing/screenshots/ko/welcome.png">첫 화면 미리보기</a> ·
<a href="../../Resources/Marketing/screenshots/ko/guided-setup.png">설정 안내</a> ·
<a href="../../Resources/Marketing/screenshots/ko/workspaces.png">작업 공간</a> ·
<a href="../../Resources/Marketing/screenshots/ko/borrow.png">빌려오기</a></sub></p>

</details>

<a id="why-tatami"></a>
## 왜 Tatami인가요?

편집기 하나만 넣어도 작업 공간이 돼요. 브라우저 두 개를 번갈아 쓴다면 스택 그룹으로 묶어 같은 자리에서 전환하세요. 글을 쓰면서 미리 보기를 계속 봐야 한다면 편집기 옆에 두세요.

자료를 찾을 때도 코드를 검토할 때도 같은 브라우저를 쓴다면 두 작업 공간에 모두 넣으세요. 잠깐만 볼 때는 브라우저가 있는 작업 공간을 빌려왔다가 돌려보내면 돼요.

작업 공간마다 키 하나를 정하세요. 데모에서는 `3`이 채팅이에요. 함께 누르는 보조 키에 따라 동작이 달라져요.

|동작|데모 단축키|동작 결과|
| --- | --- | --- |
|전환|`⌃⌥⇧3`|채팅 작업 공간과 그곳의 창 배치를 불러와요.|
|빌려오기|`⌃⌥⌘3`|편집기 옆에 채팅을 잠깐 열었다가 돌려보내요.|
|앱 지정|`⌥⇧⌘3`|선택한 앱을 채팅에도 추가하고 그곳으로 이동해요. 원래 작업 공간에서도 계속 쓸 수 있어요.|

[세 동작을 영상으로 비교해 보세요](https://tatami.pangmo5.dev/ko/#demo-workspace-keys). 보조 키는 **설정 → 작업 공간 키**에서 바꿔요. 빌려올 위치를 물으면 방향키로 고르세요. [단축키 설정 가이드](CONFIGURATION.md#settingsshortcuts)

> [!NOTE]
> Tatami는 디스플레이마다 macOS 데스크탑 하나에서 창을 관리해요. 작업 공간을 바꾸면 그 데스크탑 안에서 앱과 배치가 바뀌어요. 다른 데스크탑과 macOS 전체 화면도 계속 쓸 수 있어요.
>
> 다른 데스크탑으로 이동하면 해당 화면에서만 관리를 잠시 멈추고 배치는 기억해요. 작업 공간을 직접 선택하면 해당 앱과 공용 앱을 관리하던 데스크탑으로 다시 모아요. 이때 그 화면에서 해당 앱의 macOS 전체 화면이 해제될 수 있어요. 다른 앱을 선택해 자동으로 전환할 때는 이렇게 옮기지 않아요.

<a id="why-i-built-tatami"></a>
## Tatami를 만든 이유

yabai의 빠른 반응이 좋았지만 제가 쓰고 싶던 기능 중에는 SIP를 일부 꺼야 하는 것도 있었어요. 당시 AeroSpace의 동작은 Mission Control을 자주 쓰던 제 방식과 잘 맞지 않았고요. 그래서 FlashSpace로 앱 묶음을 바꾸고 Rectangle로 창을 배치했어요.

[FlashSpace에 기여](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5)하면서 [작업 공간과 창 배치를 연결하는 방법을 제안했어요](https://github.com/wojciech-kulik/FlashSpace/discussions/9). 관리자는 타일링을 다른 도구에 맡기는 쪽을 택했어요. 저는 단축키 하나로 앱과 창 배치가 함께 돌아오면 좋겠다는 생각이 계속 들었고, 그래서 Tatami를 만들었어요.

<a id="features"></a>
## 주요 기능

<a id="workspaces"></a>
### 작업 공간

<a href="https://tatami.pangmo5.dev/ko/#demo-workspaces" title="영상 보기"><img align="right" src="../../web/media/ko/workspaces.jpg" alt="작업 전환과 복귀" width="160"></a>

- **작업별로 앱 묶기** · 코드를 짤 때와 글을 쓸 때 같은 편집기를 써도 작업 공간마다 다른 배치를 기억해요.
- **작업 공간 전환** · 단축키나 트랙패드 제스처로 작업 공간을 바꿔요. 방금 떠난 작업 공간으로 바로 돌아갈 수도 있어요.
- **트랙패드 제스처** · 세 손가락이나 네 손가락으로 쓸 때 방향마다 다른 동작을 지정할 수 있어요. 자주 쓰는 작업 공간이나 프로필로 바로 전환해 보세요.
- **단축키 설정** · 최근, 다음, 이전 작업 공간에도 같은 보조 키를 써요. 필요한 동작에만 별도 단축키를 지정할 수 있어요.
- **전환 방식 선택** · 마지막에서 처음으로 돌아가거나 빈 작업 공간을 건너뛰도록 설정할 수 있어요. 앱을 선택할 때 해당 작업 공간으로 자동 전환할 수도 있어요.
- **앱 자동 열기** · 작업 공간과 함께 열 앱을 고르세요. 창을 닫아도 다음에 이 작업 공간으로 돌아오면 다시 열려요.
- **화면별 작업 공간** · 작업 공간을 특정 화면에 고정하거나 포인터가 있는 화면에 열 수 있어요. Tatami를 다시 실행해도 화면마다 현재 작업 공간과 직전에 쓴 작업 공간을 기억해요. 다음·이전 이동과 최근 작업 공간으로 돌아가기의 범위는 각각 현재 화면이나 모든 화면으로 정할 수 있어요.
- **작업 공간 체인** · 프로필 안에서 자주 함께 쓰는 공간을 연결하세요. 포커스는 선택한 공간에 남고, 나머지는 우선순위에 따라 지정한 화면이나 다음 빈 화면에 열려요.
- **화면 간 이동** · 다른 화면으로 키보드 포커스를 옮기거나 선택한 앱을 다른 작업 공간으로 보낼 수 있어요.
- **공용 앱** · 캘린더처럼 어디서나 쓸 앱을 모든 작업 공간에 추가해요.
- **같은 앱을 두 화면에서 쓸 때** · 두 작업 공간에 같은 앱이 있다면 직접 선택한 공간에 그 앱의 창을 모아요. 다른 앱은 그대로 두고, 빈 화면은 해당 디스플레이의 작업 공간 기록을 따라요.

<br clear="right">

<a id="window-tiling-bsp"></a>
### 창 타일링(BSP)

<a href="https://tatami.pangmo5.dev/ko/#demo-tiling" title="영상 보기"><img align="right" src="../../web/media/ko/tiling.jpg" alt="창 하나 더 열기" width="160"></a>

- **자동 타일링(BSP)** · 새 창은 삽입할 곳으로 지정한 타일이나 포커스가 있는 타일을 나눠서 배치해요. 둘 다 없으면 가장 적게 나뉜 타일을 골라요.
- **스택 그룹** · 여러 앱의 관련 창을 한 타일에 모으세요. 창 전환 목록에서 같은 그룹은 같은 색으로 보여요. 창을 바꿔도 타일 크기는 그대로예요. [영상 보기](https://tatami.pangmo5.dev/ko/#demo-stack-groups)
- **창 모서리 표시** · 창 모서리에 배지를 표시해 스택에 속한 창, 공용 창, 빌려온 창, 항상 위에 둔 창, 확대한 창을 구분할 수 있어요.
- **키보드 조작** · 권장 설정에서는 `ctrl + alt` 조합을 누른 채 `h`, `j`, `k`, `l` 키로 포커스를 옮기세요. 같은 조합에서 방향키로 타일을 맞바꾸고 `=` 또는 `-` 키로 타일 크기를 조절해요.
- **창 전환 목록** · 단축키를 짧게 누르면 바로 전환해요. 보조 키를 길게 누르면 포인터가 있는 화면의 앱과 창이 보여요. 각 창의 상태를 확인하고 키보드나 마우스로 고르세요. 공용 앱도 목록에 포함할 수 있어요.
- **확대와 분할 방향** · 한 창을 작업 공간에 꽉 차게 확대하거나 타일을 나누는 방향을 바꿔요.
- **배치 편집** · 편집기에서 배치를 회전하거나 뒤집을 수 있어요. **배치 균등**은 지금의 분할 구조를 유지하면서 행 높이와 열 너비를 고르게 맞춰요. **배치 초기화**는 현재 타일 순서대로 공간을 다시 나눠요. 두 명령 모두 스택을 유지해요.
- **끌어서 배치** · 제목 막대를 다른 창 가운데에 놓으면 위치를 바꾸고, 가장자리에 놓으면 그쪽에 끼워 넣어요. 경계를 끌면 창 크기가 바뀌어요.
- **배치 기억** · 다른 작업 공간에 다녀오거나 Tatami를 다시 실행해도 창을 나눈 방향과 비율이 남아요. Mac을 잠자기에서 깨웠을 때도 마찬가지예요.
- **여백 설정** · 창 사이 간격과 화면 가장자리의 여백을 따로 정할 수 있어요.

<br clear="right">

<a id="profiles"></a>
### 프로필

<a href="https://tatami.pangmo5.dev/ko/#demo-profiles" title="영상 보기"><img align="right" src="../../web/media/ko/profiles.jpg" alt="환경별 프로필 전환" width="160"></a>

- **작업 환경 구분** · 프로필마다 작업 공간, 앱, 단축키를 따로 정해 두고 한꺼번에 바꿀 수 있어요.
- **프로필 전환** · 메뉴 막대나 단축키로 프로필을 고르면 화면마다 창을 다시 배치해요. Tatami를 다시 실행해도 선택한 프로필을 기억해요.
- **디스플레이 연결 규칙** · 화면 수가 바뀌거나 특정 모니터를 연결하고 분리할 때 프로필을 자동으로 바꿀 수 있어요. 우선순위가 같은 규칙이 겹치면 알려줘요.
- **프로필 아이콘** · 사이드바와 메뉴 막대, 프로필 전환 알림에 표시할 SF Symbol을 고르세요.
- **복사와 복제** · ‘다음에서 복사…’나 ‘복제’를 선택하면 미리보기가 열려요. 적용하기 전에 필요한 작업 공간, 앱, 설정, 저장한 배치만 고르세요.

<br clear="right">

<a id="borrow-compose-two-workspaces"></a>
### 빌려오기: 두 작업 공간 함께 쓰기

<a href="https://tatami.pangmo5.dev/ko/#demo-borrow" title="영상 보기"><img align="right" src="../../web/media/ko/borrow.jpg" alt="채팅 잠깐 빌려오기" width="160"></a>

‘타일링’으로 설정한 창을 빌려올 수 있어요. ‘항상 위’와 ‘그대로 두기’ 창은 따라오지 않아요. 다른 화면에서 이미 쓰는 작업 공간은 어디에 열려 있는지 알려줘요. 임시 공간은 포인터를 따라 다른 화면으로 옮길 수 있어요.

- **나란히 놓기** · 화면의 위, 아래, 왼쪽, 오른쪽 어디에든 다른 작업 공간을 빌려올 수 있어요. 양쪽 창은 각자의 공간 안에서 따로 배치돼요.
- **빌려온 창 크기 조절** · 빌려온 작업 공간에서 창 크기를 바꿔 보세요. 돌려보낸 뒤에도 그 비율이 남아요.
- **위치 선택** · 빌려올 위치를 물으면 보조 키에서 손을 떼세요. `h`, `j`, `k`, `l` 또는 방향키로 위치를 고르고, 취소하려면 `esc` 키를 누르세요. 기본 위치와 크기는 전체 또는 작업 공간별로 정할 수 있어요.
- **두 공간 사이에서 창 전환** · 양쪽 타일이 한 목록에 나타나요. 목록에서 창을 고르거나 방향별 단축키로 포커스를 옮기세요. ‘포커스를 따라가는 마우스’(MFF)를 켜면 포인터도 따라가요. 빌려온 작업 공간을 직접 선택하면 그곳으로 전환해요. 기본 설정에서는 빌려오기 단축키를 다시 누르면 돌려보내요.
- **빌려온 창 구분** · 빌려온 창에 작업 공간 아이콘을 표시하면 두 공간을 한눈에 구분할 수 있어요.
- **임시 공간** · 체크리스트나 터미널처럼 잠깐씩 쓸 앱을 넣어 두세요. 임시 공간은 일반 전환 목록에 없고 다른 작업 공간 옆에 빌려올 때만 열려요. 이때 타일링으로 지정한 앱이 자동으로 열려요.
- **포인터가 있는 화면으로 가져오기** · 다른 화면에서 임시 공간을 다시 부르면 열려 있던 창이 포인터가 있는 화면으로 옮겨오고 원래 화면은 이전 배치로 돌아가요. 임시 공간을 원래 위치에 두려면 이 옵션을 끄세요.

<br clear="right">

<a id="always-on-top"></a>
### 항상 위

<a href="https://tatami.pangmo5.dev/ko/#demo-shared" title="영상 보기"><img align="right" src="../../web/media/ko/shared.jpg" alt="상태 창을 여러 공간에서 보기" width="160"></a>

- **한 곳에서만 또는 어디서나** · 한 작업 공간에서만 창을 항상 위에 두거나, 앱을 공용 앱에 추가해 모든 작업 공간에서 항상 위에 둘 수 있어요.
- **화면 기록 권한** · Tatami는 ScreenCaptureKit으로 창의 모습을 실시간으로 가져와 다른 창 위에 보여줘요. 클릭하거나 드래그하면 실제 창을 조작해요. 시스템 무결성 보호(SIP)는 그대로 켜 두세요.
- **창이 겹치는 순서** · 여러 창을 항상 위에 두면 가장 최근에 쓴 창이 맨 앞에 와요.
- **그대로 두기** · 창을 직접 정한 위치와 크기로 유지해요. 작업 공간과 함께 앱을 열거나, 포인터를 올려 포커스를 옮기거나, 창 전환 목록에서 고를 수 있어요. 이 모드에는 화면 기록 권한이 필요 없어요.

<br clear="right">

<a id="focus--cursor"></a>
### 포커스와 커서

<a href="https://tatami.pangmo5.dev/ko/#demo-focus" title="영상 보기"><img align="right" src="../../web/media/ko/focus.jpg" alt="포커스와 포인터" width="160"></a>

- **포인터와 키보드 포커스** · ‘마우스를 따라가는 포커스’(FFM)를 켜면 포인터를 올린 창에 바로 입력할 수 있어요. ‘포커스를 따라가는 마우스’(MFF)를 켜면 창을 전환할 때 포인터도 따라가요. 공용 앱을 포함해 ‘항상 위’나 ‘그대로 두기’로 설정한 창에서도 동작해요.
- **창을 닫은 뒤** · 열려 있는 창 중 가장 최근에 쓴 창으로 포커스가 돌아가요.
- **포인터 숨기기** · 작업 공간을 전환하는 동안 포인터를 숨길 수 있어요.

<br clear="right">

<a id="interface--config"></a>
### 화면과 설정

<a href="https://tatami.pangmo5.dev/ko/#demo-cli" title="영상 보기"><img align="right" src="../../web/media/ko/cli.jpg" alt="터미널에서 작업 시작하기" width="160"></a>

- **지원 언어** · macOS에서 Tatami의 언어를 영어, 한국어, 일본어, 중국어 간체 또는 중국어 번체로 설정할 수 있어요.
- **메뉴 막대** · 현재 작업 공간의 이름이나 아이콘을 표시해요. 프로필 이름이나 아이콘도 함께 표시할 수 있어요.
- **화면 알림** · 작업 공간이나 프로필을 전환하면 해당 화면에 결과가 떠요. 앱을 추가하거나 창 배치를 바꿀 때, ‘항상 위’나 빌려오기를 쓸 때도 알림을 볼 수 있어요. 위치는 아홉 곳, 크기는 세 가지 중에서 고르세요. 훅으로 같은 내용을 다른 도구에 보낼 수도 있어요.
- **작업 공간 아이콘** · 작업 공간마다 SF Symbol을 고를 수 있어요.
- **앱에서 설정** · 단축키, 디스플레이 조건, 훅을 앱에서 직접 설정할 수 있어요.
- **설정 검색** · 설정에서 Command-F를 누르세요. 이름, 설명, 지정한 단축키나 FFM·MFF 같은 약어로 검색할 수 있어요. 결과를 선택하면 해당 항목으로 이동해 강조 표시해요.
- **단축키 표기법** · `ctrl + alt - h`처럼 skhd 형식으로 단축키를 적어요.
- **TOML 설정** · 기본 경로는 `~/.config/tatami/config.toml`예요. XDG 경로도 지원해요. 일부 설정은 파일을 저장하는 즉시 반영돼요.
- **훅 편집기** · **설정 → 훅**에서 앱 이벤트나 화면 알림에 맞춰 실행할 훅을 관리해요. 실행 파일, 인자, 환경 변수, 작업 폴더, 제한 시간을 지정하고, 잠시 쓰지 않을 훅은 꺼 둘 수 있어요.
- **CLI 자동화** · 스크립트에서 `tatami workspace activate <workspace>`, `tatami workspace list` 같은 명령을 실행할 수 있어요.
- **업데이트 채널** · 안정 버전만 받을지 나이틀리 미리보기도 받을지 선택하세요. 업데이트는 Sparkle이 처리해요.

<br clear="right">

<a id="guided-setup"></a>
### 설정 안내

<a href="https://tatami.pangmo5.dev/ko/#demo-guided-setup" title="영상 보기"><img align="right" src="../../web/media/ko/guided-setup.jpg" alt="예시 창으로 시작하기" width="160"></a>

‘작업 공간 만들기’를 누르세요. 처음에는 AI 제안 항목이 펼쳐져 있어요. 이미 앱을 배치했다면 기존 구성을 먼저 확인하고, 새 제안이 필요할 때 ‘AI로 작업 공간 제안 받기’를 여세요.

자주 쓰는 앱을 몇 개 고르면 작업 방식에 맞는 태그가 더 나타나요. 더 알려 주고 싶은 게 있으면 “편집기와 미리 보기는 나란히 두고, 채팅은 가끔만 확인해요”처럼 메모를 남기세요.

Codex, Claude Code, Antigravity 중 CLI가 설치된 도구를 선택하면 바로 초안을 요청할 수 있어요. 이미 AI와 나눈 이야기를 이어 가고 싶다면 그 대화에 프롬프트를 붙여 넣고 답변을 Tatami로 가져오세요.

[Codex CLI로 초안을 받는 과정](https://tatami.pangmo5.dev/ko/#demo-ai-start)을 보세요. 실제 CLI를 실행하고 로컬 테스트 서버에서 준비한 예시 답변을 받아 촬영했어요. [이미 쓰던 대화에서 답변을 가져오거나](https://tatami.pangmo5.dev/ko/#demo-ai-draft) 지원되는 Mac에서 Apple Intelligence를 쓸 수도 있어요.

처음부터 [직접 구성하려면](https://tatami.pangmo5.dev/ko/#demo-first-workspaces) ‘직접 수동으로 구성하기’를 여세요. 이미 쓰고 있는 작업 공간은 ‘작업 공간 직접 수정’에서 바꿀 수 있어요. 각 작업 공간에서 ‘앱 추가’를 누르세요. 하나씩만 넣어도 충분해요.

예시 창은 설정 안내 안에서만 움직여요. 내 창으로 실습하려면 먼저 동의하고 손쉬운 사용을 허용해야 해요. 실습을 시작하면 Tatami가 앱을 열거나 숨기고 창을 배치해요. 작업 공간과 단축키 변경은 바로 저장돼요.

프롬프트에는 앱 이름과 ID, 앱의 용도, 디스플레이 이름과 사용 가능한 화면 크기, 창 개수와 크기, 선택한 태그와 메모가 들어갈 수 있어요. 일부 앱만 포함하려면 직접 고르세요.

Tatami는 프롬프트를 만들 때 창 제목이나 화면 이미지를 수집하지 않아요. CLI는 프롬프트를 외부 서비스로 보낼 수 있어요. 내용을 먼저 확인하려면 프롬프트를 복사한 뒤 읽어 보고 대화에 붙여 넣으세요.

<br clear="right">

<a id="requirements"></a>
## 필요한 환경

- macOS 14.0 이상
- Tatami가 창을 옮기고 크기를 조절하고 포커스를 바꾸려면 **손쉬운 사용** 권한이 필요해요. Tatami의 **설정 → 일반 → 권한**에서 허용하세요.
- **화면 기록**은 **항상 위**를 쓸 때만 같은 곳에서 허용하면 돼요. 새로 권한을 허용한 뒤에는 Tatami를 다시 실행하세요.

<a id="installation"></a>
## 설치

<a id="homebrew"></a>
### Homebrew

```sh
brew install --cask pangmo5/tap/tatami
```

[최신 릴리스](https://github.com/PangMo5/Tatami/releases/latest)에서 서명과 공증을 마친 `.dmg` 파일을 내려받을 수도 있어요. 릴리스마다 해당 버전의 소스 코드도 함께 제공해요.

<a id="update-channels"></a>
### 업데이트 채널

Homebrew나 공식 사이트에서 Tatami를 설치하면 안정 버전으로 시작해요. 같은 앱에서 서명된 미리보기 버전도 받으려면 **설정 → 일반 → 업데이트**의 **업데이트 채널**에서 **나이틀리**를 선택하세요. 두 채널 모두 새 안정 버전을 받을 수 있어요. **안정 버전**으로 돌아가면 나이틀리 안내가 중단되고, 더 새로운 안정 버전이 나올 때까지 현재 버전을 유지해요.

<a id="build-from-source"></a>
### 소스에서 빌드

빌드에는 Swift 6.4가 포함된 Xcode 27.2를 사용하세요. 앱은 macOS 14 이상에서 실행돼요.

```sh
mise install
make run
make test
```

`make build` 명령은 `.build/app/debug/Tatami.app` 경로에 앱을 만들어요. 빌드가 끝나도 앱은 실행되지 않아요. 로컬 빌드는 Apple Development 인증서로 서명해서 다시 빌드해도 권한을 유지해요. 인증서를 직접 고르려면 `.mise.local.toml` 파일에 `CODESIGN_IDENTITY` 값을 설정하세요. Xcode에서 `Package.swift` 파일을 열면 패키지를 살펴볼 수 있어요.

<a id="configuration-and-automation"></a>
## 설정과 자동화

<a id="configuration"></a>
### 설정 가이드

기본 설정 파일은 `~/.config/tatami/config.toml`예요. 설정, 프로필, 앱 배정, 공용 앱을 여기에 저장해요. 훅은 **설정 → 훅**이나 `[[hooks]]`에서 관리하세요. 실행 파일 경로와 각 인자를 따로 입력해요. 지원되는 변경은 실행 중에도 반영돼요.

각 항목의 기본값과 단축키 문법은 [설정 가이드](CONFIGURATION.md)에서 확인하세요.

회의 조작 창이나 작업 공간 전환 중 화면 속 화면처럼 앱마다 다른 동작은 [문제 해결](TROUBLESHOOTING.md)에서 확인해요.

<a id="command-line"></a>
### 커맨드라인

**설정 → 일반 → 명령줄 → 설치**에서 앱에 포함된 `tatami` 명령을 설치하세요. `/usr/local/bin`에 링크를 만들 때 관리자 암호를 요청해요. Tatami를 켜 둔 상태에서 `tatami workspace list` 명령을 실행하면 내 작업 공간 이름을 확인할 수 있어요.

```sh
tatami workspace list
tatami workspace activate "Design"
tatami layout balance
tatami workspace borrow from "Notes"
```

`Design`, `Notes` 자리에는 내 작업 공간 이름을 넣으세요. 빌려온 공간을 돌려보내려면 `tatami workspace dismiss-borrow` 명령을 실행하세요.

JSON 출력, 훅, 종료 코드와 스크립트 작성법은 [CLI 가이드](CLI.md)나 [웹사이트](https://tatami.pangmo5.dev/ko/cli.html)에서 확인하세요.

<a id="tech-stack"></a>
## 기술 구성

- **Swift Package Manager** · 제품 빌드, 의존성, 테스트
- **The Composable Architecture(TCA)** · 앱 구조
- **swift-sharing** · 기능 간 상태 공유
- **swift-collections** · 창 배치에 쓰는 순서 있는 집합, 딕셔너리, 덱
- **swift-toml** · 설정 저장
- **swift-subprocess** · 실행 시간을 제한하거나 중간에 취소할 수 있는 훅
- **swift-yyjson** · 배치 저장소와 CLI 통신의 빠른 JSON 처리
- **Magnet** · Carbon 기반 전역 단축키
- **SFSafeSymbols** · 타입으로 검증하는 SF Symbol 목록
- **Sparkle** · 앱 업데이트

<a id="acknowledgements"></a>
## 도움을 준 프로젝트

Tatami는 Wojciech Kulik의 [FlashSpace]에서 가상 작업 공간 전환 개념을, koekeishiya의 [yabai]에서 창 타일링 방식을 참고했어요. 출처는 [NOTICE.md](NOTICE.md), 의존성 라이선스는 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)에서 확인할 수 있어요.

<a id="support-development"></a>
## 개발 후원

Tatami가 도움이 됐다면 커피 한 잔으로 개발을 후원할 수 있어요.

<a href="https://buymeacoffee.com/pangmo5"><img src="https://pangmo5.dev/buy-me-a-coffee.png" alt="Buy Me a Coffee에서 개발 후원하기" width="144"></a>

<a id="license"></a>
## 라이선스

[AGPL-3.0-only](../../LICENSE).

[FlashSpace]: https://github.com/wojciech-kulik/FlashSpace
[yabai]: https://github.com/koekeishiya/yabai
