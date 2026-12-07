class_name PauseMenu
extends Control
## 对局内菜单（Esc / 手柄 START）：暂停游戏，提供继续 / 返回主菜单。

signal resume_requested
signal exit_requested


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := ColorRect.new()
	bg.color = Color(0.01, 0.02, 0.04, 0.72)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var vb := VBoxContainer.new()
	vb.anchor_left = 0.5
	vb.anchor_top = 0.5
	vb.anchor_right = 0.5
	vb.anchor_bottom = 0.5
	vb.offset_left = -240.0
	vb.offset_top = -170.0
	vb.offset_right = 240.0
	vb.offset_bottom = 170.0
	vb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	vb.grow_vertical = Control.GROW_DIRECTION_BOTH
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 20)
	add_child(vb)

	var title := Label.new()
	title.text = "游戏菜单"
	title.add_theme_font_size_override("font_size", 44)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "继续游戏"
	resume_btn.custom_minimum_size = Vector2(300, 60)
	resume_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume_btn.add_theme_font_size_override("font_size", 24)
	resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vb.add_child(resume_btn)

	var exit_btn := Button.new()
	exit_btn.text = "返回主菜单"
	exit_btn.custom_minimum_size = Vector2(300, 60)
	exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	exit_btn.add_theme_font_size_override("font_size", 24)
	exit_btn.pressed.connect(func() -> void: exit_requested.emit())
	vb.add_child(exit_btn)

	var hint := Label.new()
	hint.text = "Esc / 手柄 START 继续游戏"
	hint.add_theme_font_size_override("font_size", 15)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)

	resume_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resume_requested.emit()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_START:
			get_viewport().set_input_as_handled()
			resume_requested.emit()
		elif event.button_index == JOY_BUTTON_A:
			# 手柄 A 点击当前焦点按钮（ui_accept 未映射到手柄时的兜底）
			get_viewport().set_input_as_handled()
			_activate_focus()


func _activate_focus() -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner == null:
		return
	if focus_owner is BaseButton:
		(focus_owner as BaseButton).pressed.emit()
