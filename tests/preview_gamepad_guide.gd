extends Control
## 手柄按键介绍页预览：深紫卡片底 + 1080×460 的 GamepadGuide（与设置页内一致）。
## 直接运行本场景即可查看；设置页内由 main_menu.gd 的「手柄按键介绍」分页承载。

func _ready() -> void:
	theme = load("res://assets/theme/ui_theme.tres")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.105, 0.102, 0.160)
	add_child(bg)
	var card := PanelContainer.new()
	card.anchor_left = 0.5
	card.anchor_top = 0.5
	card.anchor_right = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -590.0
	card.offset_top = -375.0
	card.offset_right = 590.0
	card.offset_bottom = 375.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.2485, 0.2446, 0.3352, 0.98)
	sb.border_color = Color(0.4863, 0.6039, 0.5843)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(22)
	sb.shadow_color = Color(0.05, 0.05, 0.08, 0.55)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(5.0, 7.0)
	card.add_theme_stylebox_override("panel", sb)
	add_child(card)
	var center := CenterContainer.new()
	card.add_child(center)
	var guide := GamepadGuide.new()
	guide.name = "GamepadGuide"
	guide.custom_minimum_size = Vector2(1080.0, 460.0)
	center.add_child(guide)
