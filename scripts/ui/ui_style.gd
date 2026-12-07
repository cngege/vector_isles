class_name UIStyle
extends RefCounted
## 六阶段 UI 风格（参考 ModuleCode/GodotGameUI 的卡通圆角风格）：
## 薄荷绿背景 + 深紫圆角面板 + 薄荷描边 + 厚重阴影 + 卡通字体。

const BG := Color(0.352941, 0.529412, 0.427451)
const STAR := Color(0.258824, 0.407843, 0.337255, 0.9)
const PANEL := Color(0.248524, 0.244588, 0.335179)
const PANEL_DARK := Color(0.168627, 0.160784, 0.231373)
const BORDER := Color(0.486275, 0.603922, 0.584314)
const BORDER_BRIGHT := Color(0.78, 0.92, 0.86)
const BUTTON := Color(0.34, 0.329, 0.439)
const BUTTON_HOVER := Color(0.44, 0.42, 0.56)
const BUTTON_PRESS := Color(0.143, 0.137, 0.195)
const TEXT := Color(0.94, 0.95, 0.92)
const TEXT_DIM := Color(0.74, 0.82, 0.78)
const MINT := Color(0.62, 0.86, 0.75)
const ACCENT := Color(1.0, 0.84, 0.52)
const DANGER := Color(1.0, 0.42, 0.36)
const SHADOW := Color(0.12, 0.12, 0.16, 0.55)


static func panel_style(bg_color: Color = PANEL, alpha: float = 0.96, radius: int = 16) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg_color.r, bg_color.g, bg_color.b, alpha)
	sb.border_color = BORDER
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(radius)
	sb.shadow_color = SHADOW
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(3.0, 4.0)
	return sb


static func flat_panel(bg_color: Color, alpha: float = 0.96, radius: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(bg_color.r, bg_color.g, bg_color.b, alpha)
	sb.border_color = BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	return sb


static func apply_outline(label: Label, outline: int = 4, color: Color = Color(0.20, 0.23, 0.28)) -> void:
	if label == null:
		return
	label.add_theme_color_override("font_outline_color", color)
	label.add_theme_constant_override("outline_size", outline)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
