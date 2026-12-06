<p align="center"><img src="docs/media/icon.png" width="128" alt="Separatit 앱 아이콘"></p>

# Separatit

[English](README.md) · [简体中文](README.zh-CN.md) · [繁體中文](README.zh-TW.md) · [日本語](README.ja.md) · **한국어** · [Español](README.es.md) · [Français](README.fr.md) · [Deutsch](README.de.md)

[![macOS](https://github.com/open-string/Separatit/actions/workflows/macos.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/macos.yml)
[![Windows](https://github.com/open-string/Separatit/actions/workflows/windows.yml/badge.svg)](https://github.com/open-string/Separatit/actions/workflows/windows.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

**컴퓨터에서 재생 중인 모든 오디오를 보컬, 베이스, 드럼, 그 외 악기로 실시간 분리합니다.**

<p align="center"><img src="docs/media/four-stems.gif" width="720" alt="Separatit이 곡을 보컬, 베이스, 드럼, 그 외로 실시간 분리하는 모습"></p>

Separatit은 시스템 전체 소리 또는 브라우저나 음악 플레이어 같은 앱 하나의 소리를 받아 네 개의 스테레오 트랙으로 실시간 분리합니다. 보컬을 줄이고 따라 부르거나, 베이스를 음소거하고 직접 연주하거나, 결과를 녹음할 수 있습니다. 분리는 함께 제공되는 모델로 내 컴퓨터에서 처리되며, 오디오는 업로드되지 않습니다.

| 플랫폼 | 상태 | 요구 사항 |
| --- | --- | --- |
| macOS | 정식 버전 | Apple Silicon, macOS 15 이상 |
| Windows | **베타** | Windows 11 x64와 최신 드라이버가 설치된 외장 GPU(NVIDIA, AMD Radeon 또는 Intel Arc) |

최신 버전은 [Releases](https://github.com/open-string/Seperatit/releases)에서 내려받으세요. macOS에서는 공증된 DMG를 사용하세요.

## 기능

<table>
  <tr>
    <td width="50%" align="center"><img src="docs/media/pick-a-source.gif" alt="어떤 음원이든 선택"><br><b>어떤 음원이든 선택</b></td>
    <td width="50%" align="center"><img src="docs/media/play-along.gif" alt="파트를 음소거하고 직접 연주"><br><b>파트를 음소거하고 직접 연주</b></td>
  </tr>
  <tr>
    <td width="50%" align="center"><img src="docs/media/jam.gif" alt="내 악기로 Jam"><br><b>내 악기로 Jam</b></td>
    <td width="50%" align="center"><img src="docs/media/record.gif" alt="내 연주를 녹음"><br><b>내 연주를 녹음</b></td>
  </tr>
</table>

- **모든 음원**: 시스템 전체 출력을 분리하거나, 실행 중인 앱 하나를 고를 수 있습니다.
- **네 개의 트랙**: 보컬, 베이스, 드럼, 그 외. 트랙마다 볼륨, 음소거, 레벨 미터(−48~0 dBFS)가 있습니다. 슬라이더를 두 번 클릭하면 100%로 돌아갑니다.
- **지연 시간 선택**: '설정'에서 '낮은 지연'(약 337ms, M4 이상 칩이 탑재된 Mac 권장), '표준'(약 417ms, GPU 부하 약 절반), '절전'(약 497ms, 기본값, GPU 부하 약 3분의 1), '가벼운 분리'(약 314ms, 모든 Mac의 CPU에서 동작하는 별도의 240만 파라미터 모델, 분리 품질은 다소 낮음) 중에서 고를 수 있습니다. 출력 장치에 따라 지연이 조금 더 늘어날 수 있습니다.
- **Jam**: 오디오 인터페이스 입력, MIDI 키보드 또는 컴퓨터 키보드로 함께 연주할 수 있습니다. MIDI는 내장 피아노나 컴퓨터에 설치된 AU, VST3, VST2 악기를 사용합니다.
- **녹음**: 원본 음원이나 분리된 믹스를 Jam 연주와 함께 WAV 파일로 저장합니다.
- **다른 앱으로 보내기**: 믹스를 가상 모노 출력(macOS)이나 VB-CABLE(Windows)로 보내 OBS 등에서 사용할 수 있습니다.
- **8개 언어**: 영어, 중국어 간체, 중국어 번체, 일본어, 한국어, 스페인어, 프랑스어, 독일어를 지원하며, 라이트 모드와 다크 모드를 지원합니다.

## macOS에서 사용하기

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 윈도우: 네 개의 트랙, Jam 트랙, 출력 메뉴">
  </picture>
</p>

1. Separatit을 엽니다. 처음 열 때는 macOS가 요청하면 시스템 오디오 녹음을 허용하세요. 음원은 기본적으로 '시스템 오디오'이며, 음원 메뉴에서 실행 중인 앱을 고를 수도 있습니다.
2. 윈도우 오른쪽 위의 Separatit 스위치를 켜고 오디오를 재생합니다.
3. 네 트랙을 조절합니다. 믹스는 선택한 출력 장치로 재생되며, 처음에는 macOS 기본 출력을 따릅니다.

분리를 중지하거나 앱을 종료하면 음원이 원래대로 재생됩니다.

**메뉴 막대**: 메뉴 막대 아이콘은 기본적으로 표시됩니다. 최소화하면 분리는 계속되고 윈도우와 Dock 아이콘이 숨겨집니다. 아이콘을 클릭하면 녹음 버튼, Separatit 스위치, 각 트랙의 볼륨이 있는 패널이 열리고, 여기에서 윈도우를 다시 열 수도 있습니다. 오른쪽 클릭하면 분리를 시작하거나 중지하고 앱을 종료할 수 있습니다. 윈도우를 닫으면 앱이 종료됩니다. '설정'(⌘,)에서 아이콘을 끄면 최소화할 때 Dock으로 들어갑니다.

**출력**: 윈도우 아래쪽에서 출력 장치를 선택합니다. '모노 가상 출력 추가…'를 선택하면 다른 앱에서 입력으로 쓸 수 있는 `Separatit Mono`가 만들어집니다. 드라이버를 설치하려면 관리자 승인이 필요하며, 설치 후 macOS 오디오 서비스가 다시 시작됩니다.

**Jam**: 윈도우 오른쪽 아래의 'Jam'을 클릭하고 오디오 인터페이스 입력이나 MIDI 장치를 선택합니다. 악기 플러그인을 선택한 상태에서는 옆의 슬라이더 버튼(⌥⌘E)으로 편집기를 열 수 있습니다. 새 악기를 설치한 뒤에는 메뉴에서 '플러그인 다시 검색'을 선택하세요.

MIDI 장치가 없으면 Jam은 화면 키보드를 엽니다. MIDI 입력 메뉴에서 '컴퓨터 키보드'를 선택하거나 ⌘K를 누르면, Separatit이 앞에 있는 동안 키보드로 연주할 수 있습니다.

| 키 | 동작 |
| --- | --- |
| A S D F G H J K L ; | 흰 건반 |
| W E T Y U O P | 검은 건반 |
| Z / X | 옥타브 내리기 / 올리기 |
| C / V | 벨로시티 낮추기 / 높이기 |
| Tab | 서스테인 |
| 1 / 2 | 피치 벤드 |
| 3–8 | 모듈레이션 |

'Jam 트랙'의 페이더와 음소거는 모니터링과 녹음 모두에 적용됩니다. 내 연주는 바로 출력으로 가고, 분리된 반주에는 모델 지연이 그대로 남습니다.

**녹음**: 윈도우 아래쪽 Jam 옆의 빨간 점을 클릭하거나 ⇧⌘R을 누릅니다. 분리가 꺼져 있으면 원본 음원을, 켜져 있으면 분리된 믹스를 녹음하며, Jam 연주도 같은 WAV에 섞입니다. 중지하면 저장 위치를 선택합니다(기본값은 데스크탑).

파일 이름에는 녹음을 시작한 날짜와 시간이 들어갑니다. 녹음 내내 음소거된 트랙이 있으면 그 이름도 영어로 들어갑니다(예: `2026-12-01 14-30-00 - No Vocals + Bass.wav`).

## Windows(베타)

Windows 버전은 Vulkan을 통해 **외장 GPU**에서 분리를 실행합니다. 외장 GPU가 없는 PC에서는 이 요구 사항을 안내하고 종료됩니다.

현재 베타 버전입니다. Vulkan 연산 경로는 Apple Silicon에서 MoltenVK로 검증했으며, Mac 버전과 같은 트랙을 출력합니다. Windows 빌드는 GPU가 없는 CI 환경에서 테스트를 통과했습니다. 실제 NVIDIA, AMD, Intel Arc GPU에서는 아직 더 테스트해야 합니다. 실행 방법, VB-CABLE 오디오 라우팅, 빌드 방법은 [windows/README.md](windows/README.md)를 참고하세요.

**개발자의 참여를 환영합니다.** 내 GPU에서의 테스트 결과, 수정 사항, Windows 관련 개선을 기다립니다. 먼저 [CONTRIBUTING.md](CONTRIBUTING.md)를 읽어 주세요.

## 소스에서 빌드하기

모델은 [Git LFS](https://git-lfs.com)로 저장되어 있습니다. 클론하기 전에 Git LFS를 설치하거나, 클론한 뒤 `git lfs pull`을 실행하세요.

**macOS**: Xcode Command Line Tools, CMake, Git LFS를 설치한 뒤 저장소 루트에서 다음을 실행합니다.

```sh
scripts/build.sh
open dist/Separatit.app
```

빌드할 때 모델이 앱에 포함되고 로컬에서 서명됩니다. 다른 인증서로 서명하려면 `STEM_MIXER_SIGN_IDENTITY`를 설정하세요. 배포용 서명과 공증 절차는 [docs/releasing.md](docs/releasing.md)에 있습니다.

**Windows**: [windows/README.md](windows/README.md#building)를 참고하세요.

## 저장소 구조

| 경로 | 내용 |
| --- | --- |
| `app/` | macOS 앱(SwiftUI, Core Audio) |
| `windows/` | Windows 앱(WPF, WASAPI), 네이티브 브리지, 스모크 테스트 |
| `engine/` | 스트리밍 분리 엔진(포함된 ggml 기반 C/C++), 플러그인 호스트, macOS 가상 오디오 드라이버 |
| `models/` | SubRoFormer S′ Balanced 모델(GGUF, Git LFS) |
| `scripts/` | macOS 빌드, 서명, 공증 |

엔진 설명은 [engine/README.md](engine/README.md)를 참고하세요.

## 기여하기

버그 보고, 아이디어, 풀 리퀘스트를 환영합니다. 먼저 [CONTRIBUTING.md](CONTRIBUTING.md)를 읽고 [행동 강령](CODE_OF_CONDUCT.md)을 지켜 주세요. 보안 문제는 [SECURITY.md](SECURITY.md)에 안내된 대로 비공개로 알려 주세요.

## 라이선스

Separatit은 [MIT 라이선스](LICENSE)로 배포됩니다. 함께 제공되는 서드파티 구성 요소와 그 라이선스는 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)에 있습니다.
