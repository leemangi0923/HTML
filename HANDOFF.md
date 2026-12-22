# 작업 인수인계

2026-12-22 한국 시간 · **3단계 제어판 기구 확인 · 시뮬레이터 v0.3.0 · Godot 4.8**

[개발 계획](DEVELOPMENT_PLAN.md) · [검토 근거와 실제 기존 화면](docs/godot-review.md) · [작업 지침](AGENTS.md)

## 1. 다음 작업의 출발점

전국기능경기대회 산업용로봇 1과제 전장설계·로봇 연동장치 조립을 연습하는 독립형 Godot 3D 게임이 목표다. 정밀 작업 모드가 우선이다. 배선 책상에서 1단계 단자대와 릴레이 장면을 사용하며, 실습실을 돌면서 준비·배치·운반을 연습한다. 실제 장비와 연결하지 않는다.

신규 [godot-simulator](godot-simulator/README.md)의 `project.godot`을 Godot 4.8 정식 일반판에서 열고 F5로 실행한다. 기본 진입점은 `workshop.tscn`이며 1A와 1C의 한 가닥 배선은 배선 책상에 있다. 1B 모델은 기존 단자 위치를 참고한 잠정 외형으로 렌더링했다. 1D의 데이터·저장 검사를 먼저 실행했고 다중 물리는 남아 있다. [계획 10절](DEVELOPMENT_PLAN.md#10-1단계-그래픽-품질-검증-장면)

- [모델 제작기](godot-simulator/tools/model_workbench.py)가 작업대, 철판·레일·덕트, TB와 릴레이 GLB를 생성한다. [bench.json](godot-simulator/data/bench.json)이 기존 TB 6열과 R1/R2의 평면 나사 좌표, 새로 잡은 깊이와 입구 위치를 제공한다.
- [작업대 스크립트](godot-simulator/scripts/workbench.gd)가 카메라·숫자·조임 표시와 실제 입력을 연결한다. [전선 상태](godot-simulator/scripts/wire_state.gd)와 [저장](godot-simulator/scripts/workspace_save.gd)은 화면 동작에서 분리했다. 이전 정상 저장은 `.bak`에 남긴다.
- [전선 표현](godot-simulator/scripts/cable_view.gd)은 판 위 제한된 경로를 재구성한다. Shift+드래그 중에 선을 들어 올리고 놓으면 판으로 내려온다. 이동과 짧은 정착 중에 갱신하며, 정지 상태의 매 프레임에 관 메시를 다시 만들지 않는다.

## 2. 확인한 기준과 이전 이력

- 경로는 `/workspace/HTML`, 저장소는 [leemangi0923/HTML](https://github.com/leemangi0923/HTML), 기존 웹은 [GitHub Pages](https://leemangi0923.github.io/HTML/)다.
- 3단계 착수 기준 커밋은 `6cca0b7fec976d5f44304b085c70c9c8beb3dc8e`다. 시작 시 로컬과 원격 `main`이 일치했다.
- 2단계 착수 기준 커밋은 `31318f5000e38949ab3b3176e5e543b5a4171098`다. 시작 시 로컬과 원격 `main`이 일치했다.
- 1단계 착수 기준 커밋은 `005cc077b7a87c06406dd7678989cbbfb3879659`다. 시작 시 로컬과 원격 `main`이 일치했다.
- 재검토 시작 당시 로컬 `work`와 원격 `main`은 모두 `892633e8ac9e1b88e1993e9273eca5acc0866685`였다. 미커밋 변경이 없었고 이 기준 커밋의 GitHub Actions `Simulator regression tests` 성공을 확인했다. 이는 웹 검사이며 신규 Godot의 CI 결과가 아니다.
- HTML/Electron은 `2.51.0`이다. 웹만 갱신할 때 버전이 유지되므로 기준 SHA도 비교한다. `godot-workshop/`은 `0.8.0`, Godot 4.6 이상, Compatibility, 1280×800, 물리 60Hz다. 이 값은 새 프로젝트의 학교 PC 목표와 별개다.
- `39a55d9` HMI 느슨한 철판 조립 → `a33664e` 앞면 링 → `2692ea9` 검사 재료 바닥·나무판 허용 → `062c88f` 제어기 인접 면 보완 → `266a6b0` 푸시 확인 → `892633e` 개발 계획과 갱신 지침 순이다.
- `908edcf`에서 제거한 대상은 브라우저용 3D 실행 코드다. Godot 중단 사유는 기록만으로 확인되지 않았다. [이전 2D 계획](docs/2d-update-plan.md)은 당시 이력이다. 전기기능사 영상은 조작 참고용이며 대상 과제와 자산은 산업용로봇에 맞춰 독자적으로 만든다.

## 3. 0단계에 남긴 비교 자료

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

## 5. 0단계 실행 결과와 한계

[재현 명령 전체](docs/godot-review.md#7-재현-방법)를 참고한다. Linux에서 원본 프로젝트를 임시 복사하고 XDG 사용자 데이터·캐시·설정을 분리했다.

| 검사 | 이번 결과 |
| --- | --- |
| `CHROMIUM_PATH=/usr/bin/chromium node scripts/review/task1-data.cjs` | Node 24.19.0, 로컬 HTML과 JSON 비교 완료. 예제의 회로 15/15·동작 11/11 통과, 위의 불러오기·채점 차이 재현 |
| `godot --headless --editor --path "$review/project" --import` | Godot 4.6.3 Linux에서 임시 복사본 가져오기 성공 |
| `godot --headless --path "$review/project" --fixed-fps 60 --script tests/파일명.gd` | `smoke`, `wiring`, `wire_physics`, `work_view` 4개 통과. `workshop-probe.gd`는 고정 FPS 옵션 없이 별도 실행해 저장·조임 표시·삼각형·물리 큐 결과를 기록했다. |
| `godot --path "$review/project" --audio-driver Dummy --script tests/capture_work_view.gd` | 독립 Xvfb, OpenGL Compatibility, Mesa llvmpipe에서 원본 검사 **실패**. 대기 전과 드래그 직전 최대 18.88mm 차이를 확인했다. 입력 직전과 복원 직후를 비교한 임시 진단본은 통과했다. 원본 테스트는 수정하지 않았다. |
| 정적 확인 | `node --check scripts/review/task1-data.cjs`, `git diff --cached --check` 통과. 버전·이력·코드 경로와 자료 출처, 문서의 로컬 링크·이미지 크기·원본 보존을 점검했다. |
| 미실행·미확인 | 참고 영상은 HTTP 403으로 시청 불가. 신규 Godot 장면·Windows 실행·학교 UHD 770 성능·공식 과제 기준은 미검증이다. 로컬 웹 전체 회귀 및 설치 빌드는 실행하지 않았다. |

## 6. 1단계 실행 결과와 후속 작업

- Blender 4.3.2에서 네 개 GLB를 생성하고 Godot 4.6.3 Linux에서 가져왔다. 새 앱의 저장 경로는 `Task1GodotSimulator/phase-one.json`이다. 검사에서는 XDG 경로를 분리하고 `--fresh`와 별도 슬롯을 사용했다.
- `godot --headless --path godot-simulator --script tests/phase_one.gd -- --fresh` 통과. 단자 선택, 삽입, 미조임 미도통, 조임 도통, 옆 단자 선택, 드래그와 취소 이력, 장착면 10도 회전, 같은 경로 복원, 정상본 백업, 잘못된 형식의 기존 파일 보존을 검사했다.
- Xvfb의 Mesa llvmpipe에서 `--headless`를 제외하고 실행해 1280×720 Compatibility 화면을 확인했다. [작업대](docs/images/godot-stage1-workbench.png) · [릴레이 확대](docs/images/godot-stage1-relay.png) · [정면](docs/images/godot-stage1-front.png). 캡처는 화면 품질 검사에 사용했다. 학교 PC의 UHD 770·Windows 성능은 후속 실측 대상이다.
- 첫 장면에서 시험 패널과 두 소켓 외형을 확인한 뒤 TB와 릴레이 실측 사진을 대조한다. 전선 규격, 덕트 충돌과 길이 제약, 다중 전선 부하를 준비한다. 부하 기준은 개발 계획 8절·10절을 사용한다.

## 7. 2단계 작업실과 카메라

- [workshop.tscn](godot-simulator/scenes/workshop.tscn)과 [작업실 제어](godot-simulator/scripts/workshop.gd)에 네 구역 전환, 정밀 카메라, 1인칭과 작업대 진입, 벽·가림판 숨김과 복구를 연결했다. [작업실 모형](godot-simulator/scripts/workshop_room.gd)에서 배치, 물체 충돌체, 지지 표면과 운반 재료를 정의한다.
- [운반](godot-simulator/scripts/workshop_carry.gd)은 표면 위 전체 발자국과 충돌 검사에 따라 배치하고 취소·직전 내려놓기를 복원한다. 전원 케이블과 컨베이어를 바닥·나무판·책상에 둘 수 있다. 재료의 위치는 실행 중에만 유지한다. [도면](godot-simulator/scripts/wiring_drawing.gd)은 확대와 드래그, 도통 상태 표시를 제공한다.
- Godot 4.6.3 Linux에서 프로젝트 가져오기와 기본 장면 시작을 확인했다. `tests/phase_two.gd`의 구역·카메라·도면·걷기와 충돌·앉기·배선 책상 접근·재료 표면과 취소 검사, `tests/phase_one.gd`의 한 가닥 배선·저장 회귀 검사를 실행했다. 재현 명령은 [프로젝트 README](godot-simulator/README.md)에 있다.
- Compatibility의 1280×720 실제 화면을 Xvfb와 Mesa llvmpipe에서 검토했다. [전체](docs/images/godot-stage2-overview.png) · [1인칭](docs/images/godot-stage2-walk.png) · [도면](docs/images/godot-stage2-drawing.png) · [나무판 배치](docs/images/godot-stage2-floor.png)
- 학교 실측을 바탕으로 책상·프로파일·기구 외형을 대조하고, 모델과 실제 설치 치수를 문서화한다. 3단계 기구 검증과 별개로 1단계에서 남은 전선 부하 및 UHD 770 확인을 계속 추적한다.

## 8. 3단계 제어판 기구 확인

- `B`로 기존 작업실에서 기구 검증 보기로 들어간다. 760×600mm 제어판 위 기구 19개·11종 GLB를 구성한다. 단자 360개는 구 Godot 345개와 현행 웹 서보 15개의 합계다. [입력과 데이터](godot-simulator/README.md)
- [카탈로그 생성](godot-simulator/tools/prepare_device_catalog.py)은 구 레이아웃과 웹의 서보 단자 정의를 읽는다. [Blender 제작기](godot-simulator/tools/model_catalog.py)와 [기구 보기](godot-simulator/scripts/device_inspection.gd)가 같은 [mm 데이터](godot-simulator/data/device_catalog.json)로 형상과 단자 메타데이터를 만든다. 실측 미확인 깊이·높이와 외형 출처를 보존한다.
- `prepare_device_catalog.py`를 다시 실행해 출력이 일치하는 것을 확인했다. 원본 345개 단자의 ID·좌표·표기를 대조했다. `godot --headless --path godot-simulator --fixed-fps 60 --script tests/phase_three.gd -- --fresh`에서 상단 광선으로 360개 단자를 확인하고, 회전 전후 11개 대표 단자를 클릭했다. 기울인 장착면의 공구 축 및 전선 입구와, 레버형 서보 단자에서 입구와 누르는 위치가 구별되는지도 확인했다. `phase_two.gd`·`phase_one.gd` 회귀 검사도 통과했다.
- Godot 4.6.3 Linux Compatibility의 Mesa llvmpipe에서 1280×720 [제어판](docs/images/godot-stage3-panel.png)·[PLC](docs/images/godot-stage3-plc.png)·[서보](docs/images/godot-stage3-servo.png)·[릴레이](docs/images/godot-stage3-relay.png)를 촬영했다. 새 GLB 12개는 약 8.6MiB다. 덕트 분할 수를 줄여 판과 레일·덕트의 원본 삼각형이 111,084개에서 36,780개가 됐다. 학교 PC 프레임 시간은 미측정이다.
- 남은 확인은 실물 명판·단자표와 대조, 기구 높이·입구 실측, HMI·로봇 제어기 상세화, 4단계 조립 규칙 육안 확인이다. 설치·분해·다중 배선의 장기 상태는 기존 단계 계획을 따른다.

## 9. Godot 4.8 전환

- 착수 기준은 `b218a766800922417654dde4871f24c47c048ea6`이다. 사용자의 4.8 에디터에 맞춰 신규 프로젝트 기능 버전을 4.8로 올리고, 4.8 에디터가 갱신한 GLB 가져오기 설정 16개를 반영했다. 같은 모델 및 저장 경로와 Compatibility 렌더러를 사용한다.
- 공식 `4.8.stable.official.6b1d9928d` Linux 일반판의 배포 체크섬을 확인했다. 깨끗한 프로젝트 복사본에서 `--headless --editor --import`, `--quit-after 18 -- --fresh` 및 1~3단계 회귀 검사가 통과했다. [실행 명령](godot-simulator/README.md#개발과-확인)
- 4.6.3에서 생성한 시험용 배선 저장 파일로 4.8 기본 장면을 열었다. 이어진 단자의 도통과 이전 전선 모양을 읽었고, 읽기 후 파일 내용이 일치했다. 검사에는 격리한 사용자 폴더를 사용했다.
- Xvfb와 Mesa llvmpipe의 1280×720 Compatibility에서 제어판 전체 및 PLC·서보·릴레이 확대 화면을 비교했다. 화면을 띄운 3단계 검사도 통과했다. Godot 4.8 설치본은 이 클라우드의 `/workspace/scratch/godot48-upgrade/bin/`에 두었다. 기본 `godot` 명령의 버전을 먼저 확인한다.
- 기존 작업실과 웹 프로젝트의 엔진 설정 및 파일은 기준 커밋과 동일하다. Windows·학교 PC의 실기 성능은 후속 검증 대상이다.

매 개발 작업마다 **DEVELOPMENT_PLAN.md와 HANDOFF.md를 함께 갱신**한다. 기존 HTML과 `godot-workshop/`, 사용자 자산은 보존한다. Windows 설치 빌드·태그·Releases·앱 자동 업데이트는 사용자가 명시적으로 요청할 때만 실행한다.
