<p align="center">
  <a href="../../LICENSE"><img src="https://img.shields.io/badge/License-MIT-2f7d50?labelColor=24342b" alt="MIT License"></a>
  <a href="https://discord.gg/mX5Mqqme9"><img src="https://img.shields.io/badge/Community-Discord-5865f2?labelColor=24342b&amp;logo=discord&amp;logoColor=white" alt="Openstring Discord"></a>
</p>

<h1 align="center">
  <picture><img src="../media/icon.png" width="72" height="72" alt=""></picture><br>
  Separatit
</h1>

<p align="center"><strong>보컬, 베이스, 드럼, 그 외 악기를 실시간으로 분리합니다. 100% 로컬 실행.</strong></p>

<p align="center">
  <a href="../../README.md">English</a> ·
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
  <a href="#macos">macOS</a> ·
  <a href="#windows베타">Windows</a> ·
  <a href="#소스에서-빌드하기">소스에서 빌드하기</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/readme-hero-dark.webp">
    <img src="../media/readme-hero-light.webp" alt="Separatit 실시간 4트랙 믹서와 내장 드럼 패드" width="100%">
  </picture>
</p>

Separatit은 컴퓨터에서 재생 중인 모든 오디오를 보컬, 베이스, 드럼, 그 외 네 개의 스테레오 스템으로 실시간 분리합니다. 보컬을 음소거해 따라 부르거나, 원하는 악기를 빼고 직접 연주하거나, 믹스를 OBS나 DAW로 보낼 수 있습니다.

[SubRoformer](https://arxiv.org/abs/2611.08130) 연구 모델을 기반으로 스트리밍 파인튜닝과 저수준 최적화(C++, Metal, Vulkan)를 더해, 학계의 음원 분리 기술을 빠르고 실용적인 오픈소스 데스크톱 도구로 구현했습니다. 모든 처리는 컴퓨터 내부에서 이루어지며 클라우드로 전송되지 않습니다([모델 및 인용](#모델-및-인용)).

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
      <td>Windows 10(1809+) 또는 11 x64, 외장 Vulkan GPU(NVIDIA, AMD Radeon, Intel Arc) 권장 또는 AVX2/FMA 지원 CPU</td>
    </tr>
  </tbody>
</table>

설치 파일과 릴리스 노트는 [GitHub Releases](https://github.com/open-string/Separatit/releases)에서도 확인할 수 있습니다.

아래 macOS 안내는 이 저장소의 버전 0.3.0(빌드 28)을 기준으로 합니다.

## 주요 기능

- **시스템 오디오**: 시스템 전체 출력을 분리합니다.
- **네 개의 스테레오 스템**: **보컬**, **베이스**, **드럼**, **그 외**별로 음량, 음소거, 레벨 미터(−48~0 dBFS)를 제공합니다(슬라이더 더블 클릭 시 100%로 복원).
- **로컬 GPU 및 CPU 엔진**: Apple Silicon(Metal)과 Windows 외장 GPU(Vulkan)에서 SubRoformer S′ v2를 실행하며, Windows에서는 CPU 전용 SCNet 폴백도 제공합니다.
- **Sing/Jam 및 WAV 녹음**: 마이크로 노래하거나 MIDI, 컴퓨터 키보드, 화면 드럼 패드로 연주할 수 있습니다. 내장 드럼·피아노, VST3/VST2(macOS는 Audio Unit 포함), 로컬 WAV 녹음을 지원합니다.
- **2트랙 가상 출력**: 동봉된 macOS HAL 드라이버나 Windows VB-CABLE을 통해 채널 1(반주 + MIDI/키보드)과 채널 2(마이크)를 OBS나 DAW로 보냅니다.
- **네이티브 데스크톱 경험**: 메뉴 막대 / 시스템 트레이 미니 믹서, 5단계 **둘러보기**, 라이트/다크 모드, 8개 언어를 지원합니다.

## 성능 벤치마크

각 구성에서 30초 분량의 오디오를 처리하는 데 걸린 시간을 측정했습니다. 실시간 계수(RTF)는 처리 시간을 오디오 길이로 나눈 값으로, 값이 낮을수록 빠릅니다.

| 구성 | 모델과 백엔드 | 30초 분량 처리 시간 | RTF ↓ | 실시간 대비 속도 |
| --- | --- | ---: | ---: | ---: |
| Power Saving | S′ v2 · Metal GPU | 3.22 s | 0.107 | 9.31× |
| Lightweight | SCNet · CPU | 5.72 s | 0.191 | 5.24× |
| Separatit Original Base | Original Base · Metal GPU | 7.82 s | 0.261 | 3.84× |
| 공식 PyTorch | Original Base · MPS GPU | 47.58 s | 1.586 | 0.63× |

## 빠른 시작

### macOS

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/mixer-dark.png">
    <img src="../media/mixer-light.png" width="420" alt="Separatit 믹서 창">
  </picture>
</p>

1. **Separatit**을 엽니다(선택된 모델이 백그라운드에서 미리 로드됩니다). macOS 14.4 이상에서는 시스템 오디오 녹음 권한을 허용하세요.
2. **Separatit** 스위치(`⌘↩`)를 켭니다.
3. 오디오를 재생해 각 트랙을 조절하거나 **Sing/Jam**을 켜세요. 분리를 중지하거나 앱을 종료하면 원래 소리로 돌아갑니다.

- **성능(`설정`, `⌘,`)**: **절전**(약 577 ms, 기본값, 최소 GPU 사용), **표준**(약 417 ms), **낮은 지연**(약 337 ms, M4 이상 권장). 출력 기기 지연이 별도로 더해집니다.
- **Sing/Jam 및 녹음**: MIDI 장치가 없으면 **음악 타이핑**(`⌘K`)이 내장 10패드 신스 드럼 키트(`Q W E R T` / `A S D F G`, `C`/`V` 벨로시티)로 열립니다. 마이크를 고르면 헤드폰 착용을 확인한 뒤 헤드폰으로 출력을 전환합니다. `⇧⌘R`(**연습 믹스 녹음**)로 WAV 저장이 가능합니다. 내 연주는 지연 없이 출력되고 분리된 반주에만 모델 지연이 적용됩니다.
- **메뉴 막대**: 창을 닫거나 최소화해도 메뉴 막대에서 분리가 계속됩니다(초록색 점 = 실행 중). 클릭하면 미니 믹서가 열리고, 오른쪽 클릭으로 시작/중지/종료할 수 있습니다. 설정에서 끄면 최소화 시 Dock으로 들어갑니다.
- **가상 출력**: 출력에서 **Virtual Device**(구버전: `Separatit 2-Track`)를 고르고, OBS나 DAW에서 모노 입력 2개로 받으세요. 드라이버가 필요하면 동봉 설치 프로그램이 열립니다(관리자 승인 및 macOS 오디오 서비스 재시작 필요).

<details>
<summary>단축키, 음악 타이핑, 플러그인, macOS 14.1–14.3 안내</summary>

- **단축키**: `⌘↩` 시작/중지 · `⌘1`–`⌘4` 각 스템 음소거 · `⌘5` Sing/Jam 음소거 · `⌘0` 믹스 재설정 · `⌘K` 음악 타이핑 · `⇧⌘R` 녹음 · `⌥⌘E` 플러그인 편집 · `⌘,` 설정 · **도움말 → 둘러보기**로 가이드 다시 보기.
- **플러그인**: 내장 드럼과 피아노는 바로 연주할 수 있습니다. 악기 목록을 열면 설치된 Audio Unit, VST3, VST2 플러그인을 검색하며(이전에 선택한 외부 악기는 자동 복원), 새로 설치한 뒤에는 **플러그인 다시 검색**을 누르세요.
- **macOS 14.1–14.3**: 이 버전에서는 첫 실행이나 분리 시작 시 동봉 가상 드라이버 설치를 안내해 시스템 기본 출력을 분리합니다.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../media/drum-pads-dark.png">
    <img src="../media/drum-pads-light.png" width="372" alt="내장 신스 드럼 키트 패드">
  </picture>
</p>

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

</details>

### Windows(베타)

1. `Separatit-Windows-x64-Setup.exe`를 설치하고 시작 메뉴에서 **Separatit**을 실행합니다(`F1`으로 둘러보기 다시 열기).
2. 시스템 오디오를 재생하고 **Separatit**(`Ctrl+Enter`)을 켭니다. Windows 10에서는 먼저 **출력 → 오디오 라우팅**에서 캡처 장치를 설정하세요.
3. 트랙을 조절하거나 **Sing/Jam**을 켜고 `Ctrl+Shift+R`로 WAV 녹음을 저장하세요.

- **분리 엔진**: **자동** 모드에서는 외장 Vulkan GPU로 SubRoformer S′ v2를 측정(80 / 160 / 240 ms 예산 중 선택)하고, 외장 GPU가 없으면 **SCNet (CPU)**(AVX2·FMA 지원 x64 CPU 필요)로 전환합니다. **설정 → 분리 엔진**에서 `GPU (Vulkan)` 또는 `SCNet (CPU)`를 직접 고를 수 있으며, 활성 장치는 음원 아래에 표시됩니다.
- **베타 현황**: Vulkan 경로는 Apple Silicon의 MoltenVK 환경에서 macOS와 동일한 출력을 검증했고 CI에서 CPU 스모크 테스트도 통과했으나, 실제 NVIDIA, AMD Radeon, Intel Arc 카드에서의 검증이 더 필요합니다. VB-CABLE 라우팅, GPU 벤치마크, 빌드 방법은 [windows/README.md](../../windows/README.md)를, 테스트 보고는 [CONTRIBUTING.md](../../CONTRIBUTING.md)를 참고하세요.

## 소스에서 빌드하기

두 개의 GGUF 모델(총 약 96 MB)은 [Git LFS](https://git-lfs.com)로 관리됩니다. 클론 전에 Git LFS를 설치하거나 클론 후 `git lfs pull`을 실행하세요.

**macOS**(Apple Silicon, Xcode Command Line Tools, CMake, Git LFS 필요):

```sh
scripts/build.sh
open dist/Separatit.app
```

S′ v2를 `dist/Separatit.app`에 포함해 로컬 서명합니다(`STEM_MIXER_SIGN_IDENTITY`로 서명 변경 가능, 배포 공증 절차는 [docs/releasing.md](../releasing.md) 참고).

**Windows**: [windows/README.md](../../windows/README.md#building)를 참고하세요.

## 저장소 구조

| 경로 | 내용 |
| --- | --- |
| `app/` | macOS 앱(SwiftUI, Core Audio) |
| `windows/` | Windows 앱(WPF, WASAPI), 네이티브 C++ 브리지, 스모크 테스트([안내](../../windows/README.md)) |
| `engine/` | 스트리밍 분리 엔진(내장 `ggml` 기반 C/C++), 플러그인 호스트, macOS 가상 오디오 드라이버([개요](../../engine/README.md)) |
| `models/` | SubRoformer S′ v2 및 SCNet 가중치(GGUF, Git LFS) |
| `scripts/` | macOS 빌드, 서명, 공증 스크립트 |

## 모델 및 인용

- **SubRoformer S′ Balanced**: [Sonicanvas](https://github.com/open-string/sonicanvas)가 스트리밍에 맞게 파인튜닝한 SubRoformer 모델. macOS와 Windows 모두 동일한 48 kHz FP16 GGUF 가중치를 사용합니다([sprime_v2_f16.gguf](../../models/sprime_v2_f16.gguf)).
- **SCNet(Windows CPU / 가벼운 분리)**: 순정 [SCNet](https://github.com/starrytong/SCNet)(80프레임 창, 32프레임 출력 스텝, 4프레임 룩어헤드)을 44.1 kHz와 48 kHz 경계에서 리샘플링합니다([scnet_plain_t80_f32.gguf](../../models/scnet_plain_t80_f32.gguf)).

[모델 출처 및 라이선스](../model-provenance.md)

Chunyat Wu, Chuang Ding, Paris Smaragdis, Qiuqiang Kong (2026). [*SubRoformer: Subband Time-Domain Representation for Music Source Separation*](https://arxiv.org/abs/2611.08130).

[SubRoformer 공식 코드](https://github.com/ArchiMickey/SubRoformer) · [저자 공개 가중치](https://huggingface.co/archimickey/SubRoformer)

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

SubRoformer를 연구하고 Separatit에서 사용하는 [SDR 평가 코드](../../engine/tools/subroformer_eval/scoring.py)를 공개해 주신 [@ArchiMickey](https://github.com/ArchiMickey) 님께 특별히 감사드립니다.

## 기여하기

버그 제보, GPU 테스트 결과, 번역, 풀 리퀘스트를 환영합니다. 먼저 [CONTRIBUTING.md](../../CONTRIBUTING.md)를 읽고 [행동 강령](../../CODE_OF_CONDUCT.md)을 지켜 주세요. 보안 이슈는 [SECURITY.md](../../SECURITY.md)에 따라 비공개로 제보해 주세요.

[macOS CI](https://github.com/open-string/Separatit/actions/workflows/macos.yml) · [Windows CI](https://github.com/open-string/Separatit/actions/workflows/windows.yml)

## 라이선스

앱 소스 코드는 [MIT 라이선스](../../LICENSE)로 배포됩니다. 포함된 서드파티 구성 요소와 라이선스는 [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md)에 정리되어 있습니다.
