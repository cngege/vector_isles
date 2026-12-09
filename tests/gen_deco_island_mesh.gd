extends SceneTree
## 开发辅助脚本（不参与游戏运行）：生成远景装饰岛的剪纸叠层网格资源。
## 用法：godot --headless --path <project> --script res://tests/gen_deco_island_mesh.gd
## 产物：assets/env/deco_island_mesh.tres（ArrayMesh，顶点色平涂，含 4 层纸岛 + 小树剪影）。
## 之所以用脚本生成而不是手写 .tres：ArrayMesh 顶点数据是二进制，写在文本资源里不可维护。

const OUT_PATH := "res://assets/env/deco_island_mesh.tres"


func _init() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ink := MeshKit.PAPER_INK
	var rock_dark := Color("#20323E")
	var rock_mid := Color("#2C4450")
	var sand := Color("#C9B183")
	var grass_deep := Color("#3E6B3E")
	var grass_mid := Color("#5C8F4A")
	var leaf := Color("#2F6B45")

	# 自下而上 4 层纸岛：深→浅、半径递减；每层下面垫一圈深紫剪边（纸片投影）
	var layers: Array = [
		{"r": 10.0, "y": 0.0, "thick": 2.6, "top": rock_dark, "side": rock_dark.darkened(0.25), "lobes": 12},
		{"r": 8.4, "y": 0.9, "thick": 0.9, "top": rock_mid, "side": rock_dark, "lobes": 11},
		{"r": 6.6, "y": 1.5, "thick": 0.6, "top": sand, "side": sand.darkened(0.22), "lobes": 10},
		{"r": 5.0, "y": 1.9, "thick": 0.4, "top": grass_deep, "side": ink, "lobes": 9},
		{"r": 3.1, "y": 2.3, "thick": 0.4, "top": grass_mid, "side": grass_deep, "lobes": 7},
	]
	for i in range(layers.size()):
		var L: Dictionary = layers[i]
		var r: float = L["r"]
		var y: float = L["y"]
		var lobes: int = L["lobes"]
		var segs: int = lobes * 4
		# 深紫剪边：比纸层略大、略低，俯视时露出一圈深色剪影
		MeshKit.add_disc(st, Vector3(0.0, y - 0.03, 0.0), r + 0.16, lobes, 0.05, float(i) * 1.3, 0.03, ink, ink, segs)
		MeshKit.add_disc(st, Vector3(0.0, y, 0.0), r, lobes, 0.05, float(i) * 1.3, L["thick"], L["top"], L["side"], segs)

	# 小树剪影：几片竖立的深色纸片（三角树形），远看只是剪影
	for i in range(7):
		var ang: float = TAU * float(i) / 7.0 + 0.4
		var dist: float = 1.2 + 2.6 * fposmod(float(i) * 0.618, 1.0)
		var base := Vector3(cos(ang) * dist, 2.3, sin(ang) * dist)
		var h: float = 1.3 + 0.7 * fposmod(float(i) * 0.37, 1.0)
		var w: float = 0.7 + 0.3 * fposmod(float(i) * 0.53, 1.0)
		_add_tree_card(st, base, w, h, ang * 0.7, leaf)

	var mesh := st.commit()
	var err := ResourceSaver.save(mesh, OUT_PATH)
	print("gen deco island mesh -> ", OUT_PATH, " err=", err, " surfaces=", mesh.get_surface_count())
	quit()


func _add_tree_card(st: SurfaceTool, base: Vector3, w: float, h: float, rot: float, color: Color) -> void:
	var fwd := Vector3(cos(rot), 0.0, sin(rot))
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var n := Vector3(fwd.x, 0.0, fwd.z)
	var tip := base + Vector3(0.0, h, 0.0)
	var mid := base + Vector3(0.0, h * 0.32, 0.0)
	MeshKit._tri(st, mid - right * w * 0.5, mid + right * w * 0.5, tip, n, color)
	MeshKit._quad(st, base - right * w * 0.18, base + right * w * 0.18, mid + right * w * 0.5, mid - right * w * 0.5, n, color.darkened(0.2))
