class_name PauseMenu
extends Control
## 对局内菜单（Esc / 手柄 START）：暂停游戏，提供继续 / 返回主菜单。

signal resume_requested
signal exit_requested


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	theme = load("res://assets/theme/ui_theme.tres")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0.09, 0.09, 0.13, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.panel_style())
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -270.0
	panel.offset_top = -220.0
	panel.offset_right = 270.0
	panel.offset_bottom = 220.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)

	var title := Label.new()
	title.text = "游戏菜单"
	title.add_theme_font_size_override("font_size", 46)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var resume_btn := Button.new()
	resume_btn.text = "继续游戏"
	resume_btn.custom_minimum_size = Vector2(320, 64)
	resume_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume_btn.add_theme_font_size_override("font_size", 26)
	resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	vb.add_child(resume_btn)

	var exit_btn := Button.new()
	exit_btn.text = "返回主菜单"
	exit_btn.custom_minimum_size = Vector2(320, 64)
	exit_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	exit_btn.add_theme_font_size_override("font_size", 26)
	exit_btn.pressed.connect(func() -> void: exit_requested.emit())
	vb.add_child(exit_btn)

	var hint := Label.new()
	hint.text = "Esc / 手柄 START 继续游戏 · 手柄 A 点击按钮"
	hint.add_theme_font_size_override("font_size", 15)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", UIStyle.TEXT_DIM)
	vb.add_child(hint)

	var credits := Label.new()
	credits.text = "UI 风格参考 ModuleCode / GodotGameUI"
	credits.add_theme_font_size_override("font_size", 12)
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits.add_theme_color_override("font_color", Color(0.68, 0.78, 0.74, 0.8))
	vb.add_child(credits)

	resume_btn.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resume_requested.emit()
	elif event is InputEventJoypadButton and event.pressed:
		var logical := GamepadMap.logical_of(event.device, event.button_index)
		if logical == "start" or logical == "b":
			get_viewport().set_input_as_handled()
			resume_requested.emit()
		elif logical == "a":
			# 手柄 A 点击当前焦点按钮（ui_accept 未映射到手柄时的兜底）
			get_viewport().set_input_as_handled()
			_activate_focus()


func _activate_focus() -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner == null:
		return
	if focus_owner is BaseButton:
		(focus_owner as BaseButton).pressed.emit()
