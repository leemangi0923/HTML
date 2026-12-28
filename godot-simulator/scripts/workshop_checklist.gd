class_name TaskWorkshopChecklist
extends PanelContainer

const STAGES := ["조작판", "덕트·찬넬", "기구 설치", "배선", "동작 검사", "마무리"]

var stage_title := Label.new()
var summary := Label.new()
var progress := ProgressBar.new()
var rows: Array[PanelContainer] = []
var names: Array[Label] = []
var counts: Array[Label] = []
var last_rows: Array = []
var last_title := ""

func _ready() -> void:
	theme_type_variation = "SidePane"
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	add_child(list)
	var heading := Label.new()
	heading.text = "할 일"
	heading.add_theme_color_override("font_color", TaskWorkshopTheme.MUTED)
	list.add_child(heading)
	stage_title.add_theme_font_size_override("font_size", 20)
	list.add_child(stage_title)
	summary.add_theme_color_override("font_color", TaskWorkshopTheme.MUTED)
	list.add_child(summary)
	progress.show_percentage = false
	progress.custom_minimum_size.y = 5
	list.add_child(progress)
	for i in range(8):
		var card := PanelContainer.new()
		card.theme_type_variation = "ChecklistRow"
		list.add_child(card)
		rows.append(card)
		var row := HBoxContainer.new()
		card.add_child(row)
		var title := Label.new()
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		names.append(title)
		var count := Label.new()
		count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(count)
		counts.append(count)

func refresh(preparing: bool, stage: int, tasks: Array) -> void:
	var title: String = "과제 준비" if preparing else STAGES[stage]
	if title == last_title and tasks == last_rows:
		return
	last_title = title
	last_rows = tasks
	var complete := done_count(tasks)
	stage_title.text = title
	summary.text = "%d/%d 항목 완료" % [complete, tasks.size()]
	progress.max_value = maxi(1, tasks.size())
	progress.value = complete
	for i in range(rows.size()):
		rows[i].visible = i < tasks.size()
		if i >= tasks.size():
			continue
		var task: Array = tasks[i]
		var done: bool = task[1] >= task[2]
		names[i].text = task[0]
		counts[i].text = "✓" if done else "%d/%d" % [task[1], task[2]]
		counts[i].add_theme_color_override("font_color", TaskWorkshopTheme.SUCCESS if done else TaskWorkshopTheme.MUTED)

static func done_count(tasks: Array) -> int:
	var done := 0
	for task in tasks:
		done += int(task[1] >= task[2])
	return done

static func tasks_for(app: Node, stage: int) -> Array:
	var prep: TaskWorkshopPreparation = app.preparation
	if not prep.completed:
		var tasks: Array = []
		for key in prep.ITEMS:
			tasks.append([prep.ITEMS[key][0], int(prep.placed.has(key)), 1])
		return tasks
	var work: TaskPanelWork = app.catalog.work
	var hmi: TaskOperatorAssembly = app.assembly
	var equipment: TaskEquipmentCheck = app.equipment
	match stage:
		0:
			var bodies := int(hmi.state.touch)
			for key in hmi.HOLES:
				bodies += int(hmi.state[key] > 0)
			return [
				["HMI와 기구 본체 삽입", bodies, 11],
				["앞면 은색 고정 링 체결", 10 - hmi.remaining("ring"), 10],
				["비상정지 캡 끼우기", int(hmi.state.cap), 1],
				["상판 지지대에 부착", int(hmi.state.mounted), 1],
				["조작판 견출지 부착", hmi.label_count(hmi.state), hmi.LABEL_TOTAL],
			]
		1:
			return [
				["덕트 여백 표시", work._count("mark_", 6), 6],
				["양면테이프 부착", work._count("tape_", 9), 9],
				["덕트·찬넬 놓기", work._count("frame_", 9), 9],
				["프레임 드릴 가공", work._count("frame_drill_", work.FRAME_HOLES), work.FRAME_HOLES],
				["M4 볼트 체결", work._count("frame_bolt_", work.FRAME_HOLES), work.FRAME_HOLES],
				["서보 고정 나사 체결", work._count("fasten_", 2), 2],
				["덕트 이음부 가공", work._count("junction_", work.JUNCTIONS), work.JUNCTIONS],
			]
		2:
			var installed_sets := work._count_devices() - int(work._has("PLC") and work._has("POS"))
			return [["작업 책상으로 옮기기", int(work.state.stage >= 1), 1],
				["기구 설치", installed_sets, 18], ["스톱퍼 고정", work._count("stop_", 20), 20]]
		3:
			var internal := 0
			var external := 0
			for pair: Array in equipment.live_wires:
				if equipment._is_task_wire(pair):
					if equipment._external(pair[0]) or equipment._external(pair[1]):
						external += 1
					else:
						internal += 1
			return [["내부선 삽입·체결", internal, 122], ["외부선 삽입·체결", external, 9],
				["덕트 슬롯에 넣고 고리 접기", equipment.wiring.dress.values().filter(
					func(entry: Array) -> bool: return entry[2] != 0).size(), 101]]
		4:
			return [["퓨즈 삽입", work._count("insert_FS1_", 2) + work._count("insert_FS2_", 2), 4],
				["전원과 컨베이어 준비", int(equipment._outlet_connected() and app.room.conveyor.visible), 1],
				["가상 동작 검사 통과", int(equipment._review_passed()), 1]]
		_:
			return [["덕트 덮개 닫기", work._count("cover_", 6), 6],
				["단자대 커버 닫기", int(work._has("tb_cover")), 1],
				["조작판 전선 케이블 타이", equipment.wiring.hmi_ties.size(), 12],
				["헬리컬 밴드 감고 덕트에 넣기", int(equipment.wiring.hmi_band.get("tucked", false)), 1],
				["철판 옆면 장착", int(work.state.stage == 2), 1], ["클램프 고정", work._count("clamp_", 4), 4]]
