# 작업 인수인계

2026-12-28 한국 시간 · **Sculta 제어판 실습 자산 · 시뮬레이터 v0.3.0 · Godot 4.8**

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

## 10. 3단계 로봇 제어기 외형 보완

- 착수 시 로컬 `work`와 원격 `main`은 `c016d12`로 일치했다. [실물 3D 재현용 기구 목록](docs/godot-hardware-reference.md)을 현행 웹의 준비·조립·검사 자료, 기존 사진 반영 기록, Godot의 11종 19개 카탈로그와 대조했다.
- 제공 사진 다섯 장을 기준으로 [Blender 제작기](godot-simulator/tools/model_controller.py)가 `assets/robot_controller.glb`를 생성한다. 앞·뒤의 은색 타공 질감, 하부 손잡이 구멍, 열린 검은 상부 프레임과 안쪽 케이블, 오른쪽 녹색 단자대·금속 보호판·포트를 모델링했다. GLB는 약 1.4MB, 17,445 삼각형이다.
- [작업실](godot-simulator/scripts/workshop_room.gd)은 모델을 두 받침 프로파일 위에 배치하고 외함과 상부 프레임의 충돌체를 연결한다. `9` 장착 옆면에서 `G`로 가림판을 숨기고 우클릭으로 회전한다.
- Blender 4.3.2에서 GLB를 생성했다. 전달용 소스 ZIP을 새 폴더에 풀어 Godot 4.8 가져오기와 `tests/phase_two.gd -- --fresh` 통과를 확인했다. Xvfb·Mesa llvmpipe·Compatibility의 실제 1280×720 화면에서 정면, 오른쪽 작업 면, 상부·뒷면, 작업실 장착 상태를 대조했다. [오른쪽 사선](docs/images/godot-controller-service.png)
- 몸체 치수와 단자·커넥터 배열은 사진 비율에 따른 모델링 값이다. 실물 명판·외함 실측과 단자표가 확보되면 대조한다. 다음 외형 작업은 HMI와 조작판이다. 학교 PC 성능은 후속 실측 항목이다.

## 11. 3단계 HMI 조작판 외형 보완

- 기준 커밋 `c016d12`에 놓인 제어기 작업을 이어갔다. [Blender 제작기](godot-simulator/tools/model_operator_panel.py)는 웹의 375×270mm 철판 좌표와 사진 반영 기록을 바탕으로 `assets/operator_panel.glb`를 만든다. 앞 베젤, 뒷면 통풍 슬롯과 배터리 덮개·CF카드 홈, 하단 포트와 단자 홈을 표현했다.
- 조작판은 `Sheet`, `TouchPanel`, 기구 본체와 앞면 링 각각 10개, `EmergencyCap`, 견출지로 나뉜다. 지지대는 [작업실](godot-simulator/scripts/workshop_room.gd)에 별도 배치했다. GLB는 약 2.6MB, 56,079 삼각형이다.
- Blender 4.3.2 생성, Godot 4.8 가져오기 및 `tests/phase_two.gd -- --fresh` 통과. 임시 검사에서 작업실 장착 상태와 제어기 존재, 11개 개구부 관통, 판의 실체, 링 각각의 앞면 배치와 비상정지 캡 분리를 확인했다. Xvfb·Mesa llvmpipe에서 장착 상태, 앞·뒷면, 링 표시 전후와 빈 철판을 1280×720으로 확인했다. [작업실 장착](docs/images/godot-operator-panel-front.png) · [뒷면](docs/images/godot-operator-panel-rear.png)
- 화면이 꺼진 외형 모델이다. 치수 확인이 필요한 본체 깊이·접점 외형은 잠정값이다. 4단계에서 체결·분해 조작을 연결하고, 배선 검증은 단자 데이터와 대조한다. 다음 외형 작업은 컨베이어와 모터·센서다.

## 12. 3단계 컨베이어와 센서 외형 보완

- 기준 커밋 `c016d12`에서 제어기와 HMI가 남아 있는 작업 폴더를 이어갔다. [Blender 제작기](godot-simulator/tools/model_conveyor.py)는 기존 웹의 500×50mm 벨트와 S1·S2 간격 180mm를 사용한다. 녹색 연속 벨트, 양쪽 롤러, 은색 홈 프레임과 받침, 감속 모터, 벨트 쪽 렌즈가 있는 브래킷 센서와 케이블을 별도 메시로 구성했다. GLB는 약 0.93MB, 19,989 삼각형이다.
- [작업실](godot-simulator/scripts/workshop_room.gd)에 장착하고 기존 운반을 연결했다. 운반 영역은 모터·센서·롤러축·케이블까지 덮는 528×81×172mm다. 실제 모터 형번과 센서 깊이·높이는 실물 확인 항목이다. 가상 운전 및 검사 회로는 6단계에서 연결한다.
- `tests/phase_two.gd`에 컨베이어의 바닥·책상 배치와 전원 케이블의 나무판 배치를 포함했다. Godot 4.8에서 기존 나무판 경계·겹침·되돌리기와 새 배치 검사를 통과했다. 임시 검사에서 벨트 길이·센서 간격·시각 메시의 운반 영역 포함을 확인했다. Compatibility·Mesa llvmpipe 1280×720으로 나무판에 내려놓은 상태를 촬영했다. [컨베이어 실제 화면](docs/images/godot-conveyor-on-board.png)
- 다음은 제어판 외형의 실물 대조다. 기존 11종 모델과 360개 단자 ID를 기준으로 형번·장착 치수·덮개와 단자 깊이를 한 종류씩 확인한다.

## 13. 3단계 제어판 기구 네 종류 외형 보완

- 기준 커밋 `c016d12`에서 제어기·HMI·컨베이어 작업을 유지한 상태로 [사진 반영 기록](docs/photo-hardware.md)을 대조했다. [Blender 제작기](godot-simulator/tools/model_catalog.py)에서 BK63H 차단기의 두 스위치와 연동 손잡이·성형 홈, SPB-120-24의 열린 투명 덮개·표시·측면 통풍구를 보완했다. LS XGB의 OPEN 덮개·상태 표시·단자 덮개, L7S의 표시부·금속 커넥터·방열부도 갱신했다.
- 네 기구의 GLB만 다시 생성했다. 명판을 모델에 넣고 중복되는 3D 인스턴스 글자를 제거했다. 제어판 기구 보기 조명은 흰색 케이스와 판의 밝기를 줄였다. 원본 단자 데이터, 제어판 배치, 공구 축과 전선 방향을 사용한다.
- 전달용 소스 ZIP을 새 폴더에 풀어 Godot 4.8로 가져오고 `tests/phase_three.gd`와 `tests/phase_two.gd`를 실행했다. 19개 배치·360개 단자 선택·판 회전·공구 축·기존 배선 보존이 통과했다. 새 검사에서 네 기구 74개 단자의 정면 접근을 메시가 가리지 않는 것을 확인했다. Xvfb·Mesa llvmpipe의 실제 렌더에서 변경 전후를 같은 카메라로 촬영했다. [기구 네 종류 확대](docs/images/godot-panel-hardware.png)
- 기구 깊이와 사진의 세부 형번은 실물 대조가 남아 있다. PLC 사진의 DR32H 외형에 대응하는 공식 단자표는 확인이 필요하다. 4단계는 HMI 앞면 선조립부터 개발한다.

## 14. 4단계 HMI 조작판 선조립

- 기준 커밋 `c016d12`와 누적 작업 폴더를 이어갔다. [조립 코드](godot-simulator/scripts/operator_assembly.gd)는 기존 조작판 메시를 재사용하고 375×270mm 철판 로컬 좌표로 11개 개구부를 선택한다. 재료함에는 HMI 1개, 기구 본체 10개, 은색 링 10개와 비상정지 캡 1개가 있다. 선택한 기구의 장착 자리와 남은 수량을 표시한다.
- `H` 조립, `T` 앞·뒷면, `F` 지지대 부착·분리, `X` 분해, `Z` 되돌리기, `H` 또는 `Esc` 상판 복귀를 지원한다. 미완성판 부착, 뒷면 작업, 잘못된 본체나 순서의 체결을 차단한다. 앞면 링을 분리하면 본체에 남은 검은 테두리가 보인다. 완성판을 지지대에 부착한 뒤에도 다시 떼어 분해할 수 있다.
- 전달용 ZIP을 새 폴더에 풀어 Godot 4.8 가져오기와 `phase_two.gd`, `phase_three.gd`, [조립 검사](godot-simulator/tests/phase_four_operator.gd)를 통과했다. 조립 검사는 실제 버튼과 투영된 구멍을 클릭해 재고·앞뒷면·순서·부착·분리·되돌리기·화면 재진입을 확인한다. Compatibility·Mesa llvmpipe의 실제 1280×720 화면에서도 조립 검사를 통과했다. [지지대에 부착한 조작판](docs/images/godot-operator-assembly-mounted.png)
- 당시 조립 상태는 실행 중에 유지됐다. 아래 작업에서 제어판 제작과 장착, 검사, 영구 저장을 연결했다.

## 15. 제어판 가공·조립·동작 검사

- `P`는 바닥 나무판의 철판에서 덕트 표시·양면테이프·덕트/레일·드릴·M4 체결을 진행한다. 책상에 옮겨 기구와 20개 스토퍼를 설치하고 퓨즈 4개·릴레이 6개·타이머 3개 및 덕트 덮개 6개를 조작한다. 가공 구멍과 소켓 부품을 상태에 맞게 표시한다. 검사 후 외부선을 뺀 제어판은 옆면에서 네 클램프로 각각 고정한다. [조립 상태 코드](godot-simulator/scripts/panel_work.gd)
- `I`는 바닥의 5구 멀티탭, 접속한 포트와 전원 케이블, HMI 버튼과 램프, 부저, 벨트와 40mm 빨간 팩의 움직임을 연결한다. 예제 내부선 122가닥과 외부선 9가닥은 현행 웹 v2.51.0에서 가져왔다. 단자 목록과 제어판 클릭으로 연결하며 덕트 중심을 따라 자동 경로를 표시한다. [회로 자료](godot-simulator/data/test_circuit.json) · [검사 코드](godot-simulator/scripts/equipment_check.gd)
- `F6`·`F7`의 `user://equipment-work-v1.json`은 HMI·철판·조립 부품·배선·타이머 설정·검사 기록·컨베이어와 전원 위치를 저장한다. 불러올 때 가상 차단기는 꺼진 상태에서 시작한다. 파일 검사, 직전 정상본 백업, 기존 배선 실습 슬롯 분리를 적용했다. [실행 방법](godot-simulator/README.md)
- 소스 ZIP을 새 경로에 풀어 Godot 4.8 가져오기와 `phase_two.gd`, `phase_four_operator.gd`, `equipment_work.gd`를 통과했다. 통합 검사는 실제 클릭으로 선택한 단자·HMI·클램프, 참조 회로의 동작, 외부선만 분리한 뒤의 장착, 새 작업실에서의 저장 복원과 손상 파일 보존을 확인했다. Xvfb와 Mesa llvmpipe에서도 통합 검사를 실행해 장면을 캡처했다. UHD 770 성능과 스피커 출력은 실기 검증 항목으로 남아 있다. [기구 통합 검사](godot-simulator/tests/equipment_work.gd) · [실행 화면](docs/images/godot-equipment-work.png)
- 다음 외형 작업은 실물 사진을 기준으로 임시 치수·라벨·프로파일·케이블 외형을 하나씩 대조한다. 기능 쪽 후속 작업은 준비 재고 조작, 상세 공구·전선 체결 및 물리, 공식 채점과 제어기 외부 I/O 매핑이다. [실물 대조 목록](docs/godot-hardware-reference.md)

## 16. PLC와 위치결정카드 실물 대조

- 새 사진 5장으로 왼쪽 LS XGB XBC-DN32H와 오른쪽 LS XBF-PD02A를 확인했다. 닫은 상태의 두 모듈을 가로 130 × 세로 60 × 높이 65mm 한 세트로 구현했다. 개별 폭 110mm와 20mm는 사진에서 추정했다. 장착은 기존 DIN 레일의 세트 중심을 기준으로 한다. [카탈로그 데이터 생성기](godot-simulator/tools/prepare_device_catalog.py)
- 두 GLB를 다시 만들었다. PLC 전면 명판과 표시창, 두 줄씩 배열한 나사 단자, 움직이는 위·아래 단자 덮개와 왼쪽 통신 덮개, 통풍구를 반영했다. 위치결정카드 전면 커넥터·걸쇠와 측면 통풍구를 추가했다. 시뮬레이터의 기존 PLC 단자 ID 48개와 회로 자료를 사용한다. 위치결정카드 핀의 전기 매핑과 실제 포트별 치수는 추가로 확인한다. [Blender 생성 코드](godot-simulator/tools/model_catalog.py)
- `B`에서 어느 모듈을 선택해도 두 모듈을 함께 확대한다. 덮개를 닫으면 PLC 나사를 클릭할 수 없고 열면 다시 선택할 수 있다. `P`에서는 두 모듈을 함께 장착·분리해 제어판 기구 18세트 중 하나로 표시한다. [카탈로그 조작](godot-simulator/scripts/device_inspection.gd)
- 프로젝트 ZIP을 새 폴더에 풀어 Godot 4.8에서 가져오고 `tests/phase_three.gd`와 `tests/equipment_work.gd`를 통과했다. 실측 외곽, 덮개 개폐와 나사 선택, 전체 360개 단자 선택, 제어판 조립·동작 검사를 확인했다. Xvfb·Mesa llvmpipe의 실제 렌더에서도 3단계 검사를 통과했다. [덮개를 닫고 연 화면](docs/images/godot-plc-pos-comparison.png)

## 17. 명판으로 제조사 외형 자료 대조

- 사용자가 제안한 모델명 기반 검색을 외형 작업 기준에 반영했다. XBC-DN32H와 XBF-PD02A에서 우선 대조할 항목은 각 본체의 폭, 장착면 깊이, 덮개 경첩과 커넥터 위치다. [기구별 대조 기준](docs/godot-hardware-reference.md)
- 클라우드의 외부 접속 정책에서 제조사 사이트와 검색 엔진 요청이 HTTP 403으로 거절됐다. 공식 외형도는 검증하지 못했다. 현재 Godot 치수의 근거는 제공 사진과 세트 실측이다.
- 제3자 확인에서는 공개 PanelCAD 부품표에서 XBC-DN32H 매뉴얼 링크를 확보했다. 부품표에는 외형 치수가 없다. Radwell, Mouser, ManualsLib, TraceParts 접근과 원본 PDF 열기가 차단됐고, 세션에 해당 접속을 추가하는 요청은 게시된 환경 정책에 의해 거절됐다. [발견한 링크와 검증 상태](docs/godot-hardware-reference.md#사진-대조와-모델-확인)

## 18. 겐트리 이동 관련 구현 범위 확인

- 현재 Godot 작업 폴더와 원격 `main`의 겐트리 관련 코드를 확인했다. 작업 폴더의 가상 회로는 서보 전원 상태를 판정하지만 겐트리 이동과 도착 상태는 구현돼 있지 않다. 컨베이어는 센서와 타이머로 만들어진 정·역회전 신호를 따라 움직인다. 이번 확인은 코드 조사다. [서보 전원 판정](godot-simulator/scripts/equipment_circuit.gd) · [컨베이어 검사](godot-simulator/scripts/equipment_check.gd)
- 사용자가 말한 대기 대상은 로봇 팔 또는 다른 축이다. 관찰한 프로그램과 이동 명령 순서는 확인되지 않았다.

## 19. 기능 우선 개발 · 배선 체결과 가상 검사

- `I`에서 수동 전선을 삽입하고 양끝에 압착단자를 붙이며, 나사나 레버를 체결·분리한다. 체결 상태는 단자 단위로 공유하고 양끝이 체결된 선만 회로에 연결한다. 조립하지 않은 기구와 닫힌 보호 커버의 단자 조작을 막는다. 플러그를 분리한 회로에서 두 단자의 도통을 확인할 수 있다. [배선 저장 상태](godot-simulator/scripts/wiring_setup.gd) · [실습 조작](godot-simulator/scripts/equipment_check.gd)
- 자동 경로와 덕트 경유점을 표시한다. Shift 드래그 중 잡은 구간만 중력, 고정 끝과 길이 제약으로 움직인다. 열린 덕트에서 두 가닥 이상의 경로가 지나가는 곳에 타이와 헬리컬 밴드를 배치·제거한다. 닫힌 덕트, 타이로 고정한 근처와 움직이지 않는 나머지 선은 해당 동작에서 배제한다. [덕트와 선 경로](godot-simulator/scripts/panel_work.gd) · [드래그 물리](godot-simulator/scripts/wire_drag.gd)
- 기존 예제와 동일한 회로 계산기로 별도 가상 검사 13개를 실행한다. 검사는 정·역회전과 센서 정지, 10초간 팩 붙잡기, 정지 버튼, HMI·PLC·램프·부저·비상정지 등을 확인한다. 웹 배점에 따른 항목 단위 연습 점수는 29.9점까지 표시하며 공식 시간 배점은 대기 상태다. [가상 검사](godot-simulator/scripts/operation_review.gd)
- 고장 찾기와 시간 재고 배선은 기존 작업의 별도 복사본에서 시작한다. 연습을 끝내면 원래 상태가 복원된다. 최근 시간 연습 결과, 배선 체결·압착·경유·타이와 검사 기록은 저장 가능하다. 이전 슬롯에서 이미 연결된 선은 새 버전에서 체결된 상태로 열려 기존 도통을 보존한다.
- `SIMROBOT.V/G/IN/OUT`은 시뮬레이터 도통과 신호를 확인하는 가상 입출력이다. 공식 대회 자료와 실물 제어기 단자·신호 매핑이 확보되면 과제 규칙과 실제 장비 구성을 대조한다. 자유 전선끼리의 3D 충돌, 전체 시험 진행과 학교 PC 실측은 별도 검증 항목이다.
- Godot 4.8에서 소스 ZIP을 새 폴더에 풀어 가져오고 `phase_one.gd`, `phase_two.gd`, `phase_three.gd`, `phase_four_operator.gd`, `equipment_work.gd`를 실행했다. 배선의 미체결·체결·분리·되돌리기와 구형 상태 복원, 가상 입출력, 동작 검사 예제, 독립 연습 및 저장 복원이 통과했다. Linux의 Compatibility·Mesa llvmpipe에서도 통합 검사를 실행했다. [검사 코드](godot-simulator/tests/equipment_work.gd) · [실제 배선 및 검사표 화면](docs/images/godot-wiring-and-review.png)

## 20. 제어판 위 자유 3D 전선 정리

- `I`의 제어판에서 목록으로 선을 고르고 Shift+왼쪽 드래그로 잡는다. 휠로 높이를 조절한 뒤 놓으면 해당 구간을 중력으로 정착시킨다. `Esc`는 취소이고 `Z`는 되돌리기다. 인접한 두 고정점과 단자 끝 위치를 보존하고, 기본 경로 기준 여유 길이 안에서 움직인다. [제어판과 전선 선택](godot-simulator/scripts/panel_work.gd) · [전선 물리](godot-simulator/scripts/wire_drag.gd)
- 편집 구간을 기구 외함·삽입부의 충돌 상자, 덕트 빗살과 보호 커버, 근처 정지된 전선 선분과 대조한다. 기존 자동 경로의 접촉은 보존하며 편집하는 구간에서 새로운 관통을 막는다. 타이·밴드를 건드리는 드래그를 차단하고 수동 배선이 가로막는 덮개는 닫을 수 없다. 작업실 외부선은 패널 경계까지 표시한다. 다른 전선은 고정되어 있고 기구 충돌체는 카탈로그 치수 기반이다. [충돌 검사](godot-simulator/scripts/wire_space.gd)
- 편집한 3D 경로는 판의 로컬 좌표를 0.1mm 단위로 저장한다. 판을 옮겨도 같은 형상을 사용하고, 기존 경로점·타이·단자 체결 기록은 이어서 읽는다. 범위나 길이가 잘못된 경로를 검사한다. [저장 형식](godot-simulator/scripts/wiring_setup.gd)
- 소스 ZIP을 새 폴더에 풀어 Godot 4.8로 가져오고 1~4단계와 기구 통합 검사 5개를 통과했다. 뷰포트 입력으로 덕트 밖 전선을 들어 올리고, 취소·되돌리기·저장 복원을 확인했다. 기구 관통과 주변 선분 간격, 고정 끝과 길이 제한도 검사했다. Mesa llvmpipe의 실제 1280×720 화면에서 기구 통합 검사를 통과했다. [기구 통합 검사](godot-simulator/tests/equipment_work.gd) · [전선 드래그 화면](docs/images/godot-free-wiring.png)

## 21. 작업실 외부선 경로와 단자 선택

- `I → 배선 → 외부선 시점`에서 전원 케이블, 컨베이어 선 끝과 조작판 뒤쪽을 확대한다. 현장 모형의 선 끝을 클릭한 뒤 제어판 단자를 클릭해 삽입한다. 조작판 내부 점퍼는 뒤판에서 표시하고, 제어판까지 이어진 선만 작업실 다발을 통과한다. 가상 로봇 포트는 기존 실습용 단자 ID를 사용한다. [외부선과 단자](godot-simulator/scripts/workshop_cables.gd)
- 선 다발은 재료의 지지 표면과 외함·작업대 충돌 상자를 사용해 바닥까지 내려간 뒤 경로를 계산한다. 재료를 들거나 놓거나 배치 취소하면 모형 상대 선 끝을 다시 계산한다. 가져오기, 단자 체결이나 선 분리, 제어판 옆면 장착 때도 경로를 다시 만든다. [경로 계산](godot-simulator/scripts/world_cable_routes.gd)
- 전체 배선 보기에서 외부선 하나를 목록으로 고르고 바닥을 클릭해 해당 다발에 경유점을 설정한다. 막힌 지점은 저장하지 않는다. 다발별 경유점과 원래 배선은 저장·복원·되돌리기 대상이다. 운반용 분리에서는 전원·컨베이어·가상 I/O 외부선을 분리하고 조작판 다발을 유지한다. [외부선 조작](godot-simulator/scripts/equipment_check.gd) · [저장 형식](godot-simulator/scripts/wiring_setup.gd)
- 외부선은 현 배치 기반 경로이며 여러 가닥의 실시간 처짐, 정확한 여유 길이, 실제 로봇 제어기 단자표와는 별개로 작업한다. 기구 외형 보완은 기능 구현 이후에 진행한다.
- 새 폴더에 소스 ZIP을 풀어 Godot 4.8 가져오기와 회귀 검사 5개를 통과했다. 컨베이어 단자 클릭, 나무판으로 옮긴 뒤 케이블 추종, 막힌 경유점 거부, 운반용 분리 이후 조작판 다발 보존, 저장 후 경유점 복원을 테스트했다. Linux Compatibility·Mesa llvmpipe의 실제 1280×720 화면에서도 통합 검사가 통과했다. [작업실 경로와 조작판 후면](docs/images/godot-external-wiring.png) · [기구 통합 검사](godot-simulator/tests/equipment_work.gd)

매 개발 작업마다 **DEVELOPMENT_PLAN.md와 HANDOFF.md를 함께 갱신**한다. 기존 HTML과 `godot-workshop/`, 사용자 자산은 보존한다. Windows 설치 빌드·태그·Releases·앱 자동 업데이트는 사용자가 명시적으로 요청할 때만 실행한다.

## 22. 제어판의 타이·밴드 전선 다발 조작

- `I → 제어판 → 배선`에서 다발의 선 하나를 목록에서 선택하고 정리 부품을 Shift+드래그한다. 휠로 높이를 바꾸고 놓으면 전선과 정리 부품이 함께 내려앉는다. 정리 부품 제거 도구는 이동한 위치에서도 클릭할 수 있다. [조작법](godot-simulator/README.md) · [실제 Godot 화면](docs/images/godot-wire-bundle-drag.png)
- 각 선의 양끝과 나머지 경로를 고정하고, 잡은 구간에 각자의 길이 예산과 근처 기구·보호 커버·전선 제약을 적용한다. 정리 부품에 연결된 점들은 공통 변위로 움직인다. 자동 경로에 이미 있던 접촉은 보존한다. Esc는 조작을 취소하고 Z는 다발 전체를 한 번에 복원한다. [다발 물리](godot-simulator/scripts/wire_bundle_drag.gd) · [제어판 물리 연결](godot-simulator/scripts/panel_work.gd)
- F6·F7은 각 선의 0.1mm 단위 형상과 타이·밴드의 높이·방향을 함께 저장·복원한다. 높이와 방향 값이 없는 기존 타이·밴드 데이터는 덕트 기준으로 이어서 읽는다. 편집 후에도 단자 체결과 도통 상태를 유지한다. [저장 구조](godot-simulator/scripts/wiring_setup.gd) · [통합 검사](godot-simulator/tests/equipment_work.gd)
- 전달용 `/workspace/task1-godot-4.8-wire-bundles.zip`을 새 폴더에 풀고 Godot 4.8 `--headless --editor --import`와 `tests/phase_three.gd`, `tests/phase_four_operator.gd`, `tests/equipment_work.gd`를 통과했다. Xvfb·Mesa llvmpipe의 1280×720 Compatibility 실행에서도 통합 검사를 통과했고, 전선 네 가닥을 움직이는 화면을 캡처했다.
- 외부선은 현재 배치에 따른 자동 경로를 사용한다. 다음 기능 작업은 바닥·나무판 위의 외부선 처짐과 여유 길이 제약이다. 다발의 정밀 충돌과 UHD 770 성능은 실제 장치에서 확인할 항목이다.

## 23. 외부선 길이 제한과 바닥·나무판 경로

- 제어판의 전원·컨베이어·조작판 다발과 멀티탭 플러그에 길이 한도를 적용했다. 잠정 실습값은 각각 5.65m, 5.60m, 5.40m, 3.20m다. 다발은 작업실 구간의 양끝 사이를 재고, 멀티탭 플러그는 연결부 양끝도 포함한다. [설정과 경로 연결](godot-simulator/scripts/workshop_cables.gd)
- 배치·경유점·장애물 변경 시 높이와 충돌을 검사한다. 바닥이나 준비 나무판 위에 케이블을 내려놓고, 판 가장자리에서는 바닥 방향으로 굽힌다. 여유 길이 안에서 공중 구간을 처지게 하고 바닥 구간에 완만한 굴곡을 만든다. 경유점의 기존 저장 좌표로 경로를 다시 계산하므로 슬롯 형식은 그대로 사용한다. [경로 계산](godot-simulator/scripts/world_cable_routes.gd)
- `I → 배선 → 외부선 시점 → 전체 배선 · 경유점`에서 바닥과 나무판을 클릭한다. 배선 목록에서 해당 선을 고르면 사용 길이와 남은 길이가 표시된다. 한도를 넘는 경유점과 플러그 연결을 거부한다. 기구를 옮겨 경로가 끊긴 경우 배선 기록을 보존하고 해당 선을 가상 도통에서 제외한다. 닿는 위치로 복귀하면 연결 상태를 다시 적용한다. [조작과 검사](godot-simulator/scripts/equipment_check.gd)
- 전달용 `/workspace/task1-godot-4.8-room-cable-length.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `tests/phase_two.gd`, `tests/equipment_work.gd`를 통과했다. 바닥·나무판 경유, 길이 부족 상태의 도통 차단, 플러그 연결 거부, 되돌리기, F6·F7 경유점 복원, 외부선 분리 후 조작판 연결 보존을 확인했다. Mesa llvmpipe Compatibility 1280×720 실제 화면에서도 통합 검사를 통과했다. [통합 검사](godot-simulator/tests/equipment_work.gd) · [바닥과 나무판 경로](docs/images/godot-room-cable-length.png)
- 외부선은 배치 시 정착하는 경로를 사용한다. 실물 케이블의 공급 길이·굽힘 반경과 UHD 770 성능은 실측 항목이다. 제어판 검사와 로봇 프로그램의 역할은 아래 24절에 정리했다.

## 24. 제어판 검사 범위 정정

- 사용자가 겐트리 이동과 로봇 팔의 파지·이송은 로봇에서 수행한다고 정정했다. 제어판 검사에 추가했던 겐트리 탭, 이송 모형과 경로, 검사표 표시를 제거했다.
- 현재 프로젝트는 이전 외부선 단계와 일치한다. 제어판에서 배선·도통, PLC·서보 전원, HMI와 가상 I/O, 컨베이어 동작을 확인한다. 외부선의 길이·처짐과 저장 형식은 이전 버전을 사용한다. [실습 조작](godot-simulator/README.md)
- 이 단계 전달본은 `/workspace/task1-godot-4.8-room-cable-length.zip`이다. 최신 범위는 아래 25절에 기록한다.
- 프로젝트 파일을 해당 ZIP과 바이트 단위로 비교했다. Godot 4.8의 `--headless --editor --import` 및 `tests/equipment_work.gd`를 통과해 배선·컨베이어·기존 저장 복원을 확인했다. [통합 검사](godot-simulator/tests/equipment_work.gd)

## 25. 1과제 HTML을 기능 기준으로 확정

- 사용자 지시에 따라 Godot 구현 범위를 기존 1과제 HTML v2.51.0에서 조작할 수 있는 기능으로 한정했다. 로봇 제어기 단자는 HTML의 `handleTap`에서 위치 확인용으로 표시된다. 로봇 이송은 24절에서 제거했고, 이번에는 HTML에 없는 가상 로봇 I/O 탭과 그 단자의 실시간 회로 동작도 제거했다. [기준 HTML](index.html) · [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)
- 이전 Godot 슬롯의 `SIMROBOT` 연결과 정리 정보는 저장 데이터로 보존한다. 단자 선택·배선 목록·도통·채점은 과제에 해당하는 배선만 사용한다. 보존 기록이 먼저 있어도 목록에서 선택한 선의 저장 위치를 정확히 찾는다. [배선과 복원](godot-simulator/scripts/equipment_check.gd) · [회로](godot-simulator/scripts/equipment_circuit.gd)
- HTML에 있는 전압·도통 테스터, 회로도·단자 검색, 전체 시연, 3시간 30분 시험과 제출, 고장 실습 및 세부 채점 규칙을 현재 Godot과 대조했다. 먼저 HTML의 테스터 동작을 맞추며, 회로도와 전선 정리·시험은 개발 계획의 차이 목록을 사용한다.
- `/workspace/task1-godot-4.8-html-scope.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `tests/equipment_work.gd`를 통과했다. 이전 입력 단자가 포함된 슬롯 복원, 배선 목록·도통 격리, 선택 인덱스, 정리 기록 보존과 기존 제어판 검사를 확인했다. [통합 검사](godot-simulator/tests/equipment_work.gd)

## 26. HTML 기능 대조 1단계 · 전압·도통 테스터

- `I → 제어판 → 배선 → 테스터 M`에서 단자 두 곳을 차례로 누른다. 제어판의 단자나 외부선 시점의 전원·컨베이어·조작판 뒤쪽 단자를 측정한다. `선택 단자 측정`은 목록의 두 단자를 사용한다. 뷰 사이를 옮겨도 먼저 고른 리드봉은 유지되고, `M` 또는 `Esc`로 도구를 내려놓는다. [실습 조작](godot-simulator/README.md)
- HTML `meterRead` 규칙에 따라 MCB가 꺼지면 도통 0Ω 또는 단선, 켜지면 AC 220 V·DC ±24 V·0 V를 읽는다. 현재 회로의 도통·전원 상태를 사용한다. 리드봉 위치는 3D로 표시하고, 측정과 배선 편집은 각 도구에 따르며 리드봉 선택은 저장 값에 포함하지 않는다. [테스터 판정](godot-simulator/scripts/equipment_circuit.gd) · [조작과 표시](godot-simulator/scripts/equipment_check.gd)
- 다음은 HTML 기능 대조 2단계인 회로도·단자 찾기·연결 추적이다. [기능 대조표](DEVELOPMENT_PLAN.md#html-기능-대조)
- 전달용 `/workspace/task1-godot-4.8-meter.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import`와 `tests/equipment_work.gd`를 통과했다. 단자 직접 클릭, MCB 전환, 역극성, 입력 퓨즈 개방·플러그 분리, 조작판 뒤쪽과 제어판 사이의 측정, 기존 배선·저장 복원을 확인했다. Mesa llvmpipe Compatibility 1280×720에서도 통합 검사를 통과했다. [통합 검사](godot-simulator/tests/equipment_work.gd) · [DC 24 V 실행 화면](docs/images/godot-meter-dc.png)

## 27. HTML 기능 대조 2단계 · 회로도와 단자 찾기

- 기존 HTML의 `CIRC_DIA`에 있는 교류·자동 회로도와 회로도 창의 수동 회로도 PNG를 추출했다. 동작 검사에서 **회로도 V**로 시트를 고르고 이동·확대한다. 일반 배선 책상은 한 가닥 연습용 도면을 사용한다. [도면 창](godot-simulator/scripts/wiring_drawing.gd) · [원본 회로도 파일](godot-simulator/assets/circuits/)
- **배선 → 단자 찾기**에서 설치한 단자의 ID나 기구 이름을 검색한다. **위치**는 해당 단자를 확대하고, **연결 추적**은 꽂은 선과 단자대·SMPS의 고정 공통선을 따라 3D 전선과 단자를 표시한다. 접점 상태가 바뀌는 회로의 도통·전압은 테스터로 확인한다. [검색과 추적](godot-simulator/scripts/equipment_check.gd)
- **배선 목록**은 HTML과 같은 연결 순서로 복사하거나 TXT·CSV로 저장할 수 있다. 파일 열기 또는 붙여넣기 후 교체를 확인하면 유효한 내부 배선을 적용한다. 전원·컨베이어 선과 이전 슬롯의 비활성화 기록은 보존하고, `Z`로 배선 상태를 되돌린다. [파일과 입력](godot-simulator/scripts/wiring_tools.gd)
- 다음 3단계는 HTML의 준비 완료와 조립·배선 마무리 절차다. 회로도 해설과 단계에 따른 도면 강조는 HTML 단계별 연습·시연 작업에 포함한다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)
- 전달용 `/workspace/task1-godot-4.8-circuit-reference.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `tests/phase_two.gd`, `tests/equipment_work.gd`를 통과했다. 회로도 3장, 단자 ID·한글 이름 검색, 단자대 공통선과 외부선 추적, TXT·CSV 순서 복원, 잘못된 줄 제외, 불러오기와 되돌리기를 검사했다. Mesa llvmpipe Compatibility 1280×720에서도 실제 도면·연결 추적 화면을 확인했다. [수동 회로도](docs/images/godot-circuit-reference.png) · [단자 연결 추적](docs/images/godot-terminal-trace.png)

## 28. HTML 기능 대조 3단계 · 과제 준비와 배선 마무리

- 새 과제는 준비 재료 여섯 그룹을 표시된 작업 자리에 옮기는 것부터 시작한다. HMI 철판과 주변 기구는 로봇 상판에, 나무판과 제어판 철판은 준비 바닥에, 덕트·찬넬과 제어판 기구는 배선 책상에 놓는다. 제어판 철판은 먼저 깐 나무판에 놓는다. 종류별 묶음 배치가 끝나면 **준비 완료 · 과제 시작**을 눌러 조립과 검사를 연다. F6/F7은 준비 상태와 시간을 저장하며, 준비 기록이 없는 기존 슬롯은 완료 상태로 이어진다. [준비 상태](godot-simulator/scripts/workshop_preparation.gd) · [준비 화면](docs/images/godot-task-preparation.png)
- 전선을 단자에 삽입하면 압착단자가 자동으로 붙는다. 도통을 확인하려면 기존처럼 양끝을 체결한다. **동작 검사 → 배선 → 조작판 타이**로 뒤쪽 전선 두 가닥 이상을 가로질러 묶고 **니퍼 · 타이 꼬리**로 돌출부를 누른다. [배선 검사](godot-simulator/scripts/equipment_check.gd) · [타이 절단 화면](docs/images/godot-hmi-harness-finish.png)
- **헬리컬 밴드 모으기·감기**로 조작판과 제어판 사이의 전선을 모은다. 전체 배선 보기에서 조작판 쪽 끝부터 경로를 따라 끌고, 중간에 놓으면 감긴 끝에서 이어간다. 오른쪽·하단 덕트의 커버를 연 뒤 **감은 밴드 덕트에 넣기**로 오른쪽 세로 덕트 위쪽 출구를 누른다. 타이와 감기 진행 상태는 F6/F7로 이어가고 `Z`로 마지막 조작을 되돌릴 수 있다. [마무리 조작](godot-simulator/scripts/harness_finish.gd) · [감기 완료 화면](docs/images/godot-helical-band.png)
- 전달용 `/workspace/task1-godot-4.8-assembly-finish.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `phase_two`, `phase_four_operator`, `equipment_work` 세 검사를 통과했다. 작업 구역 제한, 준비 전 시작 제한, 자동 압착, 타이와 니퍼 입력, 밴드 감기·덕트 조건, 저장과 복원을 검사했다. Mesa llvmpipe Compatibility 1280×720에서도 통합 검사를 통과했다. [통합 검사](godot-simulator/tests/equipment_work.gd)
- 다음 4단계는 HTML의 단계별 연습과 전체 시연이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)

## 29. HTML 기능 대조 4단계 · 단계별 연습과 전체 시연

- 전체 작업실의 **연습·시연 F8**에서 14개 연습 중 원하는 항목을 고른다. 연습을 열면 앞 과정의 예제 상태를 구성한다. 안내 카드와 3D 표시로 재료 위치, 공구, 다음 조작을 보여 준다. 전선은 HTML과 같은 순서의 일곱 묶음 122가닥과 외부선 9가닥을 사용한다. 안내한 양끝을 삽입·체결해야 진행하고, 다른 결선은 접수를 거절한다. 기존 나사에 선이 있으면 풀고 새 선을 삽입한 뒤 함께 잠근다. [단계 목록 생성](godot-simulator/scripts/task_lesson_plan.gd) · [배선 연습 화면](docs/images/godot-guided-training.png)
- **도면**은 교류·자동·수동 회로의 현재 연결 구간을 표시한다. **해설**은 3개 회로, 공통선·신호, 기구 역할과 접점 용어를 제공한다. 기준 HTML의 회로 해설·단자별 표시 좌표를 재사용했고, 원본에서 주석 뒤에 같은 줄로 붙은 수동 회로 좌표 3개도 포함해 62가닥 모두 표시한다. [해설과 표시 좌표](godot-simulator/data/task_lessons.json) · [도면 그리기](godot-simulator/scripts/wiring_drawing.gd)
- 연습 진행과 완료 표시를 사용자 폴더의 `task1-guided-practice.json`에 저장한다. **지난 연습 이어서** 또는 연습 중 `F7`로 이어가고, **작업으로 돌아가기**로 이전 조립·배선과 일반 슬롯에 복귀한다. 전체 시연에서는 일시정지, 직전·다음 동작 이동, 단계 선택, 1×·2×·4× 재생을 지원한다. 가상 회로에서 램프·부저·벨트·팩을 재생하며, 마지막에 외부선을 분리하고 타이·밴드와 클램프까지 반영한 철판을 보여 준다. **시연 상태에서 작업**은 현재 시연 상태를 차단기를 내린 상태로 이어받는다. [연습·시연 제어](godot-simulator/scripts/task_training.gd) · [팩 붙잡기 시연 화면](docs/images/godot-guided-demo.png)
- 이번 연습은 3D에 구현된 조작을 사용한다. 준비 묶음 배치, 견출지 일괄 부착, 서보 구멍 두 곳 가공, 자동 경로에 묶음별 대표 경유점 추가가 해당한다. HTML의 개별 견출지·프레임 27구멍·덕트 이음부 8곳·개별 선 정리 조작은 상세 기능 대조에 남긴다. [남은 기능](DEVELOPMENT_PLAN.md#html-기능-대조)
- `/workspace/task1-godot-4.8-guided-training.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import --quit`과 `guided_training`, `equipment_work`, `phase_two`를 통과했다. 별도 슬롯 이어하기, 잘못된 결선 제한, 실제 회로 출력, 시연 탐색·일시정지, 최종 클램프 4개, 기존 작업 복귀와 이어받기를 검사했다. Linux Mesa llvmpipe Compatibility 1280×720에서 안내·도면·컨베이어 실제 화면도 확인했다. [통합 검사](godot-simulator/tests/guided_training.gd)
- 다음 5단계는 HTML의 3시간 30분 시험, 제출 잠금과 채점 결과다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)

## 30. HTML 기능 대조 5단계 · 시험과 제출·채점

- **시험 F9 → 새 시험 준비**에서 시작한다. 재료 여섯 묶음을 준비하고 **준비 완료 · 과제 시작**을 눌러야 시험 시간이 흐른다. 최대 3시간 30분, 수동 제출 전 확인, 시간 만료 즉시 자동 제출을 지원한다. 제출하면 시간이 고정되고 편집 입력을 막는다. 시험 중에는 일반 회로도와 테스터를 쓰고, 연습·시연과 예제 배선, 사전 채점은 잠근다. [시험 진행과 입력](godot-simulator/scripts/task_exam_session.gd) · [실습 조작](godot-simulator/README.md#3시간-30분-시험)
- 자동 저장과 **저장하고 나오기**는 사용자 폴더의 `task1-exam-v1.json`을 사용한다. 자유 작업에서 하던 조립·배선, 저장 파일과 실행 상태는 유지한다. **시험 이어서**는 시험 시간을 포함한 진행 상태를 불러오고, **지난 채점표 보기**는 저장한 결과만 읽는다. 새 시험은 확인 후 슬롯을 새로 시작한다. 준비, 제출 확인창, 앱 최소화 및 시험에서 나온 동안에는 시험 시간이 흐르지 않는다. [작업 상태의 저장과 복귀](godot-simulator/scripts/workshop.gd)
- HTML `scoreSheet`의 30점 기준을 적용했다. 가상 검사에서 SMPS와 WL1, PLC와 WL2, 벨트와 표시등을 각각 채점한다. 시험 중 **운반용 외부선 분리**로 정상 검사 결과를 저장하고, 기존 내부 연결 또는 타이머 값이 바뀌면 결과를 다시 확인한다. Godot에서는 1-4를 네 클램프의 실제 장착 상태로 판단하며, 1-3은 구현된 덕트·찬넬 부착과 커버 상태를 사용한다. [채점 규칙](godot-simulator/scripts/task_exam_score.gd) · [가상 검사](godot-simulator/scripts/operation_review.gd) · [30점 채점표 실행 화면](docs/images/godot-exam-result.png)
- 시간 가산은 HTML처럼 종료 30·25·20·15·10분 전을 기준으로 0.1·0.08·0.06·0.04·0.02점을 준다. 미완료 항목, 장갑 없이 드릴 사용, 조작판의 단자대 미경유, 헬리컬 밴드 미완료를 확인한다. 기존 HTML의 선택형 선 따기 시간 가산과 기기 내 순위 비교는 후속 범위다.
- `/workspace/task1-godot-4.8-exam.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import --quit`과 `task_exam`, `equipment_work`, `guided_training`을 통과했다. 준비 전 제출 제한, 시험 저장과 재개, 자유 슬롯 보존, WL2 누락 시 PLC 부분점수, 시험 만료와 제출 잠금, 정상 운반·장착 시 30점, 시간점수 경계와 지급 제외 조건을 검사했다. Mesa llvmpipe Compatibility 1280×720에서 남은 시간과 채점표 실제 화면을 확인했다. [시험 통합 검사](godot-simulator/tests/task_exam.gd)
- 다음 6단계는 HTML의 고장 유형별 실습이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)

## 31. HTML 기능 대조 6단계 · 고장 유형별 실습

- **F10**에서 선택 학습 10종, 무작위 입문 한 고장, 도전 두 고장과 무힌트 10연속을 시작한다. 기존 HTML과 같은 19개 도전 조합을 사용한다. 학습·입문·도전의 힌트는 각각 4·3·2단계까지 열리며, 핵심 힌트에서는 해당 단자 또는 기구를 확대한다. [고장 목록](godot-simulator/data/task_faults.json) · [실행 화면](docs/images/godot-fault-diagnosis.png)
- 실제 단선, FR·BR 뒤바뀜, T3 설정 오류, 삽입된 FS1 5A 퓨즈의 단선을 모델링했다. 퓨즈는 제어판의 삽입 공구로 빼고 새것을 끼운다. 검사에서는 장착 상태, 외부선 도통과 실제 동작을 평가한다. 전기적으로 동등한 단자대 경유 수리도 통과한다. [고장과 판정](godot-simulator/scripts/task_fault_cases.gd)
- 별도 `task1-fault-v1.json`에 수리 작업, 힌트, 검사 횟수, 해결 여부와 최고 시간을 저장한다. 나가면 자유 작업 상태로 돌아온다. 시험 슬롯과 자유 슬롯이 바뀌지 않는지 확인했다. [실습 제어](godot-simulator/scripts/task_fault_session.gd)
- `/workspace/task1-godot-4.8-faults.zip`을 새 폴더에서 Godot 4.8로 가져와 `task_faults`, `task_exam`, `equipment_work`, `guided_training`을 통과했다. 고장 10종과 조합 19개, 퓨즈 전압·도통과 교체, 재개, 대체 결선, 10연속 결과를 검사했다. Linux Compatibility 1280×720에서도 고장 메뉴와 진단·결과를 확인했다. [시험 코드](godot-simulator/tests/task_faults.gd)

## 32. HTML 기능 대조 7단계 · 선 따기 실습과 기기 내 기록

- **F11 → 선 따기**에서 실물 전선 20가닥의 타이머를 시작·종료하고 피복 길이, 심선, 압착, 당김의 불량 항목 수를 기록한다. 측정 중 또는 결과 입력 중 앱을 닫았다가 이어갈 수 있다. 최근 5세트 평균, 가닥당 시간, 120가닥 예상 시간을 표시한다. [선 따기 화면](docs/images/godot-strip-practice.png)
- **시험 F9 → 선 준비 시간 더하기**를 켜면 시작할 때의 최근 5세트 평균이 시험에 고정된다. 기존 HTML의 `prepCharge`처럼 1·21·41·61·81·101번째 내부 선에서 세트 단위로 더하며, 120가닥 뒤에는 가닥당 평균을 더한다. 외부 전원·컨베이어 단자는 제외하며, 연결을 빼고 재삽입해도 이미 도달한 가닥 수는 다시 계산하지 않는다. 시험에 가산 이력을 저장하고 제출 결과 시간에 표시한다. 기존 시험 슬롯에는 새 시간 가산 값을 자동 적용하지 않는다. [시험 시간 가산](godot-simulator/scripts/task_exam_session.gd)
- **기기 내 기록**은 닉네임별 최고 성적을 표시한다. 시험은 점수 우선, 선 따기는 불량 항목이 적은 순, 고장 10연속은 전체 완료 시간이 짧은 순이다. 시험·고장 시작 때의 닉네임으로 기록하며, 같은 결과를 다시 열어도 중복되지 않는다. 기록은 `task1-local-records-v1.json`에 저장한다. [기록과 비교](godot-simulator/scripts/task_local_records.gd) · [기기 내 기록 화면](docs/images/godot-local-records.png)
- `/workspace/task1-godot-4.8-records.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `task_records`, `task_faults`, `task_exam`, `equipment_work`, `guided_training`을 통과했다. 입력 중 복원, 최근 5세트 평균, 시험 시간 가산 경계·재삽입, 닉네임과 평균 고정, 결과 중복 방지 및 순위 비교를 확인했다. Linux Compatibility 1280×720에서 선 따기와 기기 내 기록 화면을 렌더링했다. [기록 통합 검사](godot-simulator/tests/task_records.gd)
- 다음은 프레임 27구멍, 덕트 이음부 8곳, 개별 견출지와 전선 정리 등 HTML의 상세 제작 조작을 3D에서 대조하는 작업이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)

## 33. HTML 세부 제작 조작 · 덕트·찬넬 가공과 견출지

- **제어판 P**의 준비 바닥에서 프레임을 놓고 장갑과 드릴로 덕트 6개와 찬넬 3개의 정해진 위치에 구멍 27개를 뚫는다. 각 부재의 양 끝에서 30 mm 들어간 곳과 가운데를 사용한다. 가공하면 부재와 철판 양쪽에 관통 구멍이 열리고, 해당 위치에 M4 볼트를 체결할 수 있다. 볼트 27개를 체결한 뒤 가로 덕트 끝의 이음부 8곳을 열고, 서보용 구멍 2개까지 가공하면 배선 책상으로 옮길 수 있다. 열린 이음부는 전선 경로에도 반영된다. [제어판 조작](godot-simulator/scripts/panel_work.gd) · [가공 완료 화면](docs/images/godot-frame-drilling.png)
- **HMI 조립 H → 견출지 공구**에서 앞면의 각 자리를 클릭하고 맞는 문구를 골라 13장을 한 장씩 붙인다. 셀렉터의 수동·자동 두 위치도 개별 작업이다. 견출지 공구로 자리를 선택한 다음 `X`를 눌러 떼고, `Z`로 작업을 되돌릴 수 있다. [조작판 조립](godot-simulator/scripts/operator_assembly.gd) · [견출지 부착 화면](docs/images/godot-individual-labels.png)
- 안내 연습과 시연에도 각 제작 조작을 추가했다. 시험에서는 덕트·찬넬의 M4 체결과 견출지 13장을 확인한다. 기존 저장은 완료한 작업을 유지하도록 변환하며, 이전 버전의 제작 연습 도중 저장도 이어갈 수 있다. [연습 단계](godot-simulator/scripts/task_lesson_plan.gd) · [시험 채점](godot-simulator/scripts/task_exam_score.gd)
- `/workspace/task1-godot-4.8-fabrication-details.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `phase_four_operator`, `equipment_work`, `guided_training`, `task_exam` 네 검사를 통과했다. Linux Compatibility 화면에서도 제어판 가공과 조작판 조립을 실행해 확인했다.
- 다음은 개별 전선 양끝을 덕트 슬롯에 넣고 여분 길이를 접어 정리하는 조작이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)

## 34. HTML 세부 제작 조작 · 전선 끝 넣기와 여유 길이 접기

- **I → 제어판 → 배선 → J**로 차단기를 내린 상태에서 선을 정리한다. 단자를 누르거나 드래그로 여러 끝을 선택하면 해당 단자와 마주 보는 30 mm 이내의 슬롯이 표시된다. 실제 3D 덕트의 벽 사이를 통과하며, 덮개가 닫힌 덕트에는 선 끝을 넣을 수 없다. [조작과 슬롯 선택](godot-simulator/scripts/equipment_check.gd) · [형상과 길이 계산](godot-simulator/scripts/duct_dress.gd)
- 양쪽 끝을 넣으면 남는 선에 고리 표시가 생긴다. 같은 가로 덕트는 좌우, 다른 가로 덕트를 잇는 선은 가까운 세로 덕트의 상하로 끌어 접는다. 슬롯에 넣고 접을 때 단자 연결과 선 길이를 유지한다. 덕트와 이음부가 열린 상태에서 접으며 미완료 선이 지나는 덕트의 덮개와 제어판 운반을 제한한다. [제어판과 덮개](godot-simulator/scripts/panel_work.gd)
- 배선 저장의 선택 필드 `dress`에 전선별 양쪽 슬롯과 접은 방향을 기록한다. F6/F7과 Z를 지원한다. 기존 저장과 예제의 자동·수동 경로는 유지하며, 목록에서 해당 가닥을 선택해 J로 슬롯 작업을 시작할 수 있다. 조작판과 외부선은 각각 기존 타이·밴드와 외부 경로를 사용한다. [배선 저장](godot-simulator/scripts/wiring_setup.gd)
- 기준 122가닥 중 제어판 내부에서 슬롯 작업에 해당하는 101가닥을 배선 연습과 시연에 적용했다. 양쪽 끝 202곳과 접기 101단계가 포함된다. 연습 기록 버전 3은 이전 두 버전의 진행 위치를 변환한다. 별도 채점 항목 없이 HTML처럼 덕트 덮개 및 제어판 운반 조건을 통해 정리를 확인한다. [연습 단계](godot-simulator/scripts/task_lesson_plan.gd) · [조작 안내](godot-simulator/README.md#제어판-전선-덕트-정리)
- `/workspace/task1-godot-4.8-wire-dress.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import --quit`과 `equipment_work`, `guided_training`, `task_exam`, `task_faults`를 통과했다. 범위 밖 슬롯 거부, 미완료 덮개 차단, 두 끝 고정, 길이와 도통 유지, 한 번에 되돌리기와 저장 복원을 확인했다. 원격 `main`의 확인 기준은 `c016d123aff5c46ad0399571e5ef651e56e96563`이다. [통합 검사](godot-simulator/tests/equipment_work.gd)
- Linux Compatibility 1280×720에서 슬롯에 두 끝을 넣은 뒤 고리를 끌어 접는 화면을 확인했다. [접기 전](docs/images/godot-duct-wire-loop.png) · [접은 뒤](docs/images/godot-duct-wire-folded.png)
- 다음은 HTML의 상세 오조작 이력과 온라인 순위 연동을 대조하는 작업이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)


## 35. HTML 기능 대조 · 실수 기록과 온라인 순위

- **F12**로 현재 작업의 상세 실수를 확인한다. 장갑 없이 드릴 사용, HMI 기구 자리와 견출지 오선택, 소켓이 없는 기구에 삽입, 연습에서 안내와 다른 결선, 단자 수용량 초과, 외부선 자리 오류, 전원 검사에서 감지한 가상 회로 오류를 기록한다. 실수에는 시각·구역·이유를 담고, 총횟수와 최근 200건을 유지한다. 같은 실수를 별도로 여러 번 시도하면 각 시도가 기록된다. [실수 기록](godot-simulator/scripts/task_mistake_log.gd)
- 작업 스냅샷에 선택 필드 `mistakes`를 저장한다. 자유·단계별 연습·시험·고장 실습의 상태와 함께 격리하고, 배선 또는 조립을 되돌려도 남는다. 시험 채점표에서 총횟수와 상세 항목을 열 수 있다. 이전 저장에 상세 기록이 없다면 기존 장갑 위반 플래그를 그대로 사용한다. [시험 제어와 채점표](godot-simulator/scripts/task_exam_session.gd)
- **F11 → 온라인 순위**에서 동의한 뒤 시험·선 따기·고장 10연속 순위표를 볼 수 있다. 기존 HTML의 Supabase RPC를 사용하며 익명 인증, 만료 토큰 갱신, 오프라인 대기열 최대 100개, 30초 재시도를 지원한다. 동의 전 기록은 보관만 하며, 사용자가 종목별로 최고 기록을 직접 등록할 수 있다. 실제 순위표는 제출 당시 닉네임·점수 또는 불량·시간·등록일을 공개하며 서버가 동률을 계산한다. [Godot 순위 통신](godot-simulator/scripts/task_online_records.gd) · [기존 서버 규칙](docs/online-ranking.md)
- 실제 Supabase 공개 순위 조회를 한 차례 시도했으나 작업 환경의 프록시가 HTTPS 연결 단계에서 HTTP 403으로 거부했다. 운영 서버 등록이나 익명 계정 생성은 실행하지 않았다. 로컬 구현 기준 SHA와 원격 `main`은 `c016d123aff5c46ad0399571e5ef651e56e96563`이다.
- `/workspace/task1-godot-4.8-mistakes-online-rank.zip`을 새 폴더에 풀어 Godot 4.8에서 `--headless --editor --import --quit`, `task_records`, `task_exam`을 통과했다. 작업본에서 `equipment_work`, `guided_training`, `task_faults`도 통과했다. 순위 통신은 모의 응답으로 동의 전 차단·재시작 후 대기열·토큰 갱신·등록·동의 철회를 검증했다. 기존 SQL 권한·값 범위·최고 기록·동률·등록 간격 검사는 `node --test tests/ranking-sql.test.cjs`로 통과했다. [실수 기록 실행 화면](docs/images/godot-mistake-history.png) · [모의 순위 실행 화면](docs/images/godot-online-ranking-test.png)
- 다음은 Windows 전체 과제 흐름과 기존 저장 복원 실사용 확인, 학교 PC 성능 측정 및 기구 외형 보정이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)

## 36. 전체 과제와 이전 저장 검증 · 백업 복구

- 자유 작업에서 `F7`로 저장을 열 수 없으면 `Shift+F7`로 검증된 `.bak`을 복구한다. 기존 파일이 읽을 수 없는 상태라면 `.unreadable-…` 복사본을 만든 뒤 교체한다. 정상 파일은 이 조작으로 교체되지 않는다. 복구 뒤 `F6`으로 같은 슬롯에 계속 저장한다. 시험·연습·고장 슬롯은 기존 메뉴에서 불러온다. [저장 검증과 복구](godot-simulator/scripts/workspace_save.gd) · [실제 복구 화면](docs/images/godot-backup-recovery.png)
- 이전 실행에서 생성한 테스트 저장 7개를 현재 Godot 4.8로 읽었다. Godot 4.6.3 작업대의 단자 도통, 자유 작업의 조립 중 HMI, 진행 중 시험과 제출 채점표, v1 단계별 연습의 배선 위치, 고장 10연속의 해결 상태, 선 따기 6세트를 확인했다. 기존 자료는 읽거나 사본으로 검증했다. 시작 시 로컬과 원격 `main`의 기준 SHA는 `c016d123aff5c46ad0399571e5ef651e56e96563`이었다.
- Windows 성능 비교용 스크립트는 내부 배선 122가닥과 외부선 9개를 구성하고 정지, 카메라 회전·확대 및 단자 클릭 판정, 전선 한 가닥 잡기, 저장·복원을 같은 순서로 실행한다. 같은 시간을 비교할 수 있게 각 구간의 프레임 시간 p50/p95/p99, 50ms 초과 수, 그리기 요청 수와 저장·복원 지연을 출력한다. 측정용 저장과 설정은 별도 임시 경로를 사용한다. [성능 도구](godot-simulator/tools/measure_workshop.gd) · [Windows 실행 절차](godot-simulator/README.md#windows에서-성능-측정)
- Linux Mesa llvmpipe Compatibility 1280×720에서 제작부터 장착·백업 복구까지 실제 렌더 검사가 통과했다. 측정 도구는 4초씩 네 구간을 실행해 프레임과 저장·복원 결과를 출력했다. 프레임 표본은 구간별 4~6개이므로 형식·동작 확인용이다. 로그는 `/workspace/task1-godot-4.8-linux-render-smoke.jsonl`에 있다.
- `/workspace/task1-godot-4.8-acceptance.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import --quit`을 실행했다. `phase_one`, `phase_four_operator`, `equipment_work`, `guided_training`, `task_exam`, `task_faults`, `task_records` 일곱 검사가 통과했다. [백업 복구 통합 검사](godot-simulator/tests/equipment_work.gd)
- 다음은 Windows·UHD 770에서 실제 앱과 프레임 시간 p95를 확인하고, 기구별 외형을 실물과 대조하는 작업이다. 학교 PC의 1280×720 33.3ms 목표는 미측정이다. [개발 계획](DEVELOPMENT_PLAN.md#html-기능-대조)


## 37. 로봇 제어기의 뒤집힌 설치와 오른쪽 배선 면

- 학교 실습 사진과 제공된 두산로보틱스 M0609 제품 스크린샷을 대조했다. 검은 프레임은 제품의 하부 받침이며 실제 실습에서는 제어기 전체를 뒤집어 설치해 위에 온다. 은색 외함 오른쪽의 열쇠구멍은 배선 면을 가리는 덮개에 있다. 학교 실습 구성에서는 이 덮개를 열어 두므로 장착 옆면에서 드러난 내부를 기본으로 보여 준다. [실물 대조 기록](docs/godot-hardware-reference.md#첫-작업--로봇-제어기)
- 외함 안으로 들어간 녹색 단자대, 중앙 금속 보호판, 하단 포트·배선, 표시등과 접힌 노란 케이블 태그를 업데이트했다. 앞·뒤의 작은 타공은 색과 노멀 맵을 사용한다. 오른쪽 열쇠 덮개는 별도 3D 형상이며, `9 → G`로 바깥 가림판을 숨긴 다음 `K`로 제품의 덮개가 닫힌 외형을 잠시 확인할 수 있다. 구역을 나가면 설치 사진과 같은 열린 상태로 돌아간다. [모델 생성](godot-simulator/tools/model_controller.py) · [작업실 조작](godot-simulator/scripts/workshop_room.gd)
- 기존 17,445개 대비 18,705개 삼각형이다. 덮개와 열린 배선 면은 한 번에 한쪽만 표시한다. 제품 사진은 배치와 외형 대조에 사용했으며, 케이스 실제 치수·개별 포트 사양·힌지 구조는 미확인이다. Windows·UHD 770의 실제 성능은 미측정이다. 원격 `main` 확인 기준은 `c016d123aff5c46ad0399571e5ef651e56e96563`이다.


## 38. 로봇 제어기 내부 개구부와 배선판 깊이

- 사용자 설명에 맞춰 열린 오른쪽 개구부가 제어기 반대편 안벽 가까이까지 이어지게 내부 금속판과 배선 경로를 다시 만들었다. 녹색 단자대·금속 보호판·하단 포트는 반대편 쪽 배선판에 붙이고, 케이블은 그 위치에서 오른쪽 개구부로 이어진다. 검은 받침이 위에 오는 뒤집힌 설치와 기본 열린 상태를 사용하며 `9 → G → K`로 열쇠 덮개 외형을 확인한다. [Blender 제작기](godot-simulator/tools/model_controller.py) · [조작 안내](godot-simulator/README.md#로봇-제어기)
- 내보낸 GLB의 개구부를 향해 광선을 쏴 표면 위치를 검증했다. 모델의 오른쪽 개구부에서 중앙 금속판까지 약 206 mm, 배선판까지 약 223 mm다. 이 깊이는 모형 계산값이며 실물은 아직 실측하지 않았다. 원격 `main` 확인 기준은 `c016d123aff5c46ad0399571e5ef651e56e96563`이다.
- 제어기 GLB는 19,121개 삼각형이다. 케이스 치수·개별 포트 사양·학교 PC 렌더 성능은 실물 자료와 실측이 남아 있다.
- `/workspace/task1-godot-4.8-controller-depth.zip`을 새 폴더에 풀어 Godot 4.8에서 가져왔다. Linux Compatibility 1280×720에서 같은 각도의 기존·수정 외형, 확대 내부, 열쇠 덮개를 렌더링했고 `tests/phase_two.gd`의 구역 전환·가림판·덮개 표시 검사도 통과했다. [사선에서 본 내부](docs/images/godot-controller-deep-bay.png) · [내부 확대](docs/images/godot-controller-deep-bay-close.png) · [열쇠 덮개](docs/images/godot-controller-keyed-cover.png)


## 39. 제어기 앞 가림판 제거와 옆면 레일 중앙 배치

- 사용자 스크린샷에서 제어기 앞을 가리던 작업대 바깥판의 모델·충돌체·표기와 `G` 조작을 제거했다. `9`에서 장착 옆면을 열고 `K`로 제어기 자체의 열쇠 덮개를 확인한다. [작업실 모델](godot-simulator/scripts/workshop_room.gd) · [화면 조작](godot-simulator/scripts/workshop.gd)
- 옆면 레일과 완성 제어판은 작업대의 가로 중심을 공유한다. 기존 장착 높이에서 세로 지지대의 중심이 클램프 네 곳의 가로 위치와 일치하도록 가로 레일까지 맞췄다. 기존 저장은 장착 단계에 따라 새 위치에서 표시된다. 시작 시 로컬과 원격 `main`의 기준 SHA는 `c016d123aff5c46ad0399571e5ef651e56e96563`이다. [철판 위치 전환](godot-simulator/scripts/device_inspection.gd)
- `/workspace/task1-godot-4.8-centered-rails.zip`을 새 폴더에 풀어 Godot 4.8 가져오기와 `phase_two`, `equipment_work`를 통과했다. 가림판 제거, 작업대 중앙 정렬, 장착 후 클램프 네 개, 기존 저장 복원을 검사했다.
- Godot 4.8 Linux Compatibility 1280×720에서 장착 전과 장착 후를 같은 각도로 렌더링해 제어기 앞 가림판이 제거되고 철판이 옆면 중앙에 고정되는 것을 확인했다. [레일 배치](docs/images/godot-centered-mounting-rails.png) · [철판 장착](docs/images/godot-centered-mounted-panel.png)

## 40. 옆면 레일과 철판의 앞뒤 위치 수정

- 사용자 설명에 맞춰 레일과 장착 철판의 좌우 위치를 작업대 오른쪽의 원래 자리로 복원했다. 앞뒤로는 작업대 안쪽으로 옮겨 상판 중앙에서 앞쪽으로 약 12 cm 떨어진 자리에 철판이 놓이도록 했다. 12 cm는 모형에서 정한 거리다. 고정 클램프 네 곳과 장착 옆면 시점을 함께 맞췄다. [작업실 배치](godot-simulator/scripts/workshop_room.gd)
- `/workspace/task1-godot-4.8-rail-depth.zip`을 새 폴더에 풀어 Godot 4.8로 가져왔다. `phase_two`와 `equipment_work`에서 레일 위치, 철판과 클램프 네 곳의 정렬, 기존 저장 복원을 확인했다.
- Linux Compatibility 1280×720에서 작업대 앞쪽 아래를 비스듬히 보는 같은 각도로 렌더링해 장착 전후를 확인했다. [레일 위치](docs/images/godot-recessed-mounting-rails.png) · [철판 장착](docs/images/godot-recessed-mounted-panel.png)

## 41. 제어판 고정 클램프와 상판의 겹침 수정

- 철판을 작업대 깊이 방향으로 옮긴 뒤에도 장착 높이가 그대로여서 상단 클램프 두 개가 로봇 상판 안으로 들어갔다. 철판과 클램프를 50 mm 내렸다. 철판 윗변 기준은 모형에서 상판 밑면보다 12 mm 아래다. 세로 지지대는 상판 밑면부터 아래쪽 클램프보다 40 mm 아래까지 닿고, 가로 레일도 철판과 함께 내렸다. 좌우·앞뒤 좌표와 네 체결 위치의 철판 기준 좌표는 유지했다. [장착부 코드](godot-simulator/scripts/workshop_room.gd)
- 기존 프로젝트에서 상단 두 클램프가 상판 밑면을 넘는 것을 재현했다. `/workspace/task1-godot-4.8-clamp-clearance.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import --quit`을 실행했다. `phase_two`와 `equipment_work`를 통과했고, 철판과 클램프 네 개의 형상이 상판 아래에 있는지, 네 지점에서 장착할 수 있는지, 장착 상태를 저장하고 복원할 수 있는지 확인했다. [장착 회귀 검사](godot-simulator/tests/equipment_work.gd)
- Godot 4.8의 Linux Compatibility 렌더에서 체결된 네 개를 확인하고, 상단 클램프와 상판 사이의 간격을 아래쪽에서 확대해 확인했다. [전체 장착 화면](docs/images/godot-clamp-clearance.png) · [상단 클램프 확대](docs/images/godot-clamp-clearance-close.png)

## 42. 작업실 바닥 표시의 그리기 요청 줄이기

- 바닥 줄눈 9개, 준비 구역 테두리 4개, 통로 점선 8개를 재질별 MultiMesh 3개로 묶었다. 바닥 충돌체와 준비·운반에 쓰는 배치 영역은 기존 바닥 표면을 사용한다. [작업실 코드](godot-simulator/scripts/workshop_room.gd)
- Godot 4.8 Linux Compatibility, Mesa llvmpipe, 1280×720에서 같은 카메라로 비교했다. 프레임의 총 그리기 요청은 전체 작업실 610→570, 준비 바닥 377→343, 장착 옆면 412→394였다. 캡처에서 준비 구역 테두리·줄눈·통로 점선의 위치와 가독성을 확인했다. 학교 UHD 770의 프레임 시간은 실측이 남아 있다. [Windows 성능 측정 절차](godot-simulator/README.md#windows에서-성능-측정)
- `/workspace/task1-godot-4.8-floor-rendering.zip`을 새 폴더에 풀어 Godot 4.8의 `--headless --editor --import --quit` 뒤 `tests/phase_two.gd`를 통과했다. 바닥·나무판·책상 배치와 시점 전환을 검사했다. [작업실 회귀 검사](godot-simulator/tests/phase_two.gd)

## 43. 작업실 UI와 공통 테마 개선

- 상단에 작업과 실습 메뉴를 묶고 각 버튼에 단축키를 별도로 표시했다. 고장과 선 따기는 상단에서도 열 수 있다. 하단은 구역·1인칭 전환에 쓰고, 준비 패널에는 6개 재료 그룹의 배치 진행률과 시간, 선택 상태를 표시한다. [작업실 화면](docs/images/godot-workshop-interface.png)
- 짙은 청회색 배경과 청록색 선택 표시를 공통 테마로 만들었다. 배선 실습·기구 보기·HMI 조립·동작 검사·도면·실습 메뉴에 적용했다. HMI 재료 목록은 두 열로 줄여 견출지 선택 중에도 하단 조작과 안내가 720p 화면 안에 들어오게 했다. [공통 테마](godot-simulator/scripts/workshop_theme.gd) · [HMI 조립 화면](docs/images/godot-hmi-interface.png)
- `/workspace/task1-godot-4.8-ui.zip`의 새 복사본을 Godot 4.8에서 가져오고 `phase_one`, `phase_two`, `phase_four_operator`를 통과했다. UI 작업본에서 `equipment_work`, `guided_training`, `task_exam`, `task_faults`, `task_records`도 통과했다. Linux Compatibility 1280×720에서 작업실·배선 책상·기구·HMI 조립·동작 검사·연습 메뉴를 렌더링했다. [HMI 화면 범위 검사](godot-simulator/tests/phase_four_operator.gd)
- 가로 1080px 창에서도 상하단 메뉴 배치와 준비 버튼 클릭·진행 표시를 확인했다. Windows 실기 렌더는 후속 확인 대상이다.

## 44. 기존 1과제 HTML 기준 작업 화면

- 웹의 `index.html`에서 여섯 단계, 공구 아이콘, 좌우 패널 배치와 기본 밝은 테마를 대조했다. Godot 작업실에 회색 계열 패널과 노란 선택 표시, 상단 단계·공구·시간·실수, 왼쪽 재료함과 오른쪽 할 일을 배치했다. 두 패널은 가장자리 화살표로 접고 펼친다. 기존 HTML 저장소의 공구 벡터를 PNG로 변환해 Godot에서 사용한다. [기준 HTML](index.html) · [Godot 화면](docs/images/godot-html-workspace.png)
- 오른쪽 단계 진행은 준비·조립·배선·검사·마무리의 현재 상태를 읽는다. 상단 공구는 기존 Godot 작업 조작을 호출하고, 현재 사용할 수 있는 단계에서 활성화된다. 회로도·배선 목록·단자 검색과 모드 메뉴를 상단에 배치하고, 3D 구역과 1인칭은 하단 바에 배치했다. [작업실 HUD](godot-simulator/scripts/workshop.gd) · [할 일 목록](godot-simulator/scripts/workshop_checklist.gd)
- 새 상단 공구 줄과 겹치던 헬리컬 밴드의 시작점이 중앙 작업 영역에 들어오도록 전체 배선 시점을 보정했다. 동작 검사 패널은 고정 높이에서 스크롤되며 하단 상태 줄에서도 조작 안내를 볼 수 있다. [동작 검사 화면](godot-simulator/scripts/equipment_check.gd)
- `/workspace/task1-godot-4.8-html-ui.zip`을 새 폴더에 풀어 Godot 4.8 가져오기, `phase_two`, `phase_four_operator`, `equipment_work`를 통과했다. Linux Compatibility 1280×720에서 좌우 패널 접기·펴기, 상단의 HMI·덕트·배선 이동과 빨간 펜 선택을 클릭으로 확인했다. [배선 화면](docs/images/godot-html-wiring.png)

## 45. 숫자키와 휠로 고르는 하단 슬롯

- 상단을 한 줄로 줄이고 공구 줄을 하단의 9개 사각 슬롯으로 옮겼다. 재료함과 할 일은 접힌 상태로 시작한다. 준비·운반·조작판·제어판·배선에 맞는 재료와 공구가 표시되며, 선택해도 장착·가공은 기존 작업 위치에서 직접 진행한다. [작업실 화면](docs/images/godot-workshop-hotbar.png) · [제어판 작업 화면](docs/images/godot-panel-hotbar.png)
- `1`~`9`·숫자패드·클릭으로 슬롯을 고른다. 3D 화면의 휠은 사용 가능 슬롯만 순환하고, 정밀 작업 확대·축소는 `Ctrl+휠`이다. HMI에서 `Q`로 본체와 고정 부품을 바꾼다. 기존 구역 전환은 **보기**와 `Alt+0`, `Alt+6`~`Alt+9`로 옮겼다. 배선 책상과 기구 해설은 전용 시점 키를 사용한다. [슬롯 코드](godot-simulator/scripts/workshop_hotbar.gd) · [조작 안내](godot-simulator/README.md#실습실-조작)
- `/workspace/task1-godot-4.8-hotbar.zip`을 새 폴더에 풀어 Godot 4.8 가져오기 뒤 `phase_two`, `phase_three`, `phase_four_operator`, `equipment_work`를 통과했다. Linux Compatibility 1280×720에서 숫자키로 나무판·빨간 펜·은색 링을 선택하고, 휠로 자를 고를 때 카메라 배율이 유지되는 것을 확인했다.

## 46. 실행 피드백 반영

- 이전 ZIP에서 전체 작업실 시점으로 나무판의 놓을 자리를 찍으면 `SouthBoundary`가 충돌로 반환되는 것을 재현했다. 보이지 않는 남쪽·서쪽 경계를 이동 전용 레이어로 옮겼다. 준비 중에는 추천 슬롯과 목적지를 바로 표시한다. [작업실 배치](godot-simulator/scripts/workshop_room.gd) · [준비 단계](godot-simulator/scripts/workshop_preparation.gd)
- 상단 단계는 실제 작업 상태를 따라간다. 가공이 끝나면 책상으로 옮기기, 기구 설치 후 배선 시작, 검사 뒤 외부선 분리와 옆면 운반 버튼을 순서에 맞춰 노출한다. 장착 뒤 슬롯 위에 클램프 진행 수를 표시한다. [진행 표시](godot-simulator/scripts/workshop.gd) · [철판 이동 조건](godot-simulator/scripts/panel_work.gd)
- HMI 슬롯 페이지를 바꿔도 들고 있는 부품 이름과 남은 수량을 표시하고, HMI를 집으면 사각 개구부를 표시한다. 드릴 작업 중 장갑 상태, 배선 삽입·체결 수, 선택 단자의 체결 여부를 표시한다. 배선 슬롯 변경은 시점을 유지한다. 배선 시점 전환은 하단 버튼을 사용한다. 회로도 크기는 두 가지이며 제목 줄까지 접을 수 있다. HMI 뒷면 작업 때는 가리는 지지대의 그림을 숨긴다. [배선 입력](godot-simulator/scripts/equipment_check.gd) · [회로도](godot-simulator/scripts/wiring_drawing.gd)
- 전선을 움직일 때 미리보기 메시 생성을 최대 초당 30회로 제한하고, 변화가 0.15mm 미만인 전선의 이전 메시를 재사용한다. 이번 버전의 UHD 770 성능은 재측정하지 않았다. 개선 전 사용자 제공 기준은 전선 이동 p95 30.08ms, 저장·복원 최대 54.09ms였다. [측정 조건과 후속 비교](DEVELOPMENT_PLAN.md#8-최적화와-검증-전략)
- `/workspace/task1-godot-4.8-feedback.zip`을 새 폴더에서 가져와 `phase_two`, `phase_four_operator`, `equipment_work`, `guided_training`, `task_exam`을 통과했다. Linux Compatibility 1280×720에서 첫 화면 배치 클릭, HMI 슬롯 페이지 전환, 회로도 접기를 확인했다. [준비 안내](docs/images/godot-feedback-preparation.png) · [배선 진행과 단자 상태](docs/images/godot-feedback-wiring.png)

## 47. 작업실과 기구의 재질 및 형상 개선

- 바닥에 콘크리트 결을 넣고 벽 하단과 창틀, 목재 책상, 나무판의 합판 단면을 다듬었다. 작업대와 장착 레일의 알루미늄 프로파일은 실제로 들어간 T홈을 가진 단면 메시로 바꿨다. 다리 연결판과 육각 볼트를 추가했다. 기존 작업 표면의 높이와 장착 좌표를 사용한다. [작업실](docs/images/godot-finish-workshop.png) · [장착 옆면](docs/images/godot-finish-mounted.png)
- 조작판의 유리·브러시 금속, 제어기의 은색 외함·검은 프레임, PLC와 위치결정카드의 수지 외함·금속 나사, 제어판의 아연도금 철판, 컨베이어 벨트의 재질을 조정했다. 기구의 기하 형상, 단자 ID, 조립 및 저장 로직에는 기존 데이터를 사용한다. [HMI](docs/images/godot-finish-hmi.png) · [PLC와 위치결정카드](docs/images/godot-finish-plc.png)
- 반복 텍스처에 밉맵을 만들고 재질과 프로파일 메시를 공유한다. 기존 한 개의 그림자 조명과 저해상도 반사 환경을 사용한다. 텍스처는 [생성 스크립트](godot-simulator/tools/build_surface_textures.py)로 재생성할 수 있다.
- Godot 4.8 Linux Compatibility, Mesa llvmpipe에서 1280×720으로 수정 전후 같은 카메라를 렌더링했다. 전체 그리기 요청 수는 작업실 512→509, 장착 옆면 1264→1260, HMI 332→338, PLC 408→408이었다. 실제 T홈과 체결 볼트의 형상을 추가해 작업실 전체의 프리미티브는 69,460→75,244였다. 학교 UHD 770의 프레임 시간은 후속 실측 항목이다.
- `/workspace/task1-godot-4.8-graphics.zip`의 프로젝트를 새 폴더에 풀어 Godot 4.8로 가져왔다. `phase_two`, `phase_three`, `phase_four_operator`, `equipment_work`를 통과했다. ZIP에는 720p 캡처 네 장도 포함했다.

## 48. Sculta로 PLC·위치결정카드 제작

- `/workspace/sculta`의 v0.5.1 커밋 `6b63c23`에 들어 있는 Node/WASM CLI에서 새 모델을 생성했다. 사용자 사진과 닫힌 외형 실측 130×60×65mm를 사용했다. PLC 110mm, 카드 20mm 폭의 분할과 나머지 세부 치수는 사진 기반 추정이다. [모델 원본](godot-simulator/experiments/sculta/plc_set.sculta)
- 위·아래 단자 덮개, 십자 홈이 있는 나사, 외함 방열구, 명판과 표시창, 오른쪽 카드 커넥터를 모델링했다. 닫힘과 열림을 같은 원본에서 `eval --strict --scene`으로 내보내고 Sculta 렌더를 확인했다. 엄격 검사를 통과했으며 시각 검사에서 얇은 번호 인쇄 메시 4개에 경고가 남았다. [렌더 및 재생성 명령](godot-simulator/experiments/sculta/README.md)
- Godot 4.8의 격리 프로젝트에서 GLB 두 개를 가져와 인스턴스화했다. 닫힌 모델의 축별 크기는 X 130mm, Y 65mm, Z 60mm, 열린 모델의 높이는 77.34mm였다. 각 인스턴스에서 나사 48개와 카드 접점 40개를 확인했다. 실습 장면 연결과 UHD 770 측정은 후속 통합 범위다.
- 모델과 원본, 렌더를 `/workspace/sculta-plc-sample.zip`으로 묶고 압축 무결성을 확인했다.
- 기존 Blender GLB와 Sculta GLB를 같은 Godot 4.8 장면에 올려 좌우 카메라·배율·조명을 맞췄다. 위 행은 덮개 닫힘, 아래 행은 열림이다. [두 모델 비교 이미지](docs/images/godot-plc-blender-sculta.png)

## 49. Sculta PLC 외형과 인쇄 품질 개선

- 초기 비교에서 Sculta의 입체 글자가 작은 화면에서 깨져 보였고, 닫힌 덮개 옆으로 단자 나사가 보였다. 모델명, 상태 표시와 단자 번호를 UV 텍스처로 전환했다. 글자가 들어간 텍스처는 GLB에 포함된다. Sculta 형상에는 덮개 끝의 접힘, 덮개 안쪽 보강 리브, 통신 덮개 손잡이 홈, 방열구와 커넥터 가이드를 넣었다. 플라스틱 외함, 은색 접점, 나사의 색과 반사도 조정했다. [Sculta 원본](godot-simulator/experiments/sculta/plc_set.sculta) · [재생성 스크립트](godot-simulator/experiments/sculta/build_plc.py)
- 두 GLB 모두 Sculta 엄격·시각 검사를 통과했다. Godot 4.8에서 닫힌 상태의 외곽 130×60×65mm, 열린 상태 높이 약 77.61mm, 나사 48개와 카드 접점 40개를 확인했다. Linux Compatibility에서 기존 Blender 자산과 정리한 Sculta 자산을 같은 카메라와 조명으로 네 장 렌더링했다. 실습용 자산 통합과 UHD 770 측정은 후속 범위다. [최종 비교 이미지](docs/images/godot-plc-blender-sculta.png)
- 소스, 열린·닫힌 GLB와 렌더, 비교 이미지를 `/workspace/sculta-plc-refined.zip`에 묶었다.

## 50. Sculta 제어판 외형의 실습 적용

- PLC·위치결정카드의 개선본을 별도 실습용 GLB로 연결했다. 닫힌 외곽 치수 130×60×65mm와 덮개·통신 포트 조작을 유지하기 위해 기존 단자 접점에 맞춰 나사 위치를 조정하고, 독립 모델과 덮개 메시를 구성했다. [실습용 PLC 구성](godot-simulator/tools/build_sculta_plc.py) · [기구 연결](godot-simulator/scripts/device_inspection.gd)
- 서보 드라이브의 전면 디스플레이·커넥터·방열부와 24V 전원공급기의 통풍구·투명 단자 가드·십자 나사를 Sculta로 제작했다. Blender의 스크립트 배치는 명판과 메시 합치기에 사용한다. Godot 재질은 도색 플라스틱과 금속을 구분한다. [서보 원본](godot-simulator/experiments/sculta/servo.sculta) · [전원공급기 원본](godot-simulator/tools/sculta/smps.sculta) · [빌드 스크립트](godot-simulator/tools/sculta/build_devices.py)
- 500·575mm DIN 레일에 실제 슬롯과 가공 구멍을 넣고 덕트에 무광 재질을 적용했다. 레일의 치수, 외곽 좌표, 가공 구멍과 슬롯은 대상 메시를 검사한다. [레일 원본](godot-simulator/experiments/sculta/din_rail.sculta) · [회귀 검사](godot-simulator/tests/phase_three.gd)
- 격리 복사본을 Godot 4.8에 가져와 `phase_two`, `phase_three`, `equipment_work`에 통과했다. Linux Compatibility 1280×720에서 같은 카메라로 실제 장면을 비교했다. 제어판 전체의 그리기 요청은 606→628, 프리미티브는 404,104→376,358이었다. UHD 770 프레임 시간은 실측이 남아 있다. [실습 화면 비교](docs/images/godot-sculta-catalog-comparison.png)
- `/workspace/task1-godot-4.8-sculta.zip`에 Godot 프로젝트와 이번 렌더를 묶고 ZIP 무결성을 확인했다.

## 51. GitHub 다운로드 안내

- Sculta까지 반영한 Godot 4.8 프로젝트 ZIP을 `downloads/task1-godot-4.8-latest.zip`에 두고, 저장소 README 맨 위와 다운로드 안내에 직접 받기 링크를 추가했다. [다운로드 모음](downloads/README.md)
- ZIP 무결성과 `godot-simulator/project.godot` 포함을 확인했다. 해당 프로젝트는 커밋 `9fb38f8`의 Godot 실습실을 기준으로 한다. 기존 2D 웹과 Windows 설치판 링크를 다운로드 안내에서 구분한다.
- 저장소 README와 다운로드 안내에 Godot 4.8 공식 Windows 64비트 일반판과 다른 운영체제 링크를 추가했다. 공식 릴리스 페이지와 Windows ZIP 파일명을 확인했다. [Godot 4.8 공식 배포](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable)

## TB 40P 단자대 외형

- 기존 10P·20P 사진 기반 자료를 40P에 적용했다. 검정 절연 칸막이, 황동 받침, 은색 조임판과 십자 나사, 1~40번 견출지와 기존 과제 기호를 모델에 넣었다. 기존 348×42mm 외곽, 8.6mm 피치, 위·아래 80개 접점과 전선 입구 좌표를 사용한다. 학교 40P의 정확한 모델명과 높이·깊이는 실물 자료로 대조할 항목이다. [기존 참고 화면](https://github.com/leemangi0923/HTML/blob/main/docs/operator-terminal-depth.md)
- `godot-simulator/tools/model_catalog.py -- tb`로 메시를 생성했다. `device_inspection.gd`에서 메시에 들어간 견출지를 표시하고 `panel_work.gd`에서 기존 보호 커버 공구를 새 투명 커버 메시에 연결했다.
- Godot 4.8 Linux Compatibility 1280×720에서 덮개를 벗긴 화면, 덮개를 씌운 화면과 입구 확대를 확인했다. `tests/phase_three.gd`의 나사 정면 접근과 전선 입구 80점 검사, `tests/equipment_work.gd`의 보호 커버·배선 검사가 통과했다. [Godot 실행 화면](docs/images/godot-tb40p.jpg)
- 최신 다운로드 ZIP과 안내를 갱신한다. 다음 외형 대조 후보는 릴레이와 소켓이다. [최신 다운로드](downloads/README.md)

## 릴레이와 14핀 소켓 외형

- 기존 웹에 기록된 KACON HR705-4PL·KOINO KH-RS-14M 자료를 바탕으로 투명 케이스, 구리 코일, 내부 접점과 탈착 핀을 구성했다. 빈 소켓의 14개 슬롯, 소켓 번호, 은색 나사와 전선 입구는 별도 메시로 모델링했다. 학교 장비의 높이와 핀 홈 실측은 남아 있다.
- `godot-simulator/tools/model_catalog.py -- relay`로 카탈로그 모델을 생성했다. `device_inspection.gd`에서 R1~R6 표기를 탈착되는 모듈에 붙였다. 31×75mm 배치와 14개 과제 단자 좌표는 그대로 사용한다.
- Godot 4.8 Linux Compatibility에서 삽입 상태, 빈 소켓과 소켓 정면을 비교했다. `phase_three.gd`의 나사 정면 접근·전선 입구, `equipment_work.gd`의 분리·재삽입 및 기존 배선 검사가 통과했다. [실제 게임 화면](docs/images/godot-relay-socket.jpg)
- 최신 ZIP과 다운로드 안내에 반영한다. [최신 다운로드](downloads/README.md)

## 타이머와 8핀 소켓 외형

- 기존 웹의 한영넉스 T38N과 KOINO KH-TDR-R8 자료를 바탕으로 베이지 케이스, 0~10초 눈금과 손잡이, UP·ON 표시창, 초 단위 선택부를 모델링했다. 외형의 눈금은 기존 웹에서 사용한 10 RANGE를 참고했으며, 실습 시간은 기존 동작 검사 입력으로 설정한다.
- `godot-simulator/tools/model_catalog.py -- timer`로 타이머 세트 메시를 만들었다. 모듈을 분리하면 소켓의 원형 8핀 접점, 가운데 키 홈, 파란 고정 클립이 드러난다. 40×72mm 배치와 과제 단자 8개의 ID 및 좌표를 사용한다.
- Godot 4.8 Linux Compatibility 1280×720에서 장착·분리와 소켓 정면을 확인했다. `tests/phase_three.gd`의 나사·전선 입구 접근과 `tests/equipment_work.gd`의 타이머 탈착·기존 배선 검사를 통과했다. 학교 장비의 정확한 모델 접미사와 치수는 실측 대조 항목이다. [실제 게임 화면](docs/images/godot-timer-socket.jpg)
- 최신 다운로드 ZIP과 안내를 갱신한다. [최신 다운로드](downloads/README.md)

## 퓨즈와 2극 홀더 외형

- 기존 웹의 2극 홀더를 기준으로 30mm 유리관, 금속 캡, 내부 퓨즈선, 투명 캐리어와 고정 클립을 모델링했다. FS1은 5A, FS2는 3A가 캐리어에 표시되며, 극마다 유리관과 캐리어를 함께 탈착한다. 실제 제조사와 홀더 세부 치수는 실물 대조가 남아 있다.
- `godot-simulator/tools/model_catalog.py -- fuse`에서 장착·분리용 모델을 만들고 `device_inspection.gd`에서 정격 표기를 캐리어의 자식으로 붙였다. 36×80mm 외곽과 단자 ID·배선 좌표는 기존 카탈로그와 같다.
- Godot 4.8 Linux Compatibility 1280×720에서 두 극 장착, 한 극 분리, 두 극 분리 상태를 캡처했다. `phase_three.gd`로 나사·전선 입구 접근을, `task_faults.gd`로 5A 고장 퓨즈의 표시·탈착·교체와 회로 복구를 확인했다. [실제 게임 화면](docs/images/godot-fuse-holder.jpg)
- 최신 다운로드 ZIP과 안내를 갱신한다. [최신 다운로드](downloads/README.md)
