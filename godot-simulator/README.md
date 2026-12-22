# 1과제 3D 실습실

Godot 4.8 정식 일반판에서 [project.godot](project.godot)을 가져오고 **F5**로 실행하세요. 배선 책상, 가공·준비 바닥, 로봇 상판, 장착 옆면을 한 작업실에서 이동할 수 있습니다.

![Godot 2단계 작업실 전체 화면](../docs/images/godot-stage2-overview.png)

[1인칭에서 본 배선 책상](../docs/images/godot-stage2-walk.png) · [연습 도면 창](../docs/images/godot-stage2-drawing.png) · [나무판 위 컨베이어](../docs/images/godot-stage2-floor.png)

## 실습실 조작

| 조작 | 기능 |
| --- | --- |
| `0`, `6`~`9` 또는 아래쪽 구역 버튼 | 전체, 배선 책상, 준비 바닥, 로봇 상판, 장착 옆면을 봅니다. |
| 오른쪽 버튼 드래그, 가운데 버튼 드래그, 휠 | 시점을 회전하고, 이동하고, 확대합니다. |
| `Tab`, `WASD`, 마우스, `C` | 1인칭으로 전환하고 걷고 둘러보고 앉거나 일어납니다. 배선 책상 가까이에서 작업판을 보고 `E`를 누르면 정밀 보기로 들어갑니다. |
| `V` | 연습 도면을 엽니다. 제목을 끌어 창을 옮기고, 도면 안에서 드래그하거나 휠을 굴려 내용을 살펴봅니다. |
| `G` | 장착 옆면의 제어기 가림판을 숨기거나 복구합니다. 구역을 전환하면 복구됩니다. |
| `R` | 재료나 내려놓을 표면을 가리킨 뒤 집거나 놓습니다. 1인칭에서는 화면 가운데 조준점을 씁니다. |
| `Esc`, `Z` | 들고 있는 재료를 원위치로 돌리거나 직전에 내려놓은 재료를 되돌립니다. `Esc`는 열려 있는 도면을 닫거나 1인칭에서 이전 보기로도 돌아갑니다. |

연습 철판, 전원 케이블 모형, 컨베이어 모형을 집을 수 있습니다. 재료를 든 상태에서도 구역과 시점을 바꿀 수 있습니다. 내려놓을 때 표면 안에 재료 전체가 들어가야 하며 다른 물체와 겹치면 배치가 막힙니다. 전원 케이블과 컨베이어는 **배선 책상, 바닥, 준비 나무판**에 둘 수 있습니다. 컨베이어는 로봇 상판에도 둡니다.

## 제어판 기구 확인

**`B`**로 760×600mm 제어판 기구 보기를 엽니다. 19개 기구 중 하나를 목록에서 고르거나 화면에서 두 번 눌러 확대하세요. 나사 또는 커넥터를 눌러 단자 ID와 표시 문자를 확인할 수 있습니다.

- **`1`~`3`** 사선·상단·낮은 시점, **`T`** 제어판 90도 회전, **`F`** 선택 단자의 전선 입구와 공구 방향 표시
- **`B` 또는 `Esc`** 이전 화면으로 돌아가기. 배선 책상에서 작업하던 상태가 이어집니다.

![Godot 제어판 기구 보기](../docs/images/godot-stage3-panel.png)

[PLC 단자 확대](../docs/images/godot-stage3-plc.png) · [서보 커넥터](../docs/images/godot-stage3-servo.png) · [릴레이 소켓](../docs/images/godot-stage3-relay.png)

제어판 위 배열과 단자 평면 좌표는 기존 구 Godot·웹 자료에서 가져왔습니다. 높이·입구 깊이·공구 축은 검증용 치수입니다. PLC 외함은 XBC-DR32H 사진 반영 기록을 참조했고 단자 ID는 기존 실습 자료를 사용했습니다. [사진 출처와 차이](../docs/photo-hardware.md)

## 배선 책상

- `1` 사선, `2` 상단, `3` 정면, `4` 단자대 확대, `5` 릴레이 확대를 사용합니다.
- TB.1.t와 R1.13의 나사를 각각 눌러 선택하고 `E`로 전선 끝을 끼웁니다. `F`로 나사를 조이거나 풀고, 풀린 끝을 `X`로 뺍니다.
- 양끝을 조이면 TB.1.b와 R1.13 사이 도통이 확인됩니다. 양끝을 끼운 상태에서 Shift+왼쪽 드래그로 선을 정리하고 `Z`로 되돌립니다.
- `S`로 배선을 저장하고 `L`로 불러옵니다. 기존 `user://phase-one.json`을 이어서 쓰며 정상본 변경 시 `.bak`에 이전 버전을 보관합니다. 운반 재료 위치는 현재 실행 중에만 유지합니다.

[1단계 릴레이 확대](../docs/images/godot-stage1-relay.png) · [개발 계획](../DEVELOPMENT_PLAN.md)

## 개발과 확인

검사 명령을 실행하기 전에 `godot --version`으로 4.8 정식판이 선택됐는지 확인하세요. 4.6.3에서 만든 배선 저장 파일은 4.8에서 이어서 열 수 있습니다. [Godot 4.8 정식판](https://github.com/godotengine/godot-builds/releases/tag/4.8-stable)

```sh
# 저장소 루트에서 실행
godot --headless --editor --path godot-simulator --import
godot --headless --path godot-simulator --fixed-fps 60 --script tests/phase_three.gd -- --fresh
godot --headless --path godot-simulator --fixed-fps 60 --script tests/phase_two.gd -- --fresh
godot --headless --path godot-simulator --script tests/phase_one.gd -- --fresh
```

그래픽 환경에서 3단계 캡처 경로는 `TASK3_CAPTURE_PREFIX`로 지정합니다. `TASK2_CAPTURE_PREFIX`에 절대 경로 접두사를 지정하고 2단계 검사에서 `--headless`를 제외하면 화면을 저장합니다. 1단계 검사는 `TASK1_CAPTURE_PREFIX`와 별도 파일 슬롯을 사용합니다.

작업실과 기구 치수, HMI·제어기·컨베이어 외형은 배치와 조작용 잠정 모델입니다. 도면 창에 표시한 연결은 한 가닥 도통 연습용입니다. 학교 실측, 기구별 조립, 다중 배선, UHD 770 실기는 후속 검증 대상입니다.

1단계 작업대 GLB는 Blender 4.3.2로 다시 만들 수 있습니다. [단자 위치 데이터](data/bench.json)

```sh
blender -b --factory-startup --python-exit-code 1 --python godot-simulator/tools/model_workbench.py
```

제어판 기구 데이터와 GLB를 다시 생성할 때는 저장소 루트에서 실행합니다.

```sh
python3 godot-simulator/tools/prepare_device_catalog.py
blender -b --factory-startup --python-exit-code 1 --python godot-simulator/tools/model_catalog.py
```

[기구 데이터](data/device_catalog.json)는 장착 위치, 모델 종류, 외형 출처, 단자 ID, 표시 문자, 접촉 위치와 입구, 접근 방향을 mm 기준으로 기록합니다. 19개 모델 배치에는 PLC와 위치결정 카드가 각각 렌더링되며, 기존 작업 순서에서 준비할 때는 한 묶음입니다.
