<!-- LANGUAGE-LINKS:START -->
[English](../TROUBLESHOOTING.md) · [한국어](TROUBLESHOOTING.md) · [日本語](../ja/TROUBLESHOOTING.md) · [简体中文](../zh-Hans/TROUBLESHOOTING.md) · [繁體中文](../zh-Hant/TROUBLESHOOTING.md)
<!-- LANGUAGE-LINKS:END -->

<a id="troubleshooting"></a>
# 문제 해결

<a id="a-shortcut-in-a-demo-does-something-else-on-my-mac"></a>
## 영상과 내 Mac에서 단축키 동작이 달라요

영상은 예시 설정으로 촬영했어요. 설정에서 Command-F를 눌러 동작 이름이나 단축키로 찾아보세요. **작업 공간 키**와 해당 작업 공간의 단축키를 함께 확인하세요. 공간에 직접 등록한 단축키가 있으면 그 동작에 한해 보조 키 조합보다 우선해요.

<a id="borrow-waits-for-another-key"></a>
## 빌려오기 단축키를 눌렀는데 바로 열리지 않아요

누르고 있던 키에서 손을 떼고 방향키나 H, J, K, L을 누르세요. 다음부터 바로 열려면 `settings.switching.borrowDefaultEdge` 항목에 위치를 정해 두세요. 각 작업 공간의 `borrowEdge` 설정이 우선이에요. 다른 화면에서 이미 쓰고 있는 공간이라면 [디스플레이 설정](CONFIGURATION.md#settingsswitching)도 확인하세요.

<a id="a-window-moved-when-i-switched-tasks"></a>
## 작업 공간을 바꾸니 다른 화면에서 창이 옮겨왔어요

먼저 앱이 어느 공간에 있는지 확인하세요. 두 작업 공간에 같은 앱을 넣었다면 한쪽을 직접 선택할 때 다른 화면에서 쓰던 창도 옮겨올 수 있어요. Tatami는 앱 단위로 배정하기 때문에 같은 앱에 열린 문서 두 개가 함께 이동할 수 있어요.

잠깐 확인하려면 [빌려오기](https://tatami.pangmo5.dev/ko/#demo-borrow-placement)를 써 보세요. 어느 작업 공간에서나 쓰려면 공용 앱에 추가하세요. 창의 크기와 위치를 유지하려면 ‘그대로 두기’를 선택해요. 앱을 쓸 곳과 표시 방식은 따로 정할 수 있어요.

다른 데스크탑으로 이동하면 해당 화면에서만 관리를 잠시 멈추고 배치는 기억해요. 작업 공간을 직접 선택하면 해당 앱과 공용 앱을 관리하던 데스크탑으로 다시 모아요. 이때 그 화면에서 해당 앱의 macOS 전체 화면이 해제될 수 있어요. 다른 앱을 선택해 자동으로 전환할 때는 이렇게 옮기지 않아요.

<a id="a-floating-control-disappears-or-brings-its-app-back"></a>
## 별도 컨트롤이 사라지거나 앱이 다시 나타나요.

일부 앱은 일반 창과 같은 프로세스에서 회의 녹화 버튼이나 화면 속 화면을 띄워요. 작업 공간을 바꿀 때 macOS가 앱을 숨기면 조작 창도 함께 사라질 수 있어요. 앱이 스스로 다시 활성화되면서 원래 창이나 작업 공간까지 돌아오는 경우도 있어요.

다음과 같은 앱에서 생길 수 있어요.

- AI Meeting Notes로 회의를 기록 중인 Notion
- Google Chrome이나 Dia 같은 브라우저의 화면 속 화면

앱을 예외 목록에 추가해 보세요.

1. **설정 → 작업 공간**에서 **플로팅 컨트롤이 있는 앱** 항목을 찾으세요.
2. **+** 버튼을 눌러 실행 중인 앱을 고르세요. 앱이 열려 있지 않으면 **파일에서 선택…** 메뉴를 사용하세요.
3. 기존 작업 공간 배정은 그대로 두세요. 공용 앱으로 추가하는 것보다 좁은 범위의 설정이에요.

작업 공간을 바꾸거나 빌려올 때 조작 창이 화면에 보이면 등록한 앱을 숨기지 않아요. 조작 창이 앱의 최상위 창이고 일반 창과 다른 WindowServer 레이어에 있어야 해요. 이때 같은 앱의 일반 창은 계속 열려 있지만 포커스 이동, 창 전환, 배치, 드래그, 앱 추가 대상에서 빠져요. 타일 뒤에 남아 있거나 Mission Control에 보일 수 있어요.

조건에 맞는 조작 창이 사라지면 다음 전환부터 앱이 다시 숨겨져요. 화면 밖에 있거나 투명한 창, 일반 창과 같은 레이어에 있는 창, 보조 프로세스가 띄운 창, 손쉬운 사용에서 최상위 창으로 확인되지 않는 창에는 예외를 적용하지 않아요.

> [!NOTE]
> 화면 속 화면이 타일링되는 문제는 별개예요. Tatami는 일반 레이어 밖의 PiP를 자동으로 타일링에서 제외하므로 앱 등록이 필요하지 않아요. 작업 공간을 바꿀 때 브라우저와 함께 PiP가 숨겨지는 경우에만 브라우저를 등록하세요.

`config.toml` 파일을 직접 관리한다면 앱의 번들 식별자를 정확히 입력하세요.

```toml
[settings.visibility]
overlayAwareApps = [
  "notion.id",
  "com.google.Chrome",
  "company.thebrowser.dia",
]
```

계속 사라진다면 **설정 → 일반**에서 디버그 로그를 켜고 작업 공간을 한 번 전환해 보세요. `~/.config/tatami/tatami.log` 파일에서 `OverlayAware evaluate ... preserve=` 항목을 찾으세요. 결과가 `preserve=false`라면 해당 컨트롤이 위 조건을 충족하지 못한 거예요.

<a id="fullscreen-zoom-changes-after-connecting-a-display"></a>
## 디스플레이 연결 후 전체 화면 상태가 달라져요

현재 프로필과 작업 공간을 확인해 보세요. 연결된 모니터가 바뀌면 디스플레이 규칙에 따라 프로필이 자동으로 전환될 수 있어요. 다른 프로필에 같은 앱이 있어도 레이아웃과 전체 화면 상태는 작업 공간마다 따로 기억해요. 사용하는 각 프로필에서 배치를 설정하거나, 원치 않는 전환이라면 프로필의 디스플레이 규칙을 조정하세요.
