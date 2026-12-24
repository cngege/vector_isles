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
## 十二阶段：联机时本机是否操控该玩家（远程玩家分屏只读：不读输入、不显示手柄光标、不响应键鼠）
var is_local_control := true
## 十二阶段：弩炮长按快速发射状态（未开瞄准面板、光标选中己方弩炮时：短按开面板 / 按住满进度快发）
var _hold_active := false
var _hold_fired := false
var _hold_time := 0.0
var _hold_point := Vector3.ZERO
var _hold_screen := Vector2.ZERO
var _hold_prev_down := false
var _hold_ring: HoldProgressRing = null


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
	# 远程玩家（联机只读分屏）：输入源置为无硬件的中性键盘，避免读取本机设备；本地受控玩家照旧
	if is_local_control:
		input.setup(state.kind, state.joy_device)
	else:
		input.setup("keyboard", -1)
	_build_cursor()
	# 十二阶段：长按快速发射的圆形进度环（HUD 屏幕空间、跟随光标）
	if hud != null and ResourceLoader.exists("res://scripts/game/hold_progress_ring.gd"):
		_hold_ring = HoldProgressRing.new()
		_hold_ring.name = "HoldProgressRing"
		hud.add_child(_hold_ring)
		_hold_ring.z_index = 50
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
	# 十二阶段：联机只读分屏（远程玩家）——不读输入、不移动其相机、不显示手柄光标/高亮/进度环
	if not is_local_control:
		_set_cursor_visible(false)
		_cancel_hold()
		_clear_hover()
		_update_camera()
		return
	if game.finished:
		_set_cursor_visible(false)
		_cancel_hold()
		_clear_hover()
		return
	if not state.alive:
		_set_cursor_visible(false)
		_cancel_hold()
		_clear_hover()
		return
	if game.menu_open:
		_set_cursor_visible(false)
		_cancel_hold()
		_clear_hover()
		return
	if hud.is_panel_open():
		_panel_input(delta)
		_set_cursor_visible(false)
		_cancel_hold()
		_clear_hover()
		return
	var drone: Drone = game.get_remote_drone(state.index)
	if drone != null:
		_cancel_hold()
		_clear_hover()
		if input.just("menu"):
			game.toggle_menu()
			return
		if input.just("fire"):
			game.detonate_remote_drone(state.index)
			return
		# 十二阶段：转向/加速统一走 game.steer_remote_drone（主机直接驱动，客户端转发给主机）
		game.steer_remote_drone(state.index, input.steer_vector(), input.boost_held())
		_set_cursor_visible(false)
		return
	_pan(delta)
	_zoom(delta)
	_cursor(delta)
	_actions()
	_update_hover()
	_interaction(delta)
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
	# 十二阶段：世界点击/手柄 A 由 _interaction 统一处理（选中弩炮短按开面板/长按快发；选中林场/矿场指派；空白不指派）
	# 1/2/3 也仅在光标选中对应营地时生效（林场+1 砍树；矿场+2 挖铁 / +3 挖铜）
	if input.just("gather_wood"):
		game.gather_shortcut(state.index, GameConst.RES_WOOD)
	if input.just("gather_iron"):
		game.gather_shortcut(state.index, GameConst.RES_IRON)
	if input.just("gather_copper"):
		game.gather_shortcut(state.index, GameConst.RES_COPPER)


## 十二阶段：选中设施交互状态机。
## - 选中弩炮（未开瞄准面板）：按下开始长按计时并显示圆形进度；按住 ≥ BALLISTA_HOLD_FIRE_TIME 快速发射；
##   未满松开 = 单击 → 打开瞄准面板（瞄准面板内的按下即发射仍走 _panel_input → on_panel_confirm，不受影响）。
## - 选中林场/矿场：手柄 A 按下立即指派 1 名 NPC（键鼠点击在 GameManager._mouse_click_gather 处理）。
## - 空白处：不指派（手柄 A 仅提示；键鼠在 click_world 提示）。
func _interaction(delta: float) -> void:
	if game == null or state == null or not is_local_control:
		_cancel_hold()
		return
	var is_pad := input.is_gamepad()
	var down := false
	var pressed := false
	var screen_pos := Vector2.ZERO
	var point := Vector3.INF
	if is_pad:
		down = input.is_down("gather")
		pressed = input.just("gather")
		screen_pos = _screen_of_world(cursor_pos + Vector3(0.0, 1.2, 0.0))
		point = cursor_pos
	else:
		var local := view_container.get_local_mouse_position() if view_container != null else Vector2.ZERO
		var inside: bool = view_container != null and Rect2(Vector2.ZERO, view_container.size).has_point(local)
		down = inside and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		pressed = down and not _hold_prev_down
		screen_pos = local
		point = ground_at(local) if inside else Vector3(INF, 0.0, INF)
	_hold_prev_down = down
	var hk: String = game.hover_kind(state.index) if game.has_method("hover_kind") else ""
	if pressed and not _hold_active:
		if hk == "ballista":
			_begin_hold(point if is_finite(point.x) else cursor_pos, screen_pos)
		elif is_pad and (hk == "lumber" or hk == "mine"):
			game.click_world(state.index, point)
		elif is_pad and hk == "" and game.has_method("_hint_gather_guide"):
			game._hint_gather_guide(state.index)
	if _hold_active:
		_tick_hold(delta, down)


## 开始长按（选中弩炮按下时）。测试可直接调用后逐帧 _tick_hold(delta, true/false)。
func _begin_hold(point: Vector3, screen_pos: Vector2) -> void:
	_hold_active = true
	_hold_fired = false
	_hold_time = 0.0
	_hold_point = point
	_hold_screen = screen_pos
	if _hold_ring != null:
		_hold_ring.show_at(_hold_screen, 0.001)


## 长按计时：按住累加并刷新圆形进度；满时触发快速发射（只触发一次）；松开时未触发则视为单击 → 打开瞄准面板。
func _tick_hold(delta: float, down: bool) -> void:
	if not _hold_active:
		return
	if down:
		if not _hold_fired:
			_hold_time += delta
			var ratio: float = clampf(_hold_time / GameConst.BALLISTA_HOLD_FIRE_TIME, 0.0, 1.0)
			if _hold_ring != null:
				_hold_ring.show_at(_hold_screen, ratio)
			if _hold_time >= GameConst.BALLISTA_HOLD_FIRE_TIME:
				_hold_fired = true
				if _hold_ring != null:
					_hold_ring.clear()
				game.quick_fire_ballista(state.index)
	else:
		var was_fired := _hold_fired
		var was_point := _hold_point
		_hold_active = false
		_hold_fired = false
		_hold_time = 0.0
		if _hold_ring != null:
			_hold_ring.clear()
		if not was_fired:
			# 短按松开 → 永远是打开瞄准面板（沿用世界点击入口：主机直接 open_aim_panel / 客户端本地开面板+发指令）
			game.click_world(state.index, was_point)


## 取消长按并隐藏进度环（面板打开/菜单/遥控/阵亡/分屏只读等）。
func _cancel_hold() -> void:
	_hold_active = false
	_hold_fired = false
	_hold_time = 0.0
	if _hold_ring != null:
		_hold_ring.clear()


func hold_progress_ratio() -> float:
	if not _hold_active or _hold_fired:
		return 0.0
	return clampf(_hold_time / GameConst.BALLISTA_HOLD_FIRE_TIME, 0.0, 1.0)


func is_hold_active() -> bool:
	return _hold_active


func _screen_of_world(world: Vector3) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	if camera.is_position_behind(world):
		return Vector2.ZERO
	return camera.unproject_position(world)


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
		cursor_node.visible = visible_now and is_local_control and input.is_gamepad()


## 十一阶段补充：悬停高亮——手柄用圆形光标位置；键鼠用鼠标在本分屏视口内的地面投影点。
## 由 GameManager.update_hover 统一判定自己岛上的可交互设施（弩炮/林场/矿场）并切换描边高亮。
func _update_hover() -> void:
	if game == null or state == null or not game.has_method("update_hover"):
		return
	if not is_local_control:
		_clear_hover()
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
