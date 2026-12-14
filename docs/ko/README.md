<!-- LANGUAGE-LINKS:START -->
[English](../../README.md) · [한국어](README.md) · [日本語](../ja/README.md) · [简体中文](../zh-Hans/README.md) · [繁體中文](../zh-Hant/README.md)
<!-- LANGUAGE-LINKS:END -->

<a id="tatami"></a>
# Tatami <img src="../../Resources/Marketing/app-icon.png" align="right" height="128" />

[![최신 릴리스](https://img.shields.io/github/v/release/PangMo5/Tatami?sort=semver)](https://github.com/PangMo5/Tatami/releases/latest) [![다운로드](https://img.shields.io/github/downloads/PangMo5/Tatami/total)](https://github.com/PangMo5/Tatami/releases/latest) ![macOS 14 이상](https://img.shields.io/badge/macOS-14%2B-blue) [![라이선스: AGPL-3.0-only](https://img.shields.io/badge/License-AGPL%203.0--only-blue)](../../LICENSE)

BSP 창 타일링을 갖춘 macOS 작업 공간 관리자예요.

*다다미*(畳)는 일본 전통 방의 바닥에 맞춰 까는 매트예요. 다다미를 맞춰 방을 채우듯, Tatami는 창을 배치해 Mac의 작업 공간을 정리해요.

Tatami는 앱을 가상 작업 공간에 모으고, 단축키나 설정한 트랙패드 제스처로 전환해요. BSP 엔진이 창을 자동으로 정리해줘요. SIP 설정을 바꾸거나 셸 스크립트를 작성할 필요가 없어요.

<a id="see-tatami-in-action"></a>
## Tatami 사용 모습

[![모든 작업에 알맞은 자리를 만들어요.](../../web/media/ko/tour.jpg)](https://tatami.pangmo5.dev/ko/#demo)

**[전체 작업 흐름 보기](https://tatami.pangmo5.dev/ko/#demo)**. 디자인, 글쓰기, 검토, 다음 할 일 빌려오기, 집중 환경 자동화, 두 번째 화면 연결까지 이어져요. 실제 Tatami로 창을 관리하며 앱과 내용은 데모용이에요. 표시한 단축키는 이 데모에서 설정한 키예요.

<details>
<summary>설정과 시작 안내 스크린샷</summary>

<p align="center">
  <img src="../../Resources/Marketing/screenshots/overview.png" alt="Tatami 시작 안내, 프로필과 작업 공간 설정, 타일링한 작업 공간 옆에 빌려온 임시 공간이에요." width="100%">
</p>

<p align="center"><sub>원본 크기: <a href="../../Resources/Marketing/screenshots/guided-setup.png">가이드 설정</a> · <a href="../../Resources/Marketing/screenshots/workspaces.png">작업 공간</a> · <a href="../../Resources/Marketing/screenshots/borrow.png">빌려오기</a></sub></p>

</details>

<a id="why-tatami"></a>
## 왜 Tatami인가요?

여러 앱으로 작업하다 보면 필요한 창을 찾고 다시 배치하는 데도 시간이 들어요. Tatami는 앱과 배치를 작업 공간에 함께 담아, 다시 돌아왔을 때 바로 이어서 작업할 수 있게 해요.

- 글쓰기, 개발, 검토처럼 작업마다 공간을 만들어 보세요. BSP 타일링이 새 창을 열 때마다 자리를 잡아주고, 작업 공간에 돌아오면 사용하던 앱과 배치로 바로 이어서 작업할 수 있어요.
- 프로젝트 빌드처럼 CPU를 많이 쓰는 작업 중에도 작업 공간 전환과 창 포커스가 빠르게 반응해요.
- 참고 자료나 대화가 있는 작업 공간을 옆으로 빌려오거나, 계속 확인할 창을 항상 위에 두세요. 빌려온 공간의 배치를 바꾸면 돌려보내도 변경 내용이 남아요. 공용 앱으로 등록하면 작업 공간을 옮겨도 그 창을 항상 위에 둘 수 있어요.
- 앱의 설정 화면에서 작업 공간과 단축키를 구성하세요. 디스플레이에 맞춘 프로필, TOML, 명령줄 도구, 훅으로 더 세밀하게 다룰 수도 있어요. 모두 같은 작업 공간을 제어하는 방법이에요.

<a id="why-i-built-tatami"></a>
## Tatami를 만든 이유

Tatami를 만들기 전에는 yabai, AeroSpace, FlashSpace + Rectangle 조합을 오가며 제게 맞는 작업 환경을 찾았어요. yabai의 속도와 기능이 마음에 들었지만, 원하는 기능 중 일부는 SIP를 부분적으로 꺼야 했어요. 당시 AeroSpace의 작업 공간 동작은 Mission Control을 자주 쓰는 제 방식과 맞지 않았어요. FlashSpace에서는 앱을 숨기는 방식과, 앱을 미리 등록해 둔 가상 작업 공간을 활용하는 방식이 마음에 들었어요. 창 배치는 Rectangle로 보완하며 사용했어요.

[FlashSpace에 기여하면서](https://github.com/wojciech-kulik/FlashSpace/pulls?q=is%3Apr+author%3APangMo5) 작업 공간과 창 배치를 연결하는 아이디어도 [제안했어요](https://github.com/wojciech-kulik/FlashSpace/discussions/9). 메인테이너는 작업 공간 관리에 집중하고 타일링은 다른 도구에 맡기는 방향을 선택했어요. 그 방향을 존중하면서도, 작업 공간과 창 관리를 하나의 앱에서 함께 다루는 방법을 계속 탐구하고 싶었어요.

Mission Control을 계속 쓰면서 작업 공간과 창을 더 자유롭게 다루고 싶었어요. 기능뿐 아니라, 조작할 때 빠르고 쾌적하게 반응하는 경험도 중요했어요. 그래서 앱, 배치, 디스플레이, 자동화가 함께 동작하는 Tatami를 만들었어요. macOS에 익숙한 설정 화면에서 구성할 수 있고, SIP를 변경할 필요도 없어요.

<a id="features"></a>
## 주요 기능

<a id="workspaces"></a>
### 작업 공간

<a href="https://tatami.pangmo5.dev/ko/#demo-workspaces" title="영상 보기"><img align="right" src="../../web/media/ko/workspaces.jpg" alt="작업 사이를 오가기" width="160"></a>

- **가상 작업 공간:** 작업 공간마다 필요한 앱을 배정해서 모아요.
- **편한 방식으로 전환:** 단축키, 트랙패드 제스처, 최근 작업 공간 이동을 사용할 수 있어요.
- **제스처 설정:** 세 손가락·네 손가락 쓸기의 모든 방향에 동작을 연결해요. 특정 프로필이나 작업 공간으로 가는 명령도 연결할 수 있어요.
- **작업 공간마다 키 하나:** 전환·배정·빌려오기 보조키와 **작업 공간 키**를 함께 눌러요. 같은 키 체계로 최근·다음·이전 작업 공간에도 이동할 수 있고, 각 동작에 별도 단축키를 지정할 수도 있어요.
- **전환 방식 선택:** 끝에서 처음으로 돌아가기, 빈 공간 건너뛰기, 앱 포커스 따라가기를 설정할 수 있어요.
- **자동 열기:** 작업 공간으로 전환하면 지정한 앱을 실행하고, 창을 닫았더라도 다시 들어올 때 열어요.
- **화면별 작업 공간:** 특정 화면에 고정하거나 마우스가 있는 화면에 열 수 있어요. 각 화면은 재실행 후에도 활성·최근 작업 공간을 기억해요. 다음·이전·최근 이동의 범위는 각각 현재 화면이나 전체 화면으로 정할 수 있어요.
- **작업 공간 체인:** 프로필 안의 작업 공간을 순서대로 연결해요. 어느 구성원을 선택해도 체인 우선순위, 연결된 화면 고정, 동적 배치에 따라 함께 놓여요. 포커스는 선택한 작업에 남아요.
- **화면 간 조작:** 다른 화면으로 포커스를 옮기거나 포커스한 앱을 다른 작업 공간에 보낼 수 있어요.
- **공용 앱:** 모든 작업 공간에서 함께 쓸 앱을 추가해요.
- **선택한 작업 공간이 우선이에요:** 여러 작업 공간에 등록한 앱은 다른 화면에 있어도 직접 선택한 작업 공간으로 따라와요. 다른 창은 원래 작업 공간에 남고, 빈 화면은 해당 화면의 이력을 따라 전환해요.

<br clear="right">

<a id="window-tiling-bsp"></a>
### 창 타일링(BSP)

<a href="https://tatami.pangmo5.dev/ko/#demo-tiling" title="영상 보기"><img align="right" src="../../web/media/ko/tiling.jpg" alt="새 창이 제자리를 찾도록 하기" width="160"></a>

- **자동 BSP 배치:** 새 창을 현재 삽입 지점이나 포커스된 타일 옆에 배치해요. 둘 다 없으면 트리에서 가장 얕은 타일을 사용해요.
- **스택 그룹:** 작업 공간에서 관련 앱이나 멀티 윈도우 앱을 묶어 한 타일을 공유하고, 화면을 더 쪼개지 않고 제자리에서 번갈아 전환해요. 창 전환기에서 그룹 색상도 함께 볼 수 있어요 ([데모 보기](https://tatami.pangmo5.dev/ko/#demo-stack-groups)).
- **창 모서리 표시:** 스택, 공용, 빌려오기, 항상 위, 확대된 창을 모서리 배지로 한눈에 구분할 수 있어요.
- **키보드 조작:** 권장 단축키에서는 `ctrl + alt`과 `h`, `j`, `k`, `l`로 포커스를 옮기고, 화살표 키로 창 위치를 바꾸며, `=` 또는 `-`으로 포커스된 타일을 키우거나 줄여요.
- **창 선택:** 전환 단축키를 짧게 누르면 바로 전환하고, 보조키를 길게 누르면 앱·창 목록이 나타나요. 포인터가 있는 화면 안에서 동작하고 공용 앱도 포함할 수 있어요. 각 창의 상태를 보며 키보드나 마우스로 정확히 고를 수 있어요.
- **확대와 분할:** 창 하나를 작업 공간 크기로 펼치거나 나누는 방향을 바꿔요.
- 편집기에서 배치를 회전하거나 뒤집을 수 있어요. **배치 균등**은 지금의 분할 구조를 유지하면서 행 높이와 열 너비를 고르게 맞춰요. **배치 초기화**는 현재 타일 순서대로 공간을 다시 나눠요. 두 명령 모두 스택을 유지해요.
- **드래그 편집:** 미리보기를 보며 창을 교체하거나 다른 자리에 넣어요. 가장자리를 직접 조절한 비율도 배치에 반영돼요.
- **배치 기억:** 작업 공간 전환, 앱 재실행, 시스템 잠자기 후에도 배치 트리와 비율이 남아요.
- **여백 설정:** 창 사이와 바깥 여백을 정할 수 있어요.

<br clear="right">

<a id="profiles"></a>
### 프로필

<a href="https://tatami.pangmo5.dev/ko/#demo-profiles" title="영상 보기"><img align="right" src="../../web/media/ko/profiles.jpg" alt="전체 구성 전환하기" width="160"></a>

- **독립 프로필:** 작업 공간을 묶어 전체 구성을 한 번에 바꿔요. 프로필마다 작업 공간·앱 배정·단축키를 따로 저장해요.
- **빠른 프로필 전환:** 단축키나 메뉴 막대에서 전환해요. 모든 화면을 새 구성으로 정리하고 재실행 후에도 알맞은 프로필로 돌아와요.
- **화면에 맞춰 활성화:** 화면 수나 특정 화면의 연결·해제에 따라 자동 전환해요. 같은 우선순위의 규칙이 겹치면 알려줘요.
- **프로필 아이콘:** 사이드바·메뉴 막대·전환 알림에 표시할 SF Symbol을 정해요.
- **기존 구성 재사용:** **가져오기**와 **복제**에서 같은 미리보기를 사용해요. 변경 전에 작업 공간·앱·설정·저장한 배치를 골라 포함하거나 제외할 수 있어요.

<br clear="right">

<a id="borrow-compose-two-workspaces"></a>
### 빌려오기: 두 작업 공간 함께 쓰기

<a href="https://tatami.pangmo5.dev/ko/#demo-borrow" title="영상 보기"><img align="right" src="../../web/media/ko/borrow.jpg" alt="대화를 옆으로 가져오기" width="160"></a>

- **나란히 사용:** 다른 작업 공간을 화면 가장자리로 빌려와요. 두 영역은 따로 타일링되며 창은 경계를 넘지 않아요.
- **실제 작업 그대로:** 빌려온 영역은 실제 작업 공간이에요. 편집한 내용은 원래 공간에도 남아요.
- **방향 선택:** 빌려오기 보조키와 작업 공간 키를 누른 뒤 `h`, `j`, `k`, `l` 또는 화살표를 눌러요. 전체 또는 작업 공간별 기본 위치와 크기도 설정할 수 있어요.
- **경계를 넘는 포커스와 전환:** 방향 포커스와 포인터 따라가기가 두 영역을 오가요. 돌려보내기 전까지 두 영역의 타일링 창을 함께 전환해요. 빌려온 공간을 활성화하면 완전히 전환하고 다시 빌리면 기본적으로 돌려보내요. `esc`로 위치 선택을 취소해요.
- **소속 표시:** 빌려온 창에는 해당 작업 공간의 아이콘이 보여요.
- **임시 공간:** 빌려오기로만 쓰는 공간이에요. 일반 전환이나 단독 활성화에는 포함되지 않고, 꺼낼 때 필요한 앱이 열려요.
- **현재 화면으로 불러와요:** 다른 화면에 열린 임시 공간을 부르면 기존 영역을 마우스가 있는 화면으로 옮기고 이전 화면의 원래 배치를 복원해요. 설정에서 끄면 현재 위치를 유지해요.

<br clear="right">

<a id="always-on-top"></a>
### 항상 위

<a href="https://tatami.pangmo5.dev/ko/#demo-shared" title="영상 보기"><img align="right" src="../../web/media/ko/shared.jpg" alt="여러 작업에서 같은 상태 창 보기" width="160"></a>

- **작업 공간별 또는 공용:** 한 공간에서만 앱을 항상 위에 두거나 공용 앱으로 추가해 어디서나 볼 수 있어요.
- **SIP 변경 불필요:** ScreenCaptureKit 미러를 항상 위에 두고, 조작할 때 실제 창으로 연결해요.
- **예측 가능한 순서:** 항상 위에 둔 여러 창은 최근 포커스한 순서로 쌓여요. 화면 기록 권한이 필요해요.
- **그대로 두기:** 창의 위치와 크기를 유지하면서 자동 열기·포커스·마우스에 따른 포커스·창 전환에 참여해요. 미러나 화면 기록 권한 없이 사용할 수 있어요.

<br clear="right">

<a id="focus--cursor"></a>
### 포커스와 커서

<a href="https://tatami.pangmo5.dev/ko/#demo-focus" title="영상 보기"><img align="right" src="../../web/media/ko/focus.jpg" alt="내 의도에 따라 포커스 이동하기" width="160"></a>

- **두 가지 포커스 방식:** 마우스 따라가기는 포인터 아래 창에 키보드 포커스를 줘요. 포커스 따라가기는 Tatami가 창을 바꿀 때 포인터를 옮겨요. 항상 위·공용 항상 위·그대로 두기 창에서도 동작해요.
- **닫은 뒤 포커스:** 남은 창 중 가장 최근에 쓰던 창으로 돌아가요.
- **커서 제어:** 작업 공간을 전환하는 동안 커서를 숨길 수 있어요.

<br clear="right">

<a id="interface--config"></a>
### 화면과 설정

<a href="https://tatami.pangmo5.dev/ko/#demo-cli" title="영상 보기"><img align="right" src="../../web/media/ko/cli.jpg" alt="CLI로 집중할 환경 준비하기" width="160"></a>

- **다섯 언어:** macOS 앱 언어 설정에 따라 영어·한국어·일본어·중국어 간체·대만 번체로 쓸 수 있어요.
- **메뉴 막대 설정:** 활성 작업 공간의 아이콘·이름과 필요한 경우 프로필의 아이콘·이름을 표시해요.
- **화면 알림:** 작업 공간·프로필·항상 위·앱 배정·배치·빌려오기 결과를 해당 화면에서 짧은 애니메이션으로 알려줘요. 아홉 위치와 세 크기를 고르거나, 훅으로 같은 다국어 알림을 다른 도구에 전달할 수 있어요.
- **작업 공간 아이콘:** 작업 공간마다 SF Symbol을 고를 수 있어요.
- **네이티브 설정:** SwiftUI로 만든 설정 화면을 사용해요.
- **설정 검색:** 설정에서 Command-F를 눌러 이름, 설명, 지정한 단축키나 FFM·MFF 같은 약어로 항목을 찾아요. 결과를 선택하면 해당 항목으로 이동해 강조해요.
- **skhd 형식 단축키:** 예를 들어 `ctrl + alt - h`처럼 써요.
- **TOML 설정:** `~/.config/tatami/config.toml`을 직접 수정할 수 있어요. XDG 경로와 설정 바로 적용을 지원해요.
- **훅 편집기:** **설정 → 훅**에서 수명 주기·화면 알림 훅을 추가·수정·삭제하거나 켜고 끌 수 있어요. 실행 파일, 인자, 환경 변수, 작업 폴더, 제한 시간도 지정해요.
- **CLI 자동화:** `tatami workspace activate <workspace>`, `tatami workspace list` 같은 명령을 스크립트에서 사용할 수 있어요.
- **업데이트 채널**에서 Sparkle을 통해 안정 버전만 받을지, 나이틀리 미리보기도 받을지 선택할 수 있어요.

<br clear="right">

<a id="guided-setup"></a>
### 시작 안내

<a href="https://tatami.pangmo5.dev/ko/#demo-guided-setup" title="영상 보기"><img align="right" src="../../web/media/ko/guided-setup.jpg" alt="직접 사용하며 익히기" width="160"></a>

- **내 앱으로 배우기:** 먼저 대화형 환영 둘러보기를 살펴본 뒤 평소 오가는 일에 맞춰 작업 공간을 만들어요. 창 제어를 허용하면 모니터당 하나의 데스크탑으로 앱을 모아 내 Mac에서 직접 실습할 수 있게 안내해요.
- **이 Mac에서 시작:** 자주 쓰는 앱과 작업 방식 태그를 고르면 설정 안내가 열려 있는 창과 연결된 디스플레이를 참고해 구성을 제안해요. 직접 앱을 묶을 수도 있어요.
- **선택할 수 있는 AI 구성:** 로컬 에이전트(Codex, Claude Code, Antigravity)에서 바로 작업 구성을 받거나, 프롬프트를 복사해 원하는 외부 AI를 쓸 수 있어요. 지원하는 Mac에서는 Apple Intelligence도 사용할 수 있으며, 적용하기 전까지는 제안으로만 남아요.
- **내 Mac에서 직접 실습:** 타일링, 스택 그룹, 창 끌어 배치·위치 바꾸기, 포커스와 마우스, 빌려오기, 임시 공간, 창 배치 규칙을 애니메이션 미리보기와 실습으로 차례로 익혀요. 아직 설정하지 않은 기능은 구성을 바꾸지 않고 애니메이션 안내로 살펴볼 수 있어요.
- **초안부터 안전하게:** `config.toml`에 저장하기 전에 초안을 다듬거나, 확인을 거친 뒤 라이브 실습으로 넘어갈 수 있어요. **설정 → 일반**에서 언제든 다시 열 수 있어요.

<br clear="right">

<a id="requirements"></a>
## 필요한 환경

- macOS 14.0 이상
- 손쉬운 사용 권한(시스템 설정 → 개인정보 보호 및 보안 → 손쉬운 사용)
- 항상 위 기능을 사용할 때만 화면 기록 권한이 필요해요. 이 기능은 ScreenCaptureKit으로 창을 캡처해 보여줘요(시스템 설정 → 개인정보 보호 및 보안 → 화면 기록).

<a id="installation"></a>
## 설치

<a id="homebrew"></a>
### Homebrew

```sh
brew install --cask pangmo5/tap/tatami
```

[최신 릴리스](https://github.com/PangMo5/Tatami/releases/latest)에서 서명·공증된 `.dmg`을 내려받을 수도 있어요. 각 릴리스에는 해당 버전의 정확한 소스 코드도 연결되어 있어요.

<a id="update-channels"></a>
### 업데이트 채널

Homebrew나 공식 사이트에서 Tatami를 설치하면 안정 버전으로 시작해요. 같은 앱에서 서명된 미리보기 버전도 받으려면 **설정 → 일반 → 업데이트**의 **업데이트 채널**에서 **나이틀리**를 선택하세요. 두 채널 모두 새 안정 버전을 받을 수 있어요. **안정 버전**으로 돌아가면 나이틀리 안내가 중단되고, 더 새로운 안정 버전이 나올 때까지 현재 버전을 유지해요.

<a id="build-from-source"></a>
### 소스에서 빌드

Xcode 27.2와 함께 제공되는 Swift 6.4 툴체인을 사용해요. 앱은 macOS 14 이상에서 실행되며, 실행 환경과 빌드 도구의 요구사항은 별개예요.

```sh
mise install
make run
make test
```

`make build`는 앱을 실행하지 않고 `.build/app/debug/Tatami.app`을 만들어요. 로컬 빌드는 Apple Development 인증서로 서명해 다시 빌드해도 권한을 유지해요. 특정 인증서를 선택하려면 `.mise.local.toml`에 `CODESIGN_IDENTITY`를 설정하세요. Xcode에서 `Package.swift`를 열면 패키지를 탐색할 수 있어요.

<a id="configuration-and-automation"></a>
## 설정과 자동화

<a id="configuration"></a>
### 설정 안내

설정은 `~/.config/tatami/config.toml`에 저장돼요. `[settings.layout]`, `[settings.focus]`, `[settings.gestures]`, `[settings.shortcuts]` 같은 표로 나뉘며 작업 공간·앱 배정·공용 앱도 같은 파일에 있어요. 훅은 **설정 → 훅**이나 파일의 `[[hooks]]`에서 관리해요. GUI는 `command`을 셸 문자열로 합치지 않고 실행 파일과 각 인자를 따로 다뤄요. 앱이나 파일에서 수정하면 바로 반영돼요.

모든 항목과 기본값, 단축키 문법은 [docs/CONFIGURATION.md](CONFIGURATION.md)에서 확인해요.

회의 조작 창이나 작업 공간 전환 중 화면 속 화면처럼 앱마다 다른 동작은 [문제 해결](TROUBLESHOOTING.md)에서 확인해요.

<a id="command-line"></a>
### 커맨드라인

앱 번들 안에 `tatami` CLI가 들어 있어요. **설정 → 일반 → 명령줄 → 설치**에서 설치하세요. `tatami`을 `/usr/local/bin`에 심볼릭 링크로 연결하며 암호를 한 번 요청해요. 설치 후에는 다음처럼 사용해요.

```sh
tatami workspace list
tatami workspace activate "Browser"
tatami profile activate "Dual"
tatami window focus left
tatami layout balance
```

CLI는 프로필·작업 공간 관리, 훅 조회, 안정된 JSON 출력과 제스처로 실행할 수 있는 포커스·배치·앱·타일링·전환·빌려오기 명령을 분야별로 제공해요. Tatami가 실행 중이어야 해요.

[전체 CLI 안내](CLI.md)를 읽거나 [tatami.pangmo5.dev](https://tatami.pangmo5.dev/ko/cli.html)에서 웹으로 확인할 수 있어요.

> [!NOTE]
> Tatami는 **모니터마다 일반 macOS 데스크탑 하나를 관리해요**. Tatami의 작업 공간은 그 데스크탑 안에서 앱과 배치를 전환해요. 다른 macOS 데스크탑이나 전체화면도 사용할 수 있어요. Tatami 작업 공간을 직접 호출하면 대상 모니터가 관리 중인 데스크탑으로 돌아와요.

<a id="tech-stack"></a>
## 기술 구성

- **Swift Package Manager:** 제품 빌드, 의존성, 테스트
- **The Composable Architecture(TCA):** 앱 구조
- **swift-sharing:** 기능 간 상태 공유
- **swift-collections:** 타일링 핵심 경로의 순서 있는 집합·사전·데크
- **swift-toml:** 설정 저장
- **swift-subprocess:** 취소 가능하고 실행 시간이 제한된 훅
- **swift-yyjson:** 배치 저장소와 CLI 통신의 빠른 JSON 처리
- **Magnet:** Carbon 기반 전역 단축키
- **SFSafeSymbols:** 타입으로 검증하는 SF Symbol 목록
- **Sparkle:** 앱 업데이트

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
