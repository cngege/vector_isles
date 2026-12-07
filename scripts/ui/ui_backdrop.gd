class_name UIBackdrop
extends Control
## 卡通风格背景：薄荷绿底 + 缓慢漂移的四角星光点（参考 GodotGameUI 的星星图案，纯代码绘制，无外部素材）。

@export var bg_color := UIStyle.BG
@export var star_color := UIStyle.STAR
@export var spacing := 62.0
@export var star_radius := 11.0
@export var drift_speed := 7.0

var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), bg_color)
	var step := maxf(spacing, 24.0)
	var offset := fmod(_t * drift_speed, step)
	var row := 0
	var y := -step + fmod(offset * 0.35, step)
	while y < size.y + step:
		var x := -step + (step * 0.5 if row % 2 == 1 else 0.0) + offset
		while x < size.x + step:
			var c := Vector2(x, y)
			_draw_sparkle(c, star_radius * (0.8 + 0.2 * sin(_t * 0.7 + row + x * 0.01)), 0.28)
			x += step
		y += step * 0.82
		row += 1


func _draw_sparkle(center: Vector2, radius_value: float, inner_ratio: float) -> void:
	# 四角星：外点与内点交替，形成参考 UI 的星形图案
	var pts := PackedVector2Array()
	for i in range(8):
		var a := float(i) * PI / 4.0 - PI / 2.0
		var r: float = radius_value if i % 2 == 0 else radius_value * inner_ratio
		pts.append(center + Vector2(cos(a), sin(a)) * r)
	draw_colored_polygon(pts, star_color)
