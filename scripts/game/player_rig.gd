class_name PlayerRig
extends Node
## 每位玩家的相机、光标（手柄圆形光标）与输入路由。
## 输入状态机：菜单 > 面板 > 无人机遥控 > 常规操作。

var state: PlayerState = null
var camera: Camera3D = null
var hud: PlayerHUD = null
var view_container: SubViewportContainer = null
var game: Node = null
var input: PlayerInputSource = null

var focus := Vector3.ZERO
var focus_center := Vector3.ZERO
var focus_limit := 15.0
var island_radius := 24.0
var zoom := 1.0
## 相对一阶段 (0, 42, 48) 缩小到 2/3 → 岛屿在画面中放大 1.5 倍
var base_offset := Vector3(0.0, 28.0, 32.0)

var cursor_pos := Vector3.ZERO
var cursor_node: Node3D = null
var _cursor_time := 0.0
var _shake_time := 0.0
var _shake_strength := 0.0
## 九阶段：弩炮瞄准长按计时（按住方向键超过延迟后连续快速调整）
var _aim_hold_time := 0.0
var _aim_hold_active := false
## 十一阶段：研究/作战/积木面板长按上下键连续切换
var _panel_nav_hold_time := 0.0
var _panel_nav_acc := 0.0
var _panel_nav_dir := 0
## 五阶段：手柄受击震动次数（用于测试/统计；键鼠玩家不增加）
var vibration_count := 0


func setup(p_state: PlayerState, p_camera: Camera3D, p_hud: PlayerHUD, p_container: SubViewportContainer, center: Vector3, p_island_radius: float, p_game: Node) -> void:
	state = p_state
	camera = p_camera
	hud = p_hud
	view_container = p_container
	game = p_game
	island_radius = p_island_radius
	focus = Vector3(center.x, 0.0, center.z)
	focus_center = focus
	focus_limit = island_radius * 0.62
	cursor_pos = Vector3(center.x, 0.25, center.z + 6.0)
	input = PlayerInputSource.new()
	input.setup(state.kind, state.joy_device)
	_build_cursor()
	_update_camera()


func _build_cursor() -> void:
	cursor_node = Node3D.new()
	cursor_node.name = "PlayerCursor"
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.1
	torus.outer_radius = 1.55
	torus.rings = 28
	torus.ring_segments = 8
	ring.mesh = torus
	ring.material_override = MeshKit.emissive(state.color, 1.4)
	cursor_node.add_child(ring)
	Visibility.apply_layers(cursor_node, Visibility.owner_layers(state.index))
	game.island_root.add_child(cursor_node)
	cursor_node.position = cursor_pos
	cursor_node.visible = false


func _process(delta: float) -> void:
	if _shake_time > 0.0:
		_shake_time = maxf(0.0, _shake_time - delta)
	if state == null or game == null:
		return
	if game.finished:
		_set_cursor_visible(false)
		_clear_hover()
		return
	if not state.alive:
		_set_cursor_visible(false)
		_clear_hover()
		return
	if game.menu_open:
		_set_cursor_visible(false)
		_clear_hover()
		return
	if hud.is_panel_open():
		_panel_input(delta)
		_set_cursor_visible(false)
		_clear_hover()
		return
	var drone: Drone = game.get_remote_drone(state.index)
	if drone != null:
		_clear_hover()
		if input.just("menu"):
			game.toggle_menu()
			return
		if input.just("fire"):
			game.detonate_remote_drone(state.index)
			return
		drone.steer(input.steer_vector())
		drone.set_boost(input.boost_held())
		_set_cursor_visible(false)
		return
	_pan(delta)
	_zoom(delta)
	_cursor(delta)
	_actions()
	_update_hover()
	_update_camera()


func _panel_input(delta: float) -> void:
	# 七阶段：面板打开时再次按对应键关闭（也是面板间切换）
	if input.just("panel_research"):
		_toggle_panel(PlayerHUD.PANEL_RESEARCH)
		return
	if input.just("panel_ops"):
		_toggle_panel(PlayerHUD.PANEL_OPS)
		return
	if input.just("panel_resources"):
		_toggle_panel(PlayerHUD.PANEL_RESOURCES)
		return
	var nav := input.nav_vector()
	if hud.current_panel() == PlayerHUD.PANEL_AIM:
		_reset_panel_nav_hold()
		var side := input.nav_horizontal()
		if nav.y != 0 or side != 0:
			game.adjust_aim(state.index, float(side), float(-nav.y))
		# 九阶段：长按快速调整（按下立即 1 步 → 0.28s 后 5→14 步/秒连续加速）
		_tick_aim_hold(delta)
		if input.just("confirm"):
			game.on_panel_confirm(state.index)
		if input.just("close"):
			_reset_aim_hold()
			hud.close_panel()
		if input.just("menu"):
			_reset_aim_hold()
			hud.close_panel()
			game.toggle_menu()
		return
	_reset_aim_hold()
	if nav.y != 0:
		hud.nav(nav.y)
		# 十一阶段：按下立即切 1 行；持续按住则进入连续快速切换
		_panel_nav_hold_time = 0.0
		_panel_nav_acc = 0.0
		_panel_nav_dir = nav.y
	_tick_panel_nav_hold(delta)
	if hud.current_panel() == PlayerHUD.PANEL_PROGRAM:
		var side := input.nav_horizontal()
		if side != 0:
			game.program_move_selected(state.index, side)
	if input.just("confirm"):
		game.on_panel_confirm(state.index)
	if input.just("close"):
		hud.close_panel()
		_reset_panel_nav_hold()
	if input.just("menu"):
		hud.close_panel()
		_reset_panel_nav_hold()
		game.toggle_menu()


## 十一阶段：研究/作战/积木面板长按连续切换（按下立即 1 行 → 0.35 秒后 8→18 行/秒加速）。
func _tick_panel_nav_hold(delta: float) -> void:
	if input == null:
		return
	var axis := input.nav_hold_vector().y
	if axis == 0:
		_panel_nav_hold_time = 0.0
		_panel_nav_acc = 0.0
		_panel_nav_dir = 0
		return
	if axis != _panel_nav_dir:
		_panel_nav_dir = axis
		_panel_nav_hold_time = 0.0
		_panel_nav_acc = 0.0
	_panel_nav_hold_time += delta
	if _panel_nav_hold_time <= GameConst.PANEL_NAV_HOLD_DELAY:
		return
	var ramp: float = clampf((_panel_nav_hold_time - GameConst.PANEL_NAV_HOLD_DELAY) / GameConst.PANEL_NAV_HOLD_RAMP, 0.0, 1.0)
	var rate: float = lerpf(GameConst.PANEL_NAV_HOLD_RATE_START, GameConst.PANEL_NAV_HOLD_RATE_MAX, ramp)
	_panel_nav_acc += rate * delta
	var moved := 0
	while _panel_nav_acc >= 1.0:
		_panel_nav_acc -= 1.0
		hud.nav(axis)
		moved += 1
		if moved > 8:
			# 极端大 delta 时仍保证不无限循环
			_panel_nav_acc = 0.0
			break


func _reset_panel_nav_hold() -> void:
	_panel_nav_hold_time = 0.0
	_panel_nav_acc = 0.0
	_panel_nav_dir = 0


## 九阶段：弩炮瞄准长按加速。边沿的一步由 nav 处理；这里处理按住超过延迟后的连续调整。
func _tick_aim_hold(delta: float) -> void:
	var axis := input.aim_hold_vector()
	if axis == Vector2i.ZERO:
		_aim_hold_time = 0.0
		_aim_hold_active = false
		return
	_aim_hold_active = true
	_aim_hold_time += delta
	if _aim_hold_time <= GameConst.BALLISTA_AIM_HOLD_DELAY:
		return
	var ramp: float = clampf((_aim_hold_time - GameConst.BALLISTA_AIM_HOLD_DELAY) / GameConst.BALLISTA_AIM_HOLD_RAMP, 0.0, 1.0)
	var rate: float = lerpf(GameConst.BALLISTA_AIM_HOLD_RATE_START, GameConst.BALLISTA_AIM_HOLD_RATE_MAX, ramp)
	game.adjust_aim(state.index, float(axis.x) * rate * delta, float(-axis.y) * rate * delta)


func _reset_aim_hold() -> void:
	_aim_hold_time = 0.0
	_aim_hold_active = false


func _toggle_panel(mode: String) -> void:
	_reset_panel_nav_hold()
	_reset_aim_hold()
	if hud == null:
		return
	if hud.current_panel() == mode:
		hud.close_panel()
	else:
		hud.open_panel(mode)


func _actions() -> void:
	if input.just("build"):
		game.build_ballista(state.index)
	# 十一阶段：取消 F/X 热键打开弩炮瞄准面板，改为鼠标/手柄光标点击弩炮设施打开（见 _actions gather 与 GameManager.click_world）
	if input.just("panel_research"):
		hud.toggle_panel(PlayerHUD.PANEL_RESEARCH)
		_reset_panel_nav_hold()
	if input.just("panel_ops"):
		hud.toggle_panel(PlayerHUD.PANEL_OPS)
		_reset_panel_nav_hold()
	if input.just("panel_resources"):
		hud.toggle_panel(PlayerHUD.PANEL_RESOURCES)
		_reset_panel_nav_hold()
	if input.just("menu"):
		game.toggle_menu()
	if input.just("gather"):
		game.click_world(state.index, cursor_pos)
	if input.just("gather_wood"):
		game.order_gather_nearest(state.index, GameConst.RES_WOOD)
	if input.just("gather_iron"):
		game.order_gather_nearest(state.index, GameConst.RES_IRON)
	if input.just("gather_copper"):
		game.order_gather_nearest(state.index, GameConst.RES_COPPER)


func _pan(delta: float) -> void:
	var v := input.pan_vector()
	if v.length() < 0.01:
		return
	if v.length() > 1.0:
		v = v.normalized()
	focus += Vector3(v.x, 0.0, v.y) * (26.0 * zoom) * delta
	focus.x = clampf(focus.x, focus_center.x - focus_limit, focus_center.x + focus_limit)
	focus.z = clampf(focus.z, focus_center.z - focus_limit, focus_center.z + focus_limit)


func _zoom(delta: float) -> void:
	if input.is_gamepad():
		add_zoom(input.zoom_delta(delta))


func _cursor(delta: float) -> void:
	if not input.is_gamepad():
		return
	_cursor_time += delta
	var v := input.cursor_vector()
	if v.length() > 0.01:
		cursor_pos += Vector3(v.x, 0.0, v.y) * 24.0 * delta
		var flat := Vector2(cursor_pos.x - focus_center.x, cursor_pos.z - focus_center.z)
		var max_r := island_radius * 0.88
		if flat.length() > max_r:
			flat = flat.normalized() * max_r
			cursor_pos = Vector3(focus_center.x + flat.x, 0.25, focus_center.z + flat.y)
	cursor_pos.y = 0.25
	if cursor_node:
		cursor_node.position = cursor_pos
		cursor_node.rotation.y = _cursor_time * 1.2
		var s: float = 1.0 + 0.08 * sin(_cursor_time * 4.0)
		cursor_node.scale = Vector3(s, 1.0, s)
	_set_cursor_visible(true)


func _set_cursor_visible(visible_now: bool) -> void:
	if cursor_node:
		cursor_node.visible = visible_now and input.is_gamepad()


## 十一阶段补充：悬停高亮——手柄用圆形光标位置；键鼠用鼠标在本分屏视口内的地面投影点。
## 由 GameManager.update_hover 统一判定自己岛上的可交互设施（弩炮/林场/矿场）并切换描边高亮。
func _update_hover() -> void:
	if game == null or state == null or not game.has_method("update_hover"):
		return
	var point := Vector3(INF, 0.0, INF)
	if input.is_gamepad():
		point = cursor_pos
	elif view_container != null and view_container.size.x > 1.0 and view_container.size.y > 1.0:
		var local: Vector2 = view_container.get_local_mouse_position()
		if Rect2(Vector2.ZERO, view_container.size).has_point(local):
			point = ground_at(local)
	if is_finite(point.x):
		game.update_hover(state.index, point)
	else:
		_clear_hover()


func _clear_hover() -> void:
	if game != null and state != null and game.has_method("clear_hover"):
		game.clear_hover(state.index)


func add_zoom(dz: float) -> void:
	# 上限放宽到 2.2：小视口下可缩放到看全整座岛（默认仍保持 1.0 的 1.5× 放大）
	zoom = clampf(zoom + dz, 0.55, 2.2)


## 受击/爆炸屏幕震动
func add_shake(strength: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)
	_shake_time = maxf(_shake_time, 0.32)


## 五阶段：受击时若该玩家使用手柄，则手柄短震动一下
func vibrate_hit() -> void:
	if input == null or not input.is_gamepad():
		return
	vibration_count += 1
	Input.start_joy_vibration(state.joy_device, 0.45, 0.85, 0.28)


func ground_at(local: Vector2) -> Vector3:
	if camera == null:
		return Vector3(INF, INF, INF)
	var origin: Vector3 = camera.project_ray_origin(local)
	var normal: Vector3 = camera.project_ray_normal(local)
	if absf(normal.y) < 0.0001:
		return Vector3(INF, INF, INF)
	var t: float = -origin.y / normal.y
	if t <= 0.0:
		return Vector3(INF, INF, INF)
	return origin + normal * t


func _update_camera() -> void:
	if camera == null:
		return
	# 分屏容器尚未入树（布局重建期间）时跳过，避免 look_at 报错
	if not camera.is_inside_tree():
		return
	var shake := Vector3.ZERO
	if _shake_time > 0.0:
		var amp: float = _shake_strength * clampf(_shake_time / 0.32, 0.0, 1.0)
		var t: float = Time.get_ticks_msec() * 0.001
		shake = Vector3(sin(t * 71.0) * amp, sin(t * 93.0) * amp * 0.6, sin(t * 57.0) * amp)
	camera.position = focus + base_offset * zoom + shake
	camera.look_at(focus + Vector3(shake.x * 0.2, 0.0, 0.0), Vector3.UP)
