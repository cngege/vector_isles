class_name FacilityHighlight
extends Node3D
## 可交互设施（弩炮 / 林场 / 矿场）的悬停高亮：
## 1) 屏幕空间金纸描边：由 PlayerHUD.HoverOutline 用本类提供的「设施纸片网格投影凸包」绘制
##    （深紫底 + 金纸主描边 + 亮金内芯，只画外轮廓线，不覆盖建筑本身）；
## 2) 地面金纸光环（轻微呼吸缩放/透明度脉冲）；
## 3) 设施上方悬浮操作提示（位于原有名称标签之上，避免重叠）。
## 由 Buildings 在构建时挂为设施子节点 "Highlight"（默认隐藏，随设施渲染层一起被 Visibility 设置）；
## GameManager.update_hover 根据光标位置切换 set_active。光标离开/开面板/遥控/菜单/阵亡时自动隐藏。
##
## 备注：曾经尝试「反向外壳」复制网格描边，但项目剪纸网格的绕序不统一（且纸片材质双面），
## 描边壳会盖在建筑正面导致整栋变金；改用投影凸包 2D 描边后轮廓干净且不遮挡细节。

var active := false
var _ring_mat: StandardMaterial3D = null
var _ring: MeshInstance3D = null
var _prompt: Label3D = null
var _building: Node3D = null
var _prompt_base := GameConst.HOVER_PROMPT_COLOR
var _t := 0.0
## 设施原有名称标签（Label3D）：悬停时暂时隐藏，由操作提示「点击：…」接替，避免被 HUD 描边顶边压住
var _name_label: Label3D = null
var _name_label_was_visible := true
## 纸片主网格源（{mesh, rel}）：用于计算悬停描边的屏幕凸包
var _paper_sources: Array = []
## 屏幕凸包缓存（建筑局部坐标）：相机朝向/视口尺寸不变时凸包顶点集合固定，只需算一次
var _cache_local_points := PackedVector3Array()
var _cache_basis := Basis()
var _cache_vp_size := Vector2i.ZERO
var _cache_valid := false


## 在设施构建末尾调用：缓存纸片主网格、加地面光环与提示。
## prompt_y 为提示字高度（需高于设施原有名称标签）；ring_radius 为地面光环半径（略大于占地）。
func setup(building: Node3D, prompt_text: String, prompt_y: float, ring_radius: float) -> void:
	name = "Highlight"
	visible = false
	set_process(false)
	_building = building
	_collect_paper_sources(building)
	# 设施原有名称标签（顶层 Label3D；悬停时隐藏，由操作提示接替）
	for child in building.get_children():
		if child is Label3D:
			_name_label = child as Label3D
			break
	# 地面金纸光环：扁平圆环，贴地略高于纸影（y=0.18）
	var half_w: float = GameConst.HOVER_RING_HALF_WIDTH
	var torus := TorusMesh.new()
	torus.inner_radius = maxf(0.5, ring_radius - half_w)
	torus.outer_radius = ring_radius + half_w
	torus.rings = 56
	torus.ring_segments = 8
	_ring_mat = _make_ring_material()
	_ring = MeshInstance3D.new()
	_ring.name = "GroundRing"
	_ring.mesh = torus
	_ring.material_override = _ring_mat
	_ring.position = Vector3(0.0, 0.18, 0.0)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(_ring)
	# 悬浮操作提示（永远可见，不被建筑遮挡；描边加粗保证在浅金/绿地上可读）
	_prompt = MeshKit.label3d(self, prompt_text, Vector3(0.0, prompt_y, 0.0), _prompt_base, 42)
	_prompt.name = "Prompt"
	_prompt.no_depth_test = true
	_prompt.outline_size = 13
	_apply_pulse(0.0)


## 高亮开关（由 GameManager.update_hover 调用）。开启时重置脉冲相位并启动逐帧动画；
## 同时隐藏设施原名标签（避免被 HUD 描边顶边压住，改由「点击：…」提示表达）。
func set_active(value: bool) -> void:
	if active == value and visible == value:
		return
	active = value
	visible = value
	_t = 0.0
	if _name_label != null and is_instance_valid(_name_label):
		if value:
			_name_label_was_visible = _name_label.visible
			_name_label.visible = false
		else:
			_name_label.visible = _name_label_was_visible
	set_process(value)
	if value:
		_apply_pulse(0.0)


func is_active() -> bool:
	return active


func prompt_text() -> String:
	return _prompt.text if _prompt != null else ""


func ring_radius() -> float:
	if _ring != null and _ring.mesh is TorusMesh:
		var tm := _ring.mesh as TorusMesh
		return (tm.inner_radius + tm.outer_radius) * 0.5
	return 0.0


## 悬停描边用：返回设施纸片网格在当前相机下的屏幕凸包对应「建筑局部坐标」顶点（缓存）。
## 相机朝向/视口尺寸不变时直接复用；建筑重建后新 Highlight 会重新计算。
func outline_local_points(camera: Camera3D) -> PackedVector3Array:
	if camera == null or _building == null or not is_instance_valid(_building):
		return PackedVector3Array()
	var vp := camera.get_viewport()
	var vp_size: Vector2i = vp.size if vp != null else Vector2i.ZERO
	var basis_now := camera.global_transform.basis
	if _cache_valid and _cache_vp_size == vp_size and _cache_basis.is_equal_approx(basis_now):
		return _cache_local_points
	var screen_pts: Array = []
	var locals: Array = []
	var world_xf: Transform3D = _building.global_transform
	for src in _paper_sources:
		var mesh: Mesh = src["mesh"]
		var rel: Transform3D = src["rel"]
		if mesh == null:
			continue
		var faces: PackedVector3Array = mesh.get_faces()
		# 弩炮底盘 7k+ 顶点：一次性计算可接受；超过 6000 时抽稀一半三角形
		var tri_step: int = 2 if faces.size() > 6000 else 1
		var f := 0
		while f + 2 < faces.size():
			for k in range(3):
				# 「相对设施」的局部点；屏幕投影用世界坐标
				var local: Vector3 = rel * faces[f + k]
				var world: Vector3 = world_xf * local
				if camera.is_position_behind(world):
					continue
				screen_pts.append(camera.unproject_position(world))
				locals.append(local)
			f += 3 * tri_step
	if screen_pts.size() < 3:
		_cache_valid = false
		return PackedVector3Array()
	var hull_indices := _convex_hull_indices(screen_pts)
	var out := PackedVector3Array()
	for hi in hull_indices:
		out.append(locals[hi])
	_cache_local_points = out
	_cache_basis = basis_now
	_cache_vp_size = vp_size
	_cache_valid = out.size() >= 3
	return out


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	_apply_pulse(_t)


## 金纸色呼吸：光环透明度与缩放小幅脉动，提示字轻微明暗（描边脉冲由 HUD.HoverOutline 同步驱动）。
func _apply_pulse(t: float) -> void:
	var pulse: float = 0.5 + 0.5 * sin(t * 4.6)
	if _ring_mat != null:
		var rc: Color = GameConst.HOVER_RING_COLOR
		_ring_mat.albedo_color = Color(rc.r, rc.g, rc.b, 0.58 + 0.38 * pulse)
	if _ring != null:
		var s: float = 1.0 + 0.035 * sin(t * 4.6)
		_ring.scale = Vector3(s, 1.0, s)
	if _prompt != null:
		_prompt.modulate = Color(_prompt_base.r, _prompt_base.g, _prompt_base.b, 0.84 + 0.16 * pulse)


func _make_ring_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = GameConst.HOVER_RING_COLOR
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.disable_ambient_light = true
	mat.disable_fog = true
	mat.metallic = 0.0
	mat.roughness = 1.0
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


## 收集设施下所有「顶点色纸感材质」的 MeshInstance3D（合并纸片主网格；含弩炮 TiltFrame/PaperBow），
## 记录其网格与相对设施根节点的变换（用于投影凸包）。
func _collect_paper_sources(node: Node, root: Node3D = null) -> void:
	var top: Node3D = root if root != null else (node as Node3D)
	for child in node.get_children():
		if child is MeshInstance3D:
			var mi := child as MeshInstance3D
			var mat = mi.material_override
			if mi.mesh != null and mat is StandardMaterial3D and (mat as StandardMaterial3D).vertex_color_use_as_albedo:
				_paper_sources.append({"mesh": mi.mesh, "rel": _relative_transform(mi, top)})
		_collect_paper_sources(child, top)


## 节点相对设施根节点的变换（沿父链累积）。
func _relative_transform(node: Node3D, root: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


## 2D 凸包（Andrew 单调链）——返回 points 下标数组（逆/顺时针外轮廓顺序）。
func _convex_hull_indices(points: Array) -> Array:
	var n := points.size()
	if n < 3:
		return []
	var order: Array = []
	order.resize(n)
	for i in range(n):
		order[i] = i
	order.sort_custom(func(a: int, b: int) -> bool:
		var pa: Vector2 = points[a]
		var pb: Vector2 = points[b]
		if pa.x == pb.x:
			return pa.y < pb.y
		return pa.x < pb.x)
	var lower: Array = []
	for i in order:
		while lower.size() >= 2 and _cross2(points[lower[lower.size() - 2]], points[lower[lower.size() - 1]], points[i]) <= 0.0:
			lower.pop_back()
		lower.append(i)
	var upper: Array = []
	for k in range(n - 1, -1, -1):
		var i2: int = order[k]
		while upper.size() >= 2 and _cross2(points[upper[upper.size() - 2]], points[upper[upper.size() - 1]], points[i2]) <= 0.0:
			upper.pop_back()
		upper.append(i2)
	lower.pop_back()
	upper.pop_back()
	var hull: Array = []
	for idx in lower:
		hull.append(idx)
	for idx in upper:
		hull.append(idx)
	return hull


func _cross2(o: Vector2, a: Vector2, b: Vector2) -> float:
	return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
