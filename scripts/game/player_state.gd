class_name PlayerState
extends Node
## 一位玩家的对局状态：资源、研究树、研究所、NPC、弩炮、无人机、基地耐久。

signal changed
signal eliminated(player)
signal research_completed(tech_id)
## 十一阶段：无人机主体生产完成（供「自动起飞」在完成后自动发射）
signal drone_produced


var index := 0
var display_name := ""
var island_name := ""
var color := Color.WHITE
var kind := "keyboard"
var joy_device := -1

## 资源：id -> int（id 来自 GameConst.RESOURCES）
var resources: Dictionary = {}

## 基地
var base_hp := GameConst.BASE_HP
var alive := true

## 弩炮
var ballista_level := 0
var ballista_nodes: Array = []
var cooldown := 0.0
## 弩炮瞄准（三阶段：水平方位角 / 垂直仰角，度）
var aim_bearing := 0.0
var aim_elevation := 45.0
## 九阶段：首次打开瞄准面板时自动对准最近敌人一次；之后重开面板不再刷新角度
var aim_initialized := false
## 八阶段：为发射者随机生成的命中方位偏移（九阶段起每次发射后重新随机）；装填后当前角度重置
var ballista_aim_offset := 0.0
var aim_reset := false

## 八阶段：发电厂（1-3级）与无人机生产供电
var power_plant_level := 0

## NPC（原工人）
var workers: Array = []
var npc_spawn_timer := GameConst.NPC_SPAWN_INTERVAL

## 研究
var research: Dictionary = {}
var current_research := ""
var research_elapsed := 0.0
var lab_alive := true
var lab_respawn_timer := 0.0
var lab_node: Node3D = null
var drone_pad_node: Node3D = null
var sky_guard_node: Node3D = null

## 无人机
var drone_ready := false
## 九阶段：当前挂载的航弹数量（默认槽位 1；研究「双弹挂架」后 2）
var drone_bombs := 0
var drone_has_bomb: bool:
	get:
		return drone_bombs > 0
var drone_controller := ""
## 十一阶段：自动飞控「自动起飞」开关（研究自动飞控并选择自动飞控后可用；生产完成后自动发射）
var drone_auto_launch := false
var drone: Node = null
var drone_production_timer := 0.0
var drone_production_total := 0.0
var drone_production_fuel_acc := 0.0
var drone_production_stalled := false
## 七阶段：无人机积木程序（JSON 字典，避免运行时执行任意代码）
var drone_program: Dictionary = {}
var sky_guard_cooldown := 0.0
## “苍穹”拦截弹：手动装填（三阶段）
var aa_ammo := 0
var aa_hint_timer := 0.0

## 结算统计
var drones_launched := 0
var interceptors_fired := 0
var damage_dealt := 0
var damage_taken := 0
var eliminated_at := -1.0

## 场景引用
var island: Island = null


func _ready() -> void:
	for r in GameConst.RESOURCES:
		resources[String(r["id"])] = int(r["start"])
	for t in GameConst.RESEARCH_TECHS:
		research[String(t["id"])] = "locked"
	drone_program = GameConst.DRONE_PROGRAM_DEFAULT.duplicate(true)
	_refresh_research_states()
	set_process(true)


func _process(delta: float) -> void:
	if not alive:
		return
	if cooldown > 0.0:
		cooldown = maxf(0.0, cooldown - delta)
		if cooldown == 0.0:
			emit_changed()
	if sky_guard_cooldown > 0.0:
		sky_guard_cooldown = maxf(0.0, sky_guard_cooldown - delta)
	if aa_hint_timer > 0.0:
		aa_hint_timer = maxf(0.0, aa_hint_timer - delta)
	if not lab_alive:
		lab_respawn_timer = maxf(0.0, lab_respawn_timer - delta)
		if lab_respawn_timer == 0.0 and alive:
			lab_alive = true
			if lab_node != null and is_instance_valid(lab_node):
				lab_node.visible = true
			emit_changed()
	if npc_spawn_timer > 0.0:
		npc_spawn_timer = maxf(0.0, npc_spawn_timer - delta)
	if drone_production_timer > 0.0:
		# 八阶段：发电厂每秒消耗 1 木头；木头耗尽时生产暂停
		if get_resource("wood") <= 0:
			drone_production_stalled = true
		else:
			drone_production_stalled = false
			drone_production_timer = maxf(0.0, drone_production_timer - delta)
			drone_production_fuel_acc += delta
			while drone_production_fuel_acc >= 1.0 and get_resource("wood") > 0:
				resources["wood"] = get_resource("wood") - GameConst.POWER_PLANT_WOOD_PER_SECOND
				drone_production_fuel_acc -= 1.0
				emit_changed()
			if drone_production_timer == 0.0:
				drone_ready = true
				drone_production_fuel_acc = 0.0
				drone_production_stalled = false
				emit_changed()
				# 十一阶段：通知管理器（自动起飞开关开启时自动发射）
				drone_produced.emit()
	if current_research != "":
		_tick_research(delta)


# ---------------------------------------------------------------- 资源

func get_resource(id: String) -> int:
	return int(resources.get(id, 0))


func add_resource_by_index(res_index: int, amount: int) -> void:
	var key := String(GameConst.RESOURCES[res_index]["id"])
	resources[key] = int(resources.get(key, 0)) + amount
	emit_changed()


func add_resource(id: String, amount: int) -> void:
	resources[id] = int(resources.get(id, 0)) + amount
	emit_changed()


func can_afford(cost: Dictionary) -> bool:
	for key in cost.keys():
		if get_resource(String(key)) < int(cost[key]):
			return false
	return true


func spend(cost: Dictionary) -> void:
	for key in cost.keys():
		resources[String(key)] = get_resource(String(key)) - int(cost[key])
	emit_changed()


func cost_text(cost: Dictionary) -> String:
	var parts: Array = []
	for r in GameConst.RESOURCES:
		var id := String(r["id"])
		if cost.has(id):
			parts.append("%s%d" % [String(r["name"]), int(cost[id])])
	return " ".join(parts)


func resource_line() -> String:
	var parts: Array = []
	for r in GameConst.RESOURCES:
		parts.append("%s %d" % [String(r["name"]), get_resource(String(r["id"]))])
	return "   ".join(parts)


# ---------------------------------------------------------------- 研究

func _refresh_research_states() -> void:
	for t in GameConst.RESEARCH_TECHS:
		var id := String(t["id"])
		if String(research.get(id, "locked")) == "done":
			continue
		if id == current_research:
			research[id] = "researching"
			continue
		var ok := true
		for req in t["requires"]:
			if String(research.get(String(req), "locked")) != "done":
				ok = false
				break
		research[id] = "available" if ok else "locked"


func tech_state(tech_id: String) -> String:
	return String(research.get(tech_id, "locked"))


func tech_done(tech_id: String) -> bool:
	return tech_state(tech_id) == "done"


func tech_available(tech_id: String) -> bool:
	return tech_state(tech_id) == "available"


func research_progress_ratio() -> float:
	if current_research == "":
		return 0.0
	var def := GameConst.tech_def(current_research)
	if def.is_empty():
		return 0.0
	return clampf(research_elapsed / float(def["time"]), 0.0, 1.0)


func start_research(tech_id: String) -> String:
	if not alive:
		return "基地已被摧毁"
	if not lab_alive:
		return "研究所已被摧毁（%d 秒后修复）" % ceili(lab_respawn_timer)
	if current_research != "":
		var cur := GameConst.tech_def(current_research)
		return "已有研究进行中：%s" % String(cur.get("name", current_research))
	if tech_state(tech_id) != "available":
		return "尚未满足前置科技"
	var def := GameConst.tech_def(tech_id)
	if def.is_empty():
		return "未知科技"
	if not can_afford(def["cost"]):
		return "资源不足：需要 %s" % cost_text(def["cost"])
	spend(def["cost"])
	current_research = tech_id
	research_elapsed = 0.0
	research[tech_id] = "researching"
	emit_changed()
	return "开始研究：%s（%.0f 秒）" % [String(def["name"]), float(def["time"])]


func _tick_research(delta: float) -> void:
	var def := GameConst.tech_def(current_research)
	if def.is_empty():
		current_research = ""
		return
	research_elapsed += delta
	if research_elapsed >= float(def["time"]):
		var finished := current_research
		research[finished] = "done"
		current_research = ""
		research_elapsed = 0.0
		_refresh_research_states()
		emit_changed()
		research_completed.emit(finished)


func destroy_lab() -> void:
	if not lab_alive:
		return
	lab_alive = false
	lab_respawn_timer = GameConst.LAB_RESPAWN_TIME
	if lab_node != null and is_instance_valid(lab_node):
		lab_node.visible = false
	if current_research != "":
		research[current_research] = "available"
		current_research = ""
		research_elapsed = 0.0
		_refresh_research_states()
	emit_changed()


func available_controllers() -> Array:
	var list: Array = []
	if tech_done("drone_autopilot"):
		list.append("auto")
	if tech_done("drone_remote"):
		list.append("remote")
	if tech_done("drone_programmable"):
		list.append("programmable")
	return list


## 九阶段：无人机挂载槽位数量（默认 1；研究「双弹挂架」后 2）。
func bomb_slots() -> int:
	if tech_done("drone_bomb_slot"):
		return GameConst.DRONE_BOMB_SLOTS_DUAL
	return GameConst.DRONE_BOMB_SLOTS_BASE


## 已完成研究数量（结算用）
func research_done_count() -> int:
	var n := 0
	for t in GameConst.RESEARCH_TECHS:
		if tech_done(String(t["id"])):
			n += 1
	return n


# ---------------------------------------------------------------- “苍穹”防卫（三阶段）

func aa_level() -> int:
	if not tech_done("sky_guard"):
		return 0
	var lv := 1
	if tech_done("sky_guard_l2"):
		lv += 1
	if tech_done("sky_guard_l3"):
		lv += 1
	if tech_done("sky_guard_l4"):
		lv += 1
	return mini(lv, GameConst.AA_MAX_LEVEL)


func aa_cooldown_max() -> float:
	var lv := aa_level()
	if lv <= 0:
		return 0.0
	return maxf(GameConst.AA_MIN_COOLDOWN, GameConst.SKY_GUARD_COOLDOWN - GameConst.AA_COOLDOWN_STEP * float(lv - 1))


func aa_ammo_line() -> String:
	return "苍穹 %d/%d" % [aa_ammo, GameConst.AA_MAX_AMMO]


## 手动装填一枚拦截弹（消耗物资；可装填多枚，上限 AA_MAX_AMMO）
func aa_reload() -> String:
	if not tech_done("sky_guard"):
		return "需先研究“苍穹”防卫系统"
	if aa_ammo >= GameConst.AA_MAX_AMMO:
		return "拦截弹已满（%d/%d）" % [aa_ammo, GameConst.AA_MAX_AMMO]
	if not can_afford(GameConst.INTERCEPTOR_COST):
		return "资源不足：装填需要 %s" % cost_text(GameConst.INTERCEPTOR_COST)
	spend(GameConst.INTERCEPTOR_COST)
	aa_ammo += 1
	emit_changed()
	return "装填拦截弹：%d/%d（冷却 %.0f 秒 / 弹）" % [aa_ammo, GameConst.AA_MAX_AMMO, aa_cooldown_max()]


# ---------------------------------------------------------------- NPC

func npc_line() -> String:
	return "NPC %d/%d" % [workers.size(), GameConst.NPC_MAX]


func add_worker(worker: Node) -> void:
	workers.append(worker)


func remove_worker(worker: Node) -> void:
	workers.erase(worker)
	emit_changed()


func alive_npc_count() -> int:
	var n := 0
	for w in workers:
		if is_instance_valid(w):
			n += 1
	return n


# ---------------------------------------------------------------- 弩炮

func next_ballista_cost() -> Dictionary:
	if ballista_level >= GameConst.BALLISTA_MAX_LEVEL:
		return {}
	return GameConst.BALLISTA_COSTS[ballista_level]


func ballista_damage() -> int:
	if ballista_level <= 0:
		return 0
	var idx := clampi(ballista_level - 1, 0, GameConst.BALLISTA_DAMAGE_BY_LEVEL.size() - 1)
	return int(GameConst.BALLISTA_DAMAGE_BY_LEVEL[idx])


# ---------------------------------------------------------------- 基地

func is_low_hp() -> bool:
	return alive and base_hp <= int(GameConst.BASE_HP * GameConst.LOW_HP_RATIO)


func take_damage(amount: int) -> void:
	if not alive:
		return
	damage_taken += amount
	base_hp = maxi(0, base_hp - amount)
	emit_changed()
	if base_hp <= 0:
		alive = false
		eliminated.emit(self)


func emit_changed() -> void:
	changed.emit()
