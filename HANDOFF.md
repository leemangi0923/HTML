# 작업 인수인계

2026-12-22 한국 시간 · **0단계 핵심 검토 완료, 1단계 제작 준비**

[개발 계획](DEVELOPMENT_PLAN.md) · [검토 근거와 실제 기존 화면](docs/godot-review.md) · [작업 지침](AGENTS.md)

## 1. 다음 작업의 출발점

전국기능경기대회 산업용로봇 1과제 전장설계·로봇 연동장치 조립을 연습하는 독립형 Godot 3D 게임이 목표다. 정밀 작업 모드가 우선이다. 첫 장면은 **책상·철판·TB·릴레이 소켓과 본체·짧은 덕트·전선·드라이버·실내광**으로 제한한다. 실제 장비와 연결하지 않는다.

`godot-simulator/`는 아직 없다. 이번 작업은 설계 재검토·진단·문서 개선까지다. 기존 웹과 Godot의 재현 문제는 원본에 패치하지 않았다. 다음 개발에서는 [계획 10절](DEVELOPMENT_PLAN.md#10-1단계-그래픽-품질-검증-장면)의 1A부터 시작한다. 기존 구현을 통째로 복사하거나 여러 종류의 기구부터 양산하지 않는다.

## 2. 확인한 기준과 이전 이력

- 경로는 `/workspace/HTML`, 저장소는 [leemangi0923/HTML](https://github.com/leemangi0923/HTML), 기존 웹은 [GitHub Pages](https://leemangi0923.github.io/HTML/)다.
- 재검토 시작 당시 로컬 `work`와 원격 `main`은 모두 `892633e8ac9e1b88e1993e9273eca5acc0866685`였다. 미커밋 변경이 없었고 이 기준 커밋의 GitHub Actions `Simulator regression tests` 성공을 확인했다. 이는 웹 검사이며 신규 Godot의 CI 결과가 아니다.
- HTML/Electron은 `2.51.0`이다. 웹만 갱신할 때 버전이 유지되므로 기준 SHA도 비교한다. `godot-workshop/`은 `0.8.0`, Godot 4.6 이상, Compatibility, 1280×800, 물리 60Hz다. 이 값은 새 프로젝트의 학교 PC 목표와 별개다.
- `39a55d9` HMI 느슨한 철판 조립 → `a33664e` 앞면 링 → `2692ea9` 검사 재료 바닥·나무판 허용 → `062c88f` 제어기 인접 면 보완 → `266a6b0` 푸시 확인 → `892633e` 개발 계획과 갱신 지침 순이다.
- `908edcf`에서 제거한 대상은 브라우저용 3D 실행 코드다. Godot 중단 사유는 기록만으로 확인되지 않았다. [이전 2D 계획](docs/2d-update-plan.md)은 당시 이력이다. 전기기능사 영상은 조작 참고용이며 대상 과제와 자산은 산업용로봇에 맞춰 독자적으로 만든다.

## 3. 이번 변경

| 경로 | 내용 |
| --- | --- |
| [DEVELOPMENT_PLAN.md](DEVELOPMENT_PLAN.md), [HANDOFF.md](HANDOFF.md) | 기존 인수인계의 14개 절을 다시 대조하고 기구·전선·검사·저장 경계, 단계별 완료 조건과 필요한 자료를 갱신했다. |
| [docs/godot-review.md](docs/godot-review.md) | 코드 근거, 재사용 조건, 재현한 결함, 그래픽·물리 설계, UHD 770 측정 절차와 재현 명령을 기록했다. |
| [상단 확대](docs/images/godot-080-relay-top.png), [사선 확대](docs/images/godot-080-relay-oblique.png) | 구 Godot 0.8.0의 실제 렌더다. 사선은 임시 카메라를 사용했다. 신규 게임의 완성 화면이 아니다. |
| [scripts/review/task1-data.cjs](scripts/review/task1-data.cjs), [scripts/review/workshop-probe.gd](scripts/review/workshop-probe.gd) | 현재 HTML 완성 예제와 구 Godot 배치 비교, 형식 오류 시 파일 보존·표시 위치·메시·물리 큐를 진단한다. 원본 자산을 생성하거나 수정하지 않는다. |
| [README.md](README.md), [docs/assembly-sequence.md](docs/assembly-sequence.md) | 앞면 고정 링, 별도 재료와 선조립, PLC 준비 수량, 직접 운반을 현행 웹 기준으로 정정했다. |

## 4. 이어받을 때 놓치면 안 되는 결과

1. **데이터** — 웹 완성 예제의 뒷면과 리드선까지 400개 연결점 중 345개가 구 Godot과 ID·판 위 좌표가 일치했다. 연습용 12개는 별도다. 서보 15개·조작판 31개·외부선 9개를 보완한다. 122가닥 중 25가닥은 구 데이터에 없는 단자를 쓴다. 외부선 포함 66곳이 두 가닥을 쓴다. 영구 ID와 표시 번호를 분리한다.
2. **화면과 조작** — 구 작업보기의 상단 직교·확대·이동·몸 가림 분리는 유용하다. 평면 그림과 실제 나사가 사선에서 중복되고, R1.13 조임 표시가 R2.14를 가린다. GLB 장착면과 소켓·전선 입구·공구축·선택 영역을 함께 검증한다.
3. **물리** — 길이·굽힘·휴면·중간 잡기는 유지할 후보이다. 높이 맵 하나로 덕트·측면은 표현할 수 없다. 60틱에 깨어 있는 선 4개는 각 60회, 8개는 30회, 129개는 1~2회만 진행됐다. 대기 시간 보존과 정지선 메시 재사용을 별도로 검증한다.
4. **저장** — 구 `WorkshopWiring._ready()`는 불러오기 실패 뒤에도 파일을 쓴다. 미지원 schema 999가 빈 schema 2로 바뀌었다. **기존 저장을 열어 실험하지 않는다.** 별도 임시 사용자 경로를 사용한다. 새 구현은 실패 시 자동 저장과 종료 저장을 모두 차단하고 정상본을 보존한다.
5. **회로·채점** — 기존 Godot의 도통 추적은 전기 동작 검사가 아니다. 웹의 HMI 단자 직접 연결 한도 1개와 불러오기 승인 2개가 다르다. 완성 예제는 미고정 상태에서도 자기확인 1-4 한 항목으로 28점에서 30점이 됐다. 자동 확인과 자기확인을 구분하고 대회 채점은 공식 자료와 대조한 항목에만 적용한다.

### 보존할 웹 작업 흐름

- [HMI 조립](docs/operator-assembly.md)은 본체·HMI → 앞면 은색 링 10개 → 비상정지 빨간 캡 → 상판 지지대 순이다. 분해는 캡부터 시작하며 앞면 링을 빼면 검은 테두리가 다시 보인다.
- [작업 구역](docs/workspace-grid.md)은 준비·바닥 제작·책상 배선과 검사·로봇 옆면 고정으로 이어진다. PLC와 위치 결정 카드는 한 묶음이다. 전원 케이블과 컨베이어는 책상·바닥·나무판 위에 둘 수 있다. 제어판은 검사할 때 책상에 둔다.
- 운반 시 외부선만 분리하면 검사 기록을 보존한다. 실제 내부 회로 변경이나 잘못된 재연결은 재검사한다. 네 클램프를 하나씩 설치한다. [제어기 옆면](docs/controller-side-surface.md)의 포트 외형과 실제 신호 정의는 구분한다.

## 5. 실행 결과와 한계

[재현 명령 전체](docs/godot-review.md#7-재현-방법)를 참고한다. Linux에서 원본 프로젝트를 임시 복사하고 XDG 사용자 데이터·캐시·설정을 분리했다.

| 검사 | 이번 결과 |
| --- | --- |
| `CHROMIUM_PATH=/usr/bin/chromium node scripts/review/task1-data.cjs` | Node 24.19.0, 로컬 HTML과 JSON 비교 완료. 예제의 회로 15/15·동작 11/11 통과, 위의 불러오기·채점 차이 재현 |
| `godot --headless --editor --path "$review/project" --import` | Godot 4.6.3 Linux에서 임시 복사본 가져오기 성공 |
| `godot --headless --path "$review/project" --fixed-fps 60 --script tests/파일명.gd` | `smoke`, `wiring`, `wire_physics`, `work_view` 4개 통과. `workshop-probe.gd`는 고정 FPS 옵션 없이 별도 실행해 저장·조임 표시·삼각형·물리 큐 결과를 기록했다. |
| `godot --path "$review/project" --audio-driver Dummy --script tests/capture_work_view.gd` | 독립 Xvfb, OpenGL Compatibility, Mesa llvmpipe에서 원본 검사 **실패**. 대기 전과 드래그 직전 최대 18.88mm 차이를 확인했다. 입력 직전과 복원 직후를 비교한 임시 진단본은 통과했다. 원본 테스트는 수정하지 않았다. |
| 정적 확인 | `node --check scripts/review/task1-data.cjs`, `git diff --cached --check` 통과. 버전·이력·코드 경로와 자료 출처, 문서의 로컬 링크·이미지 크기·원본 보존을 점검했다. |
| 미실행·미확인 | 참고 영상은 HTTP 403으로 시청 불가. 신규 Godot 장면·Windows 실행·학교 UHD 770 성능·공식 과제 기준은 미검증이다. 로컬 웹 전체 회귀 및 설치 빌드는 실행하지 않았다. |

## 6. 다음 개발 순서

1. [AGENTS.md](AGENTS.md), 개발 계획과 이 문서를 읽고 현재 checkout·원격·버전·미커밋 상태를 다시 확인한다. 구 `scripts/export-workbench.cjs`와 `scripts/prepare-godot-assets.cjs`는 각각 기존 참조·게임 자산에 쓰므로 새 데이터 추출에 그대로 실행하지 않는다.
2. [자료 목록](DEVELOPMENT_PLAN.md#11-추가로-필요한-자료)의 TB와 14핀 소켓·릴레이 사진 및 실측을 먼저 확인한다. 없으면 카메라와 배치 점검만 임시 규격으로 진행하고 실물 품질로 승인하지 않는다.
3. 별도 프로젝트에서 1A~1C를 구현한다. 판과 단자 좌표 → 사선에서 보이는 실물 구조 → 한 가닥 삽입·조임·경로·취소·복원 순으로 검증한다. 조건이 바뀔 때 같은 카메라 위치에서 실제 Godot 화면을 남긴다.
4. 1D~1E에서 여러 선의 시간·충돌·복원, Windows 학교 PC 720p를 확인한다. 실측이 없으면 그 사실과 남은 검증 절차를 기록한다.

매 개발 작업마다 **DEVELOPMENT_PLAN.md와 HANDOFF.md를 함께 갱신**한다. 기존 HTML과 `godot-workshop/`, 사용자 자산은 보존한다. Windows 설치 빌드·태그·Releases·앱 자동 업데이트는 사용자가 명시적으로 요청할 때만 실행한다.
