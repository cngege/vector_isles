class_name MeshKit
extends RefCounted
## 通用网格 / 材质 / 3D 标签工具库（从 IslandBuilder 抽出的「画模型」原语）。
## 视觉风格：层叠剪纸 / 纸雕（paper-cut diorama）——平涂色块、硬边、无高光、纸片投影。
## 纸感约定：
##   - 所有 StandardMaterial3D 走 `diffuse_mode = DIFFUSE_TOON` + `specular_mode = SPECULAR_DISABLED`，
##     roughness ≥ 0.9、metallic = 0（Island.darken() 依赖 material() 返回 StandardMaterial3D）。
##   - 层与层之间的「剪边 / 投影」统一用 PAPER_INK（深紫黑），用垫在下面的稍大深色纸片实现，
##     不依赖阴影贴图分辨率（纸层高度差只有 0.01 级别，阴影贴图分辨不出来）。
## 注意：本层不负责渲染层；调用方在构建完子树后统一用 Visibility.apply_layers。

## 纸片描边 / 投影统一用色（#2A2436，与 UI 主题深紫一致）
const PAPER_INK := Color(0.164706, 0.141176, 0.211765)

static var _font_cache: Font = null


## 平涂纸感材质（默认无金属、粗糙度封顶 0.9、无高光）。
## metallic 参数保留以兼容既有调用点；纸面永远不反光，故统一写 0。
static func material(color: Color, _metallic: float = 0.0, roughness: float = 0.95) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	# 纸面永远不反光：metallic 参数仅保留兼容签名，恒写 0
	mat.metallic = 0.0
	mat.roughness = maxf(roughness, 0.9)
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


## 顶点色纸感材质：供 SurfaceTool 合并出来的多层纸片网格使用（一个网格 = 一个 draw call）。
static func paper_vertex_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.0
	mat.roughness = 1.0
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


static func emissive(color: Color, energy: float = 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat


static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func cylinder(parent: Node3D, top_r: float, bottom_r: float, height: float, segments: int, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mesh.radial_segments = segments
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func label3d(parent: Node3D, text: String, pos: Vector3, color: Color, font_size: int = 64) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = get_font()
	label.font_size = font_size
	label.pixel_size = 0.02
	label.position = pos
	label.modulate = color
	# 纸面上的文字加深紫描边，和纸片剪边同一套语言，保证在浅色纸层上可读
	label.outline_size = 8
	label.outline_modulate = PAPER_INK
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(label)
	return label


static func get_font() -> Font:
	if _font_cache == null:
		# 与 UI 使用同一份字体来源（assets/theme/ui_theme.tres），避免两处字体链漂移
		var theme = load("res://assets/theme/ui_theme.tres")
		if theme is Theme and (theme as Theme).default_font != null:
			_font_cache = (theme as Theme).default_font
		else:
			var font := SystemFont.new()
			font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC", "PingFang SC"])
			_font_cache = font
	return _font_cache


# ---------------------------------------------------------------- 剪纸几何原语
# 约定：所有纸片几何都写进同一个 SurfaceTool（顶点色平涂），一个网格 = 一个 draw call。
# 绕序：Godot 正面为顺时针，且纸面材质 cull_mode = DISABLED 时背面法线会被翻转，
# 所以顶面必须按「俯视顺时针」写（Godot 正面朝上），侧壁正面朝外，否则纸面会被从下方打光而发黑。
# 判定：叉积 (b-a)×(c-a) 指向背面；顶面要让它指向 -Y，侧壁要让它指向内侧。

## 扇贝剪口：abs(sin) 产生「向外鼓的半圆 + 尖角内凹」的典型剪纸浪口。
## 返回相对半径的增量（amp 为相对比例，例如 0.03 = 外缘起伏 3%）。
static func scallop(ang: float, lobes: int, amp: float, phase: float = 0.0) -> float:
	return amp * absf(sin(ang * float(lobes) * 0.5 + phase))


## 九阶段：纸层轮廓系数 = 扇贝剪口 + 可选的低频不规则起伏（复原一阶段的岛屿不规则形状）。
## wobble = 1.0 时使用原公式：1 + 0.075·sin(3a+seed_a) + 0.045·sin(7a+seed_b)（±12% 起伏）。
static func contour_factor(ang: float, lobes: int, amp: float, phase: float = 0.0, wobble: float = 0.0, seed_a: float = 0.0, seed_b: float = 0.0) -> float:
	var f: float = 1.0 + scallop(ang, lobes, amp, phase)
	if wobble > 0.0:
		f += wobble * (0.075 * sin(ang * 3.0 + seed_a) + 0.045 * sin(ang * 7.0 + seed_b))
	return f


## 纸片圆盘：顶面位于 center.y，向下挤出 thick 的侧壁；外缘为扇贝剪口 + 可选不规则起伏。
## segs 建议取 lobes 的 6 倍以上，保证扇贝轮廓圆滑。
static func add_disc(st: SurfaceTool, center: Vector3, radius: float, lobes: int, amp: float, phase: float, thick: float, top_color: Color, side_color: Color, segs: int, wobble: float = 0.0, seed_a: float = 0.0, seed_b: float = 0.0) -> void:
	var pts: Array = []
	for i in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		var r: float = radius * contour_factor(ang, lobes, amp, phase, wobble, seed_a, seed_b)
		pts.append(Vector3(center.x + cos(ang) * r, center.y, center.z + sin(ang) * r))
	for i in range(segs):
		var j: int = (i + 1) % segs
		_tri(st, center, pts[i], pts[j], Vector3.UP, top_color)
		if thick > 0.0:
			var mid_ang: float = TAU * (float(i) + 0.5) / float(segs)
			var n := Vector3(cos(mid_ang), 0.0, sin(mid_ang))
			var dn := Vector3(0.0, -thick, 0.0)
			_quad(st, pts[i], pts[i] + dn, pts[j] + dn, pts[j], n, side_color)


## 纸片圆环：外缘扇贝剪口 + 可选不规则起伏 + 向下挤出的侧壁；内缘跟随同一轮廓系数（环带等比例收缩）。
static func add_ring(st: SurfaceTool, center: Vector3, outer_r: float, inner_r: float, lobes: int, amp: float, phase: float, thick: float, top_color: Color, side_color: Color, segs: int, wobble: float = 0.0, seed_a: float = 0.0, seed_b: float = 0.0) -> void:
	var outer: Array = []
	var inner: Array = []
	for i in range(segs):
		var ang: float = TAU * float(i) / float(segs)
		var f: float = contour_factor(ang, lobes, amp, phase, wobble, seed_a, seed_b)
		var r: float = outer_r * f
		outer.append(Vector3(center.x + cos(ang) * r, center.y, center.z + sin(ang) * r))
		var ri: float = inner_r * f
		inner.append(Vector3(center.x + cos(ang) * ri, center.y, center.z + sin(ang) * ri))
	for i in range(segs):
		var j: int = (i + 1) % segs
		_quad(st, inner[i], outer[i], outer[j], inner[j], Vector3.UP, top_color)
		if thick > 0.0:
			var mid_ang: float = TAU * (float(i) + 0.5) / float(segs)
			var n := Vector3(cos(mid_ang), 0.0, sin(mid_ang))
			var dn := Vector3(0.0, -thick, 0.0)
			_quad(st, outer[i], outer[i] + dn, outer[j] + dn, outer[j], n, side_color)


## 纸筒（树干 / 柱体）：只有侧壁与顶盖，底面贴地不生成。
static func add_tube(st: SurfaceTool, base: Vector3, radius: float, height: float, segs: int, side_color: Color, top_color: Color) -> void:
	var top := base + Vector3(0.0, height, 0.0)
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0 := base + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := base + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		var up := Vector3(0.0, height, 0.0)
		var mid: float = (a0 + a1) * 0.5
		var n := Vector3(cos(mid), 0.0, sin(mid))
		_quad(st, p0, p0 + up, p1 + up, p1, n, side_color)
		_tri(st, top, p0 + up, p1 + up, Vector3.UP, top_color)


## 扁平小纸片（草丛 / 小花 / 圆石）：正多边形薄片，平铺在纸面上。
static func add_flat_ngon(st: SurfaceTool, center: Vector3, radius: float, sides: int, rot: float, color: Color) -> void:
	for i in range(sides):
		var a0: float = rot + TAU * float(i) / float(sides)
		var a1: float = rot + TAU * float(i + 1) / float(sides)
		var p0 := center + Vector3(cos(a0) * radius, 0.0, sin(a0) * radius)
		var p1 := center + Vector3(cos(a1) * radius, 0.0, sin(a1) * radius)
		_tri(st, center, p0, p1, Vector3.UP, color)


## 扁平「草叶」小纸片：一根细长菱形，指向 rot 方向。
static func add_flat_leaf(st: SurfaceTool, center: Vector3, length: float, width: float, rot: float, color: Color) -> void:
	var fwd := Vector3(cos(rot), 0.0, sin(rot))
	var side := Vector3(-fwd.z, 0.0, fwd.x)
	_tri(st, center - fwd * length * 0.5, center + side * width * 0.5, center + fwd * length * 0.5, Vector3.UP, color)
	_tri(st, center - fwd * length * 0.5, center + fwd * length * 0.5, center - side * width * 0.5, Vector3.UP, color)


## 竖立的小纸片（树 / 远景剪影）：一片面向 +z 的平纸，可选旋转；正面与背面都可见。
static func add_upright_card(st: SurfaceTool, base: Vector3, width: float, height: float, rot: float, color: Color) -> void:
	var fwd := Vector3(cos(rot), 0.0, sin(rot))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var n := Vector3(fwd.x, 0.0, fwd.z)
	var a := base - right * width * 0.5
	var b := base + right * width * 0.5
	var up := Vector3(0.0, height, 0.0)
	_quad(st, a, b, b + up, a + up, n, color)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(a)
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(b)
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(c)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color) -> void:
	_tri(st, a, b, c, n, color)
	_tri(st, a, c, d, n, color)

