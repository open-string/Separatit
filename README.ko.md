<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>컴퓨터에서 재생 중인 모든 오디오를 보컬, 베이스, 드럼, 그 외 악기로 실시간 분리합니다.</strong></p>

<p align="center">
  <a href="#다운로드"><strong>다운로드</strong></a> ·
  <a href="https://openstring.fyi/assets/film/separatit-film-en.mp4?v=44s">데모 보기</a> ·
  <a href="#macos에서-사용하기" title="macOS 사용법">macOS</a> ·
  <a href="#windows베타" title="Windows 사용법">Windows</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit의 4트랙 믹서, 네 개의 오디오 파형, 내장 드럼 패드" width="100%">
  </picture>
</p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-CN.md">简体中文</a> ·
  <a href="README.zh-TW.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <strong>한국어</strong> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

Separatit은 시스템 전체 소리 또는 브라우저나 음악 플레이어 같은 앱 하나의 소리를 받아 네 개의 스테레오 트랙으로 실시간 분리합니다. 보컬을 줄이고 따라 부르거나, 베이스를 음소거하고 직접 연주할 수 있습니다. 오디오는 SubRoformer 기반의 [S′ Balanced 모델](#모델-및-인용)을 사용해 컴퓨터 안에서 처리합니다.

## 다운로드

| 플랫폼 | 다운로드 | 요구 사항 |
| --- | --- | --- |
| macOS | [공증된 DMG](https://openstring.fyi/download#mac) | Apple Silicon, macOS 14.1 이상 |
| Windows | [Windows 베타](https://openstring.fyi/download#windows) | Windows 11 x64와 최신 드라이버가 설치된 외장 GPU(NVIDIA, AMD Radeon 또는 Intel Arc) |

아래 macOS 사용법은 이 저장소의 0.2.0 빌드 16을 기준으로 합니다. [GitHub 릴리스](https://github.com/open-string/Seperatit/releases)

## 기능

- **모든 음원**: 시스템 전체 출력을 분리하거나, 실행 중인 앱 하나를 고를 수 있습니다.
- **네 개의 트랙**: 보컬, 베이스, 드럼, 그 외. 트랙마다 볼륨, 음소거, 레벨 미터(−48~0 dBFS)가 있습니다. 슬라이더를 두 번 클릭하면 100%로 돌아갑니다.
- Mac에서는 GPU 분리 지연을 세 단계로 설정할 수 있습니다. 저지연은 약 337 ms(M4 이상 권장), 표준은 약 417 ms, 기본 절전 모드는 약 577 ms입니다. 절전 모드는 GPU를 가장 적게 사용합니다. 실제 재생에는 출력 장치의 지연도 더해집니다.
- Mac의 경량 모드는 CPU에서 SCNet을 실행하며 분리 지연은 약 1157ms입니다.
- **Sing/Jam**에서 마이크로 노래하거나 MIDI, 컴퓨터 키보드, 화면의 드럼 패드로 연주할 수 있습니다. 기본 악기는 내장 신시사이저 드럼 키트입니다. Mac과 Windows 모두 VST3 및 VST2 악기를 지원하며 Mac에서는 Audio Unit도 사용할 수 있습니다.
- **다른 앱으로 보내기**: 믹스를 2트랙 가상 출력(macOS)이나 VB-CABLE(Windows)로 보내 OBS 등에서 사용할 수 있습니다.
- **8개 언어**: 영어, 중국어 간체, 중국어 번체, 일본어, 한국어, 스페인어, 프랑스어, 독일어를 지원하며, 라이트 모드와 다크 모드를 지원합니다.

## macOS에서 사용하기

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 윈도우: 네 개의 트랙, Sing/Jam 페이더, 출력 메뉴">
  </picture>
</p>

**macOS 14.1–14.3**에서는 Separatit을 처음 열 때 필요한 경우 함께 제공된 가상 오디오 드라이버를 설치하라는 안내가 표시됩니다. ‘나중에’를 선택하면 분리를 시작할 때 설치 프로그램이 열립니다. 설치 후 스위치를 켜면 시스템 기본 출력으로 재생되는 오디오를 분리합니다. 앱을 개별적으로 선택하려면 macOS 14.4 이상이 필요합니다.

1. 앱을 열면 선택한 모드의 분리 모델을 백그라운드에서 미리 불러옵니다. macOS 14.4 이상에서는 안내에 따라 시스템 오디오 녹음을 허용하세요. 음원은 기본적으로 ‘시스템 오디오’이며, 음원 메뉴에서 실행 중인 앱을 고를 수도 있습니다.
2. 윈도우 오른쪽 위의 Separatit 스위치를 켜고 오디오를 재생합니다.
3. 네 트랙을 조절합니다. 믹스는 선택한 출력 장치로 재생되며, 처음에는 macOS 기본 출력을 따릅니다.

분리를 중지하거나 앱을 종료하면 음원이 원래대로 재생됩니다.

**메뉴 막대**: 메뉴 막대 아이콘은 기본적으로 표시됩니다. 최소화하면 분리는 계속되고 윈도우와 Dock 아이콘이 숨겨집니다. 아이콘을 클릭하면 Separatit 스위치, 각 트랙의 볼륨이 있는 패널이 열리고, 여기에서 윈도우를 다시 열 수도 있습니다. 오른쪽 클릭하면 분리를 시작하거나 중지하고 앱을 종료할 수 있습니다. 윈도우를 닫아도 Separatit은 메뉴 막대에 남습니다. 아이콘 왼쪽 아래의 초록색 점은 분리 엔진이 실행 중임을 나타냅니다. '설정'(⌘,)에서 아이콘을 끄면 최소화할 때 Dock으로 들어갑니다.

**출력**　출력 메뉴에서 **Virtual Device**를 선택한 뒤 OBS나 DAW에서 같은 장치를 두 개의 모노 입력으로 설정하세요. 채널 1에는 반주와 MIDI 또는 컴퓨터 키보드로 연주한 악기 소리가 들어갑니다. 채널 2에는 Sing/Jam에서 선택한 마이크나 오디오 인터페이스 입력이 들어가며, 해당 입력을 끄면 무음이 됩니다. 이전 버전에서 만든 장치는 수신 앱에 `Separatit 2-Track`으로 표시될 수 있습니다. 드라이버가 필요하면 동봉된 설치 프로그램이 열립니다. 설치 시 관리자 승인이 필요하며 macOS 오디오 서비스가 다시 시작됩니다.

**마이크 모니터링**　**Sing/Jam**에서 마이크나 오디오 인터페이스 입력을 선택하세요. 헤드폰을 연결하고 **헤드폰 연결 완료**를 누르면 모니터링이 시작됩니다. 헤드폰이 감지되면 재생 출력이 자동으로 전환됩니다. 실제 입출력 장치로 마이크를 모니터링할 때는 음향 피드백 제거(AFC)가 하울링을 줄입니다.

**드럼 패드**　MIDI 장치가 없을 때 Sing/Jam을 켜거나 ⌘K를 누르면 연주용 키보드가 열립니다. 패드를 클릭하거나 `Q W E R T`로 세 종류의 탐과 두 종류의 심벌을, `A S D F G`로 킥, 스네어, 닫힌 하이햇, 열린 하이햇, 클랩을 연주하세요. `C`와 `V`로 벨로시티를 조절합니다.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="내장 신시사이저 드럼 키트의 패드 10개와 해당 키">
  </picture>
</p>

내장 드럼과 피아노는 바로 연주할 수 있습니다. 악기 목록을 열거나 이전에 선택한 외부 악기를 복원할 때 플러그인을 검색합니다. 새 악기를 설치한 뒤에는 ‘플러그인 다시 검색’을 선택하세요. ⌥⌘E를 누르면 선택한 플러그인의 편집기가 열립니다.

| 피아노 및 플러그인 단축키 | 동작 |
| --- | --- |
| A S D F G H J K L ; | 흰 건반 |
| W E T Y U O P | 검은 건반 |
| Z / X | 옥타브 내리기 / 올리기 |
| C / V | 벨로시티 낮추기 / 높이기 |
| Tab | 서스테인 |
| 1 / 2 | 피치 벤드 |
| 3–8 | 모듈레이션 |

'Sing/Jam'의 페이더와 음소거는 모니터링에 적용됩니다. 내 연주는 바로 출력으로 가고, 분리된 반주에는 모델 지연이 그대로 남습니다.

## Windows(베타)

이 저장소에서 빌드한 Windows 버전은 자동 모드에서 외장 Vulkan GPU가 있으면 S′ Balanced를, 없으면 CPU에서 SCNet을 실행합니다. **설정 → 분리 엔진 → SCNet (CPU)**에서 직접 선택할 수도 있습니다. CPU 분리에는 AVX2와 FMA를 지원하는 x64 프로세서가 필요합니다.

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
| `models/` | SubRoformer S′ Balanced 모델(GGUF, Git LFS) |
| `scripts/` | macOS 빌드, 서명, 공증 |

엔진 설명은 [engine/README.md](engine/README.md)를 참고하세요.

## 모델 및 인용

Separatit은 Sonicanvas가 SubRoformer를 바탕으로 만든 스트리밍 모델 S′ Balanced를 사용합니다. Mac과 Windows 앱에 같은 FP16 GGUF 가중치가 포함되어 있으며 기기에서 48 kHz 스테레오 오디오를 분리합니다. [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 공식 코드](https://github.com/ArchiMickey/SubRoformer) · [저자가 공개한 모델 가중치](https://huggingface.co/archimickey/SubRoformer) · [BibTeX](README.md#model-and-citation)

## 기여하기

버그 보고, 아이디어, 풀 리퀘스트를 환영합니다. 먼저 [CONTRIBUTING.md](CONTRIBUTING.md)를 읽고 [행동 강령](CODE_OF_CONDUCT.md)을 지켜 주세요. 보안 문제는 [SECURITY.md](SECURITY.md)에 안내된 대로 비공개로 알려 주세요.

[macOS CI](https://github.com/open-string/Seperatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Seperatit/actions/workflows/windows.yml)

## 라이선스

Separatit은 [MIT 라이선스](LICENSE)로 배포됩니다. 함께 제공되는 서드파티 구성 요소와 그 라이선스는 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)에 있습니다.
