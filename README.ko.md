<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="docs/media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>보컬, 베이스, 드럼, 그 외 악기를 실시간으로 분리합니다. 100% 로컬 실행.</strong></p>

<p align="center">
  <a href="README.md">English</a> ·
  <a href="README.zh-Hans.md">简体中文</a> ·
  <a href="README.zh-Hant.md">繁體中文</a> ·
  <a href="README.ja.md">日本語</a> ·
  <strong>한국어</strong> ·
  <a href="README.es.md">Español</a> ·
  <a href="README.fr.md">Français</a> ·
  <a href="README.de.md">Deutsch</a>
</p>

<p align="center">
  <a href="https://openstring.fyi/"><strong>다운로드</strong></a> ·
  <a href="https://lykno-test.stream/_openstring/downloads/Separatit-promo-EN-16x9-1080p.mp4">데모 보기</a> ·
  <a href="#macos에서-separatit-사용하기">macOS</a> ·
  <a href="#windows베타">Windows</a> ·
  <a href="#소스에서-빌드하기">소스에서 빌드하기</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/readme-hero-dark.webp">
    <img src="docs/media/readme-hero-light.webp" alt="Separatit 실시간 4트랙 믹서와 내장 드럼 패드" width="100%">
  </picture>
</p>

Separatit은 재생 중인 소리를 실시간으로 네 개의 스테레오 트랙으로 분리합니다. 보컬 볼륨을 낮춰 따라 부르거나 베이스를 음소거하고 직접 연주할 수 있습니다. 오디오는 컴퓨터에 머물며, 내장된 [SubRoformer 기반 S′ Balanced 모델](#모델-및-인용)이 분리를 수행합니다.

엔진은 [SubRoformer](https://arxiv.org/abs/2611.08130)의 스트리밍용 미세 조정과 C++, Metal, Vulkan 최적화를 결합합니다.

## 다운로드

<table>
  <thead>
    <tr>
      <th scope="col">플랫폼</th>
      <th scope="col">다운로드</th>
      <th scope="col">시스템 요구 사항</th>
    </tr>
  </thead>
  <tbody>
    <tr>
      <th scope="row">macOS<br><sub>공증된 DMG</sub></th>
      <td rowspan="2"><a href="https://openstring.fyi/">openstring.fyi에서 다운로드</a></td>
      <td>Apple Silicon, macOS 14.1 이상</td>
    </tr>
    <tr>
      <th scope="row">Windows(베타)<br><sub>Windows x64 설치 파일</sub></th>
      <td>Windows 10(1809 이상) 또는 Windows 11 x64. Vulkan을 지원하는 외장 GPU(NVIDIA, AMD Radeon, Intel Arc)를 권장하며, AVX2와 FMA를 지원하는 CPU로도 실행할 수 있습니다.</td>
    </tr>
  </tbody>
</table>

설치 파일과 릴리스 노트는 [GitHub Releases](https://github.com/open-string/Separatit/releases)에서도 확인할 수 있습니다.

아래 macOS 안내는 이 저장소의 버전 0.3.0(빌드 28)을 기준으로 합니다.

## 주요 기능

- **시스템 오디오.** 컴퓨터에서 재생되는 소리를 분리합니다.
- **네 개의 스테레오 스템**: **보컬**, **베이스**, **드럼**, **그 외**별로 음량, 음소거, 레벨 미터(−48~0 dBFS)를 제공합니다(슬라이더 더블 클릭 시 100%로 복원).
- **로컬 GPU 및 CPU 엔진**: Apple Silicon(Metal)과 Windows 외장 GPU(Vulkan)에서 SubRoformer S′ v2를 실행하며, CPU 전용 SCNet 폴백을 함께 제공합니다.
- Mac에서 **낮은 지연** 모드는 약 337 ms(M4 이상 권장), **표준**은 약 417 ms, **절전**은 약 577 ms의 지연을 추가합니다. 기본값인 절전 모드는 GPU 시간을 가장 적게 사용합니다. 출력 기기에 따른 지연이 추가됩니다.
- **Sing/Jam**에서는 마이크로 노래하거나 MIDI, 컴퓨터 키보드, 화면의 드럼 패드로 연주할 수 있습니다. 내장 신스 드럼 키트가 기본 악기입니다. 두 플랫폼 모두 VST3 및 VST2 악기를 지원하며, macOS는 Audio Units도 지원합니다.
- **다른 앱으로 보내기.** 2트랙 가상 출력(macOS) 또는 VB-CABLE(Windows)을 통해 믹스를 OBS 같은 앱으로 보낼 수 있습니다.
- **데스크톱 통합.** macOS 메뉴 막대나 Windows 시스템 트레이에서 미니 믹서를 사용할 수 있습니다. 5단계 **둘러보기**로 믹서 조작을 익힐 수 있습니다.
- **8개 언어.** 영어, 중국어 간체·번체, 일본어, 한국어, 스페인어, 프랑스어, 독일어와 라이트·다크 모드를 지원합니다.

## 성능 벤치마크

각 구성에서 30초 분량의 오디오를 처리하는 데 걸린 시간을 측정했습니다. 실시간 계수(RTF)는 처리 시간을 오디오 길이로 나눈 값으로, 값이 낮을수록 빠릅니다.

| 구성 | 모델과 백엔드 | 30초 분량 처리 시간 | RTF ↓ | 실시간 대비 속도 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 공식 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## macOS에서 Separatit 사용하기

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/mixer-dark.png">
    <img src="docs/media/mixer-light.png" width="420" alt="Separatit 믹서 창">
  </picture>
</p>

**macOS 14.1–14.3**에서는 가상 오디오 드라이버가 필요한 경우 앱을 처음 열 때 설치를 안내합니다. **나중에**를 선택하면 분리를 켤 때 설치 프로그램이 열립니다. 설치한 뒤 스위치를 켜면 시스템 기본 출력을 사용하는 앱의 소리를 분리할 수 있습니다.

1. Separatit을 열면 선택한 분리 모델이 백그라운드에서 로드됩니다. macOS 14.4 이상에서는 시스템 오디오 녹음 권한을 요청하면 허용하세요.
2. 창 오른쪽 상단의 **Separatit** 스위치를 켜고 오디오를 재생합니다.
3. 네 개의 트랙을 조절합니다. 믹스는 선택한 출력으로 재생되며, 처음에는 macOS의 기본 출력을 따릅니다.

분리를 중지하거나 앱을 종료하면 원래 소리가 정상적으로 재생됩니다.

**메뉴 막대.** 메뉴 막대 아이콘은 기본으로 켜져 있습니다. 최소화하면 창과 Dock 아이콘은 숨겨지지만 분리는 계속됩니다. 아이콘을 클릭하면 Separatit 스위치와 트랙 볼륨을 조절하거나 창을 다시 열 수 있습니다. 우클릭하면 시작, 중지 또는 종료할 수 있습니다. 창을 닫아도 Separatit은 메뉴 막대에 남습니다. 아이콘 왼쪽 하단의 초록색 점은 분리 엔진이 작동 중임을 나타냅니다. Dock으로 최소화하려면 설정(⌘,)에서 메뉴 막대 아이콘을 끄세요.

**출력.** 출력 메뉴에서 **Virtual Device**를 고른 뒤 OBS나 DAW에서 입력으로 선택하세요. 모노 입력 두 개를 사용합니다. 채널 1은 반주 믹스와 MIDI 또는 키보드 악기 소리를 전송합니다. 채널 2는 Sing/Jam에서 선택한 마이크 또는 오디오 인터페이스 입력을 전송하며, 입력을 끄면 소리가 나지 않습니다. 이전 설치에서는 수신 앱에 `Separatit 2-Track`으로 표시될 수 있습니다. 필요한 경우 내장 드라이버 설치 프로그램이 열리며, 관리자 승인을 받은 후 macOS 오디오 서비스를 다시 시작합니다.

**마이크.** **Sing/Jam**에서 마이크 또는 오디오 인터페이스 입력을 선택하세요. 헤드폰을 연결하고 **헤드폰 연결 완료**를 클릭하면 모니터링이 시작됩니다. Separatit은 감지된 헤드폰으로 재생을 전환하고 물리 장치로 모니터링할 때 음향 피드백 제거(AFC)를 적용합니다.

**드럼 패드.** 연결된 MIDI 장치가 없으면 Sing/Jam이 **음악 타이핑**을 엽니다. ⌘K로도 열 수 있습니다. 패드를 클릭하거나 `Q W E R T` 및 `A S D F G` 두 줄의 키로 연주합니다. 탐 세 개, 심벌 두 개, 킥, 스네어, 닫힌 하이햇과 열린 하이햇, 손뼉 소리를 연주할 수 있습니다. `C` 및 `V`로 벨로시티를 조절합니다.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/media/drum-pads-dark.png">
    <img src="docs/media/drum-pads-light.png" width="372" alt="내장 신스 드럼 키트 패드">
  </picture>
</p>

내장 드럼 키트와 피아노는 플러그인을 검색하지 않아도 사용할 수 있습니다. 악기 목록을 열면 설치된 플러그인을 검색하며, 이전에 선택한 외부 악기는 자동으로 찾습니다. 새 플러그인을 설치한 뒤 **플러그인 다시 검색**을 선택하세요. ⌥⌘E를 누르면 선택한 플러그인의 편집기가 열립니다.

| 피아노 / 플러그인 키(미국 배열 기준) | 동작 |
| --- | --- |
| `A S D F G H J K L ;` | 흰 건반 |
| `W E T Y U O P` | 검은 건반 |
| `Z` / `X` | 옥타브 내리기 / 올리기 |
| `C` / `V` | 벨로시티 낮추기 / 높이기 |
| `Tab` | 서스테인 |
| `1` / `2` | 피치 벤드 |
| `3`–`8` | 모듈레이션 |

키는 물리적 위치 기준으로 매핑되므로 다른 배열 키보드에서도 같은 위치의 키를 사용하세요.

Sing/Jam 페이더와 음소거는 실시간 모니터링을 조절합니다. 연주 소리는 출력으로 바로 전달되며, 분리된 반주에는 모델의 처리 지연이 남습니다.

**WAV 녹음.** 녹음 버튼을 클릭하거나 `⇧⌘R`을 눌러 믹스를 로컬에 녹음합니다. 녹음을 중지한 후 WAV 파일을 저장할 위치를 선택하세요.

**단축키**: `⌘↩` 시작/중지 · `⌘1`–`⌘4` 각 스템 음소거 · `⌘5` Sing/Jam 음소거 · `⌘0` 믹스 재설정 · `⌘K` 음악 타이핑 · `⇧⌘R` 녹음 · `⌥⌘E` 플러그인 편집 · `⌘,` 설정 · **도움말 → 둘러보기**로 가이드 다시 보기.

## Windows(베타)

1. `Separatit-Windows-x64-Setup.exe`를 설치하고 시작 메뉴에서 **Separatit**을 실행합니다(`F1`으로 둘러보기 다시 열기).
2. 오디오를 재생하고 **Separatit**을 켭니다(`Ctrl+Enter`). Windows 10에서는 먼저 **출력 → 오디오 라우팅**에서 캡처 장치를 설정하세요. [Windows 라우팅 가이드](windows/README.md#sending-to-another-app)를 참조하세요.
3. 네 개의 트랙을 조절하거나 **Sing/Jam**으로 연주합니다. 녹음 버튼 또는 `Ctrl+Shift+R`을 눌러 로컬 WAV 녹음을 시작하거나 중지합니다.

이 저장소의 빌드에서 자동 모드는 사용 가능한 Vulkan 외장 GPU에서 S′ Balanced의 성능을 측정해 단계별 처리 시간 한도를 80, 160, 240 ms 중 하나로 선택합니다. Vulkan 외장 GPU가 없으면 CPU에서 SCNet을 실행합니다. 외장 GPU를 지정하려면 **설정 → 분리 엔진 → GPU (Vulkan)**을, CPU를 사용하려면 **SCNet (CPU)**를 선택하세요. 믹서 작동 중에는 소스 아래에 사용 중인 장치가 표시됩니다. CPU 분리에는 AVX2와 FMA를 지원하는 x64 프로세서가 필요합니다. Windows 버전은 베타입니다. Apple Silicon에서 MoltenVK를 사용한 테스트에서 Vulkan 경로는 Mac 앱과 동일한 트랙을 생성했으며, Windows 빌드는 GPU가 없는 환경에서도 CI 테스트를 통과했습니다. NVIDIA, AMD 및 Intel Arc 실물 카드에서의 검증은 추가로 필요합니다. 실행 방법, VB-CABLE 오디오 라우팅 및 빌드 절차는 [Windows 가이드](windows/README.md)를 참조하세요.

**참여를 기다립니다.** GPU 테스트 보고서, 문제 수정, Windows를 위한 개선을 환영합니다. [기여 가이드](CONTRIBUTING.md)에서 시작하세요.

## 소스에서 빌드하기

모델은 [Git LFS](https://git-lfs.com)로 관리합니다. 클론하기 전에 설치하거나 클론한 뒤 `git lfs pull`을 실행하세요.

**macOS.** Xcode 명령줄 도구, CMake 및 Git LFS를 설치한 다음 저장소 루트에서 아래 명령을 실행하세요.

```sh
scripts/build.sh
open dist/Separatit.app
```

빌드는 모델을 앱에 포함하고 로컬에서 서명합니다. 다른 서명 ID를 사용하려면 `STEM_MIXER_SIGN_IDENTITY`를 설정하세요. 배포용 서명과 공증은 [릴리스 가이드](docs/releasing.md)에 설명되어 있습니다.

**Windows.** [Windows 빌드 가이드](windows/README.md#building)를 참조하세요.

## 저장소 구조

| 경로 | 내용 |
| --- | --- |
| `app/` | macOS 앱(SwiftUI, Core Audio) |
| `windows/` | Windows 앱(WPF, WASAPI), 네이티브 C++ 브리지, 스모크 테스트([안내](windows/README.md)) |
| `engine/` | 스트리밍 분리 엔진(내장 `ggml` 기반 C/C++), 플러그인 호스트, macOS 가상 오디오 드라이버([개요](engine/README.md)) |
| `models/` | SubRoformer S′ v2 및 SCNet 모델(GGUF, Git LFS) |
| `scripts/` | macOS 빌드, 서명 및 공증 |

## 모델 및 인용

Separatit은 Sonicanvas가 SubRoformer를 스트리밍용으로 조정한 S′ Balanced를 사용해 48 kHz 스테레오 오디오를 분리합니다. macOS와 Windows 빌드 모두 S′ v2 체크포인트를 포함합니다. [모델 파일, 출처 및 라이선스](docs/model-provenance.md) · [sprime_v2_f16.gguf](models/sprime_v2_f16.gguf)

Windows의 Lightweight CPU 모드는 기본 SCNet을 사용하며, 스트리밍 창은 80프레임이고 출력 스텝은 32프레임, 선행 참조는 4프레임입니다. 44.1 kHz 모델과 48 kHz 호스트 사이에서 리샘플링합니다. [SCNet](https://github.com/starrytong/SCNet) · [내장 SCNet 가중치](models/scnet_plain_t80_f32.gguf)

[모델 출처 및 라이선스](docs/model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 원본 코드](https://github.com/ArchiMickey/SubRoformer) · [저자가 공개한 체크포인트](https://huggingface.co/archimickey/SubRoformer)

<details>
<summary>BibTeX</summary>

```bibtex
@misc{wu2026subroformer,
  title = {SubRoformer: Subband Time-Domain Representation for Music Source Separation},
  author = {Wu, Chunyat and Ding, Chuang and Smaragdis, Paris and Kong, Qiuqiang},
  year = {2026},
  eprint = {2611.08130},
  archivePrefix = {arXiv},
  primaryClass = {eess.AS},
  url = {https://arxiv.org/abs/2611.08130}
}
```

</details>

## 기여하기

버그 제보, GPU 테스트 결과, 번역, 풀 리퀘스트를 환영합니다. 먼저 [CONTRIBUTING.md](CONTRIBUTING.md)를 읽고 [행동 강령](CODE_OF_CONDUCT.md)을 지켜 주세요. 보안 이슈는 [SECURITY.md](SECURITY.md)에 따라 비공개로 제보해 주세요.

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## 라이선스

Separatit 앱의 소스 코드는 [MIT 라이선스](LICENSE)로 공개됩니다. [서드파티 고지](THIRD_PARTY_NOTICES.md) 및 [모델 출처와 라이선스](docs/model-provenance.md)를 참조하세요.
