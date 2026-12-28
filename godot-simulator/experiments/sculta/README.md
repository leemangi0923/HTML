# Sculta PLC·위치결정카드 제작 실험

LS XBC-DN32H 왼쪽 본체와 XBF-PD02A 오른쪽 카드를 사용자 실물 사진에 맞춰 한 세트로 만들었다. 가로 130mm, 앞뒤 60mm, 설치 높이 65mm는 닫힌 상태의 사용자 실측이다. 왼쪽 폭 110mm, 오른쪽 폭 20mm와 세부 형상은 사진 기반 추정이다.

| 모델 | GLB | Godot 4.8 렌더 |
| --- | --- | --- |
| 단자 덮개 닫힘 | [닫힌 모델](plc_closed.glb) | [외함과 앞면](plc_closed.png) |
| 위·아래 단자 덮개 열림 | [열린 모델](plc_open.glb) | [단자열 확대](plc_open.png) |

[기존 Blender 모델과 같은 조건에서 비교](../../../docs/images/godot-plc-blender-sculta.png)

[Sculta-Pipe 원본](plc_set.sculta)은 외함, 방열구, 단자 덮개의 접힌 가장자리와 보강 리브, 48개 십자 나사, 40개 카드 접점과 표시창을 정의한다. [빌드 스크립트](build_plc.py)는 Sculta가 내보낸 형상에 인쇄 텍스처를 매핑하고 GLB에 포함한다. 열림과 닫힘은 같은 원본에서 만든 두 형상이다. 통신 덮개는 닫힌 외형을 제공한다. 게임 내 배선·충돌·단자 동작 연동은 통합 작업 범위다.

## 다시 만들기

Node와 Sculta v0.5.1, Python의 NumPy·Pillow, Liberation Sans 글꼴이 필요하다. 이 폴더에서 빌드 스크립트를 실행하면, Sculta의 엄격 기하 검사를 거쳐 인쇄 텍스처를 포함한 GLB 두 개가 생성된다.

```sh
python build_plc.py --cli /workspace/sculta/bin/sculta.mjs
```

Godot 4.8에서 두 GLB를 가져와 씬을 인스턴스화했다. 닫힌 모델의 Godot 축 기준 크기는 X 130mm, Y 65mm, Z 60mm였다. 두 모델에서 나사 48개와 카드 접점 40개를 확인했다. Sculta 엄격 검사와 시각 검사에서 경고가 나오지 않았다.
