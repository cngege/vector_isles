extends Node3D
## 集结界面：按任意加入键（键鼠：空格/回车/鼠标左键；手柄：A）确定玩家数量。
## 所有人加入后再按一次切换“已准备”；至少 2 人且全部准备，倒计时 3 秒开战。
## 开战后名单锁定，中途无法加入。

const COUNTDOWN_SECONDS := 3.0
const Session = preload("res://scripts/core/game_session.gd")

@onready var camera: Camera3D = $Camera3D
@onready var slot_labels: Array = [
	$UI/Root/VBox/Slot1,
	$UI/Root/VBox/Slot2,
	$UI/Root/VBox/Slot3,
	$UI/Root/VBox/Slot4,
]
@onready var status_label: Label = $UI/Root/VBox/Status
@onready var info_label: Label = $UI/Root/VBox/Info
@onready var hint_label: Label = $UI/Root/VBox/Hint
@onready var back_button: Button = $UI/Root/VBox/BackButton

var roster := JoinRoster.new()
var countdown := -1.0
var started := false
var _t := 0.0


func _ready() -> void:
	roster = JoinRoster.new()
	back_button.pressed.connect(_return_to_menu)
	_refresh()


## 返回主菜单（修复：集结页此前只能退出席位，无法离开页面）
func _return_to_menu() -> void:
	if started:
		return
	Session.reset()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _process(delta: float) -> void:
	_t += delta
	camera.position = Vector3(cos(_t * 0.1) * 5.0, 27.0, 63.0)
	camera.look_at(Vector3(0.0, 1.0, 0.0))
	if started:
		return
	_refresh()
	if roster.all_ready():
		if countdown < 0.0:
			countdown = COUNTDOWN_SECONDS
		countdown -= delta
		status_label.text = "全部准备完成！%d 秒后开战…" % maxi(1, ceili(countdown))
		if countdown <= 0.0:
			_start_game()
	else:
		countdown = -1.0


func _unhandled_input(event: InputEvent) -> void:
	if started:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER:
				roster.press("keyboard", -1)
			KEY_BACKSPACE:
				roster.leave("keyboard", -1)
			KEY_ESCAPE:
				_return_to_menu()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		roster.press("keyboard", -1)
	elif event is InputEventJoypadButton and event.pressed:
		var logical := GamepadMap.logical_of(event.device, event.button_index)
		if logical == "a":
			roster.press("gamepad", event.device)
		elif logical == "b" or logical == "back":
			roster.leave("gamepad", event.device)
		elif logical == "start":
			_return_to_menu()


func _refresh() -> void:
	var connected_pads: int = Input.get_connected_joypads().size()
	info_label.text = "已连接手柄：%d  ·  键鼠 1 席  ·  最多 4 人" % connected_pads

	for i in range(slot_labels.size()):
		var label: Label = slot_labels[i]
		if i < roster.entries.size():
			var e: Dictionary = roster.entries[i]
			var kind_text := "键鼠" if String(e["kind"]) == "keyboard" else "手柄%d" % (int(e["joy_device"]) + 1)
			var ready_text := "已准备" if bool(e["ready"]) else "未准备（再按加入键）"
			label.text = "P%d    %s    %s" % [i + 1, kind_text, ready_text]
			label.modulate = GameConst.player_color(i)
		else:
			label.text = "P%d    ——  等待加入 ——" % (i + 1)
			label.modulate = Color(0.58, 0.64, 0.72, 0.85)

	if roster.player_count() < GameConst.MIN_PLAYERS:
		status_label.text = "至少需要 %d 名玩家才能开战（当前 %d 名）" % [GameConst.MIN_PLAYERS, roster.player_count()]
	elif not roster.all_ready():
		status_label.text = "等待所有玩家准备…（%d / %d 已准备）" % [roster.ready_count(), roster.player_count()]
	elif not started:
		status_label.text = "全部准备完成！"


func _start_game() -> void:
	if started:
		return
	started = true
	roster.close()
	Session.reset()
	for i in range(roster.entries.size()):
		var e: Dictionary = roster.entries[i]
		Session.add_player(
			String(e["kind"]),
			int(e["joy_device"]),
			GameConst.player_name(i),
			GameConst.player_color(i)
		)
	get_tree().change_scene_to_file("res://scenes/game.tscn")
