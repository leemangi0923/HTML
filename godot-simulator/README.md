# 1과제 3D 작업대

Godot 4.6.3 일반판의 Compatibility 렌더러로 만든 첫 배선 실습 장면입니다. Godot 프로젝트 관리자에서 [project.godot](project.godot)을 가져오고 F5로 실행하세요.

- **시점**은 1 사선, 2 상단, 3 정면, 4 단자대, 5 릴레이입니다. 오른쪽 버튼 드래그로 회전하고 가운데 버튼 드래그로 이동합니다. 휠로 확대합니다.
- **배선**은 TB.1.t와 R1.13의 나사를 각각 눌러 선택한 후 E로 끝을 끼웁니다. F로 나사를 조이거나 풉니다. 풀린 끝을 X로 뺍니다.
- **도통**은 두 끝을 모두 조이면 TB.1.b와 R1.13 사이에서 확인됩니다. 두 끝을 끼운 상태에서 Shift+왼쪽 드래그로 선 중간을 옮기고 Z로 되돌립니다.
- **저장**은 S, 불러오기는 L입니다. 사용자 작업은 Godot의 `user://phase-one.json`에 저장됩니다. 다음 저장 시 이전 정상본을 `.bak`에 보관합니다. 앱을 다시 실행하면 정상 저장을 읽습니다.

기구의 평면 단자 위치는 기존 자료를 참고했습니다. 소켓 높이·구멍 깊이·철판 크기는 검증 장면용 잠정 치수입니다. 전선은 두 입구를 잇는 제한된 구간에서 정리할 수 있으며, 놓으면 판 위로 내려옵니다. 실제 전선 규격과 다중 충돌은 1단계의 후속 검증 항목입니다. [현재 개발 계획](../DEVELOPMENT_PLAN.md)

![Godot 1단계 실제 작업대 화면](../docs/images/godot-stage1-workbench.png)

[릴레이와 조임 표시 확대](../docs/images/godot-stage1-relay.png) · [정면과 단자 입구](../docs/images/godot-stage1-front.png)

## 개발과 확인

```sh
# 저장소 루트에서 실행
godot --headless --editor --path godot-simulator --import
godot --headless --path godot-simulator --script tests/phase_one.gd -- --fresh
```

그래픽 환경에서는 `TASK1_CAPTURE_PREFIX`에 절대 경로 접두사를 지정한 뒤 `--headless`를 제외하면 검사와 함께 화면을 저장합니다. 검사 시 `--fresh`로 기본 슬롯 로드를 건너뜁니다. 검사기는 PID가 포함된 별도 슬롯을 사용합니다.

Blender 4.3.2 제작 스크립트와 [단자 위치](data/bench.json)는 GLB 재생성에 사용됩니다. 실행에는 가져온 GLB와 Godot이 필요합니다.

```sh
blender -b --factory-startup --python-exit-code 1 --python godot-simulator/tools/model_workbench.py
```
