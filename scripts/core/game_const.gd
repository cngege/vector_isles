class_name GameConst
extends RefCounted
## 矢量群岛 · 二阶段全局常量：资源表、研究树、无人机/防卫数值、玩家配色。

const MAX_PLAYERS := 4
const MIN_PLAYERS := 2

const PLAYER_COLORS: Array = [
	Color(0.231373, 0.509804, 0.964706),
	Color(0.937255, 0.266667, 0.266667),
	Color(0.133333, 0.772549, 0.368627),
	Color(0.917647, 0.701961, 0.031373),
]
const PLAYER_NAMES: Array = ["蓝方", "红方", "绿方", "黄方"]
## 十阶段：每种颜色预置多个岛屿名（按玩家配色槽位：蓝/红/绿/黄），生成时在对应池内随机选一个并保证不重复。
## 颜色池互不重叠，所以红方/蓝方不会再出现同名岛（例如都叫「赤岩岛」）。
const ISLAND_NAMES_BY_SLOT: Array = [
	["青木岛", "雾隐岛", "碧波岛"],   # 蓝方
	["赤岩岛", "绯霞岛", "红枫岛"],   # 红方
	["苍翠岛", "翡翠岛", "青萝岛"],   # 绿方
	["金沙滩", "琥珀岛", "暖沙岛"],   # 黄方
]

## 十阶段：控制器断开提示（居中大字 + 持续小幅缩放）
const CONTROLLER_DISCONNECT_TEXT := "玩家控制器已经断开"
const CONTROLLER_DISCONNECT_PULSE_AMP := 0.06
const CONTROLLER_DISCONNECT_PULSE_SPEED := 4.6

## 资源表：数据驱动，新增资源只需追加一行（资源点 res_type 即其下标）
const RESOURCES: Array = [
	{"id": "wood", "name": "木头", "color": Color(0.62, 0.45, 0.24), "start": 40},
	{"id": "iron", "name": "铁", "color": Color(0.72, 0.76, 0.82), "start": 20},
	{"id": "copper", "name": "铜", "color": Color(0.85, 0.55, 0.25), "start": 10},
]

const RES_WOOD := 0
const RES_IRON := 1
const RES_COPPER := 2

## 基地与低血量反馈
const BASE_HP := 600
const LOW_HP_RATIO := 0.3

## 采集 / NPC（三阶段：NPC 每 3 分钟刷新一名；五阶段：树木/矿物采集变慢，矿物转入矿场内部）
const WORKER_COUNT := 2
const NPC_MAX := 6
const NPC_SPAWN_INTERVAL := 180.0
const GATHER_TIME := 1.1
const MINE_GATHER_TIME := 2.0
const MINE_TRIP_AMOUNT := 4
const MINE_EXIT_TIME := 1.2
const TRIP_AMOUNT := 10
const WORKER_SPEED := 5.0
const TREE_AMOUNT := 30
const ORE_AMOUNT := 40
const RESOURCE_RESPAWN_TIME := 20.0
## 九阶段：树木采集动画与自动补种——采集时缩小、耗尽消失；岛上存活树 ≤3 时立刻在别处（林场附近）长新树（生长动画）
const TREE_MIN_TREES := 3
const TREE_GROW_TIME := 0.55
const TREE_SHRINK_TIME := 0.22
const TREE_DEPLETE_TIME := 0.35
## 九阶段调整：补种新树围绕林场生成（距林场 4.2–8.5，拥挤时放宽到 11.0，且不超过 11.5）
const TREE_REGROW_MIN_DIST := 4.2
const TREE_REGROW_MAX_DIST := 8.5
const TREE_REGROW_FAR_DIST := 11.0
const TREE_REGROW_MAX_FROM_CAMP := 11.5
## 九阶段：采集飘字合并窗口（同一建筑短时间内的多次采集合并成一条，避免多个 NPC 同点飘字重叠）
const RESOURCE_FLOAT_MERGE_TIME := 0.30

## 弩炮（二阶段：伤害减半；三阶段：手动调整水平/垂直瞄准；五阶段：装填 10 秒 + 每箭消耗资源）
const BALLISTA_DAMAGE_BY_LEVEL: Array = [5, 10]
const BALLISTA_RELOAD_TIME := 10.0
const BALLISTA_FIRE_COOLDOWN := BALLISTA_RELOAD_TIME
const BALLISTA_BOLT_COST := {"wood": 10, "iron": 5, "copper": 1}
const BALLISTA_MAX_LEVEL := 2
const BALLISTA_COSTS: Array = [
	{"wood": 25, "iron": 15, "copper": 10},
	{"wood": 40, "iron": 25, "copper": 15},
]
const BALLISTA_SHOT_SPEED := 92.0
const BALLISTA_GRAVITY := 30.0
const BALLISTA_HIT_ANGLE_TOL := 6.0
const BALLISTA_HIT_RANGE_TOL := 30.0
const BALLISTA_ELEVATION_MIN := 15.0
const BALLISTA_ELEVATION_MAX := 75.0
const BALLISTA_AIM_STEP := 2.0
## 九阶段：长按方向键快速调整瞄准角度（按下后延迟 0.28 秒开始连续调整，速率 5→14 步/秒线性加速）
const BALLISTA_AIM_HOLD_DELAY := 0.28
const BALLISTA_AIM_HOLD_RAMP := 1.1
const BALLISTA_AIM_HOLD_RATE_START := 5.0
const BALLISTA_AIM_HOLD_RATE_MAX := 14.0
## 七阶段：为发射者随机生成“命中方位偏移”（不显示、初始瞄准不命中）。
## 九阶段调整：每次发射后重新随机（不再是全图固定），且新偏移与上一次至少相差 4°，保证后续几发都需要重新校准。
const BALLISTA_AIM_OFFSET_MIN := 8.0
const BALLISTA_AIM_OFFSET_MAX := 22.0
const BALLISTA_AIM_OFFSET_REROLL_MIN_DELTA := 4.0
## 十一阶段：鼠标/手柄光标点击弩炮设施打开瞄准面板的判定半径（水平面距离）
const BALLISTA_CLICK_RADIUS := 4.8
## 十二阶段：未打开瞄准面板、光标选中己方弩炮时——短按松开打开瞄准面板；按住 ≥0.55 秒快速发射（光标旁圆形进度满即发射）
const BALLISTA_HOLD_FIRE_TIME := 0.55
## 十二阶段：长按圆形进度环的半径（像素，HUD 屏幕空间）
const HOLD_RING_RADIUS := 16.0
## 十一阶段：研究/作战/积木面板长按上下键连续切换（按下立即 1 行 → 延迟 0.35 秒后 8→18 行/秒加速）
const PANEL_NAV_HOLD_DELAY := 0.35
const PANEL_NAV_HOLD_RAMP := 0.9
const PANEL_NAV_HOLD_RATE_START := 8.0
const PANEL_NAV_HOLD_RATE_MAX := 18.0
## 十一阶段补充：光标悬停在可交互设施（弩炮/林场/矿场）上时的高亮描边 + 地面光环 + 点击提示
## 判定半径按设施中心水平距离（弩炮与点击半径一致；林场/矿场按建筑占地略放宽）
const HOVER_RADIUS_BALLISTA := BALLISTA_CLICK_RADIUS
const HOVER_RADIUS_LUMBER := 4.4
const HOVER_RADIUS_MINE := 4.6
## 高亮描边由 HUD 按设施纸片网格投影的屏幕凸包绘制（深紫底 + 金纸主描边 + 亮金内芯三层，不覆盖建筑本体）
const HOVER_OUTLINE_INK := Color(0.164706, 0.141176, 0.211765, 1.0)
const HOVER_OUTLINE_COLOR := Color(1.0, 0.80, 0.28, 1.0)
const HOVER_OUTLINE_BRIGHT := Color(1.0, 0.96, 0.66, 1.0)
## 地面光环（金纸圆环）：半宽 0.14、半径略大于建筑占地；悬停时呼吸缩放/透明度
const HOVER_RING_HALF_WIDTH := 0.14
const HOVER_RING_COLOR := Color(1.0, 0.82, 0.38, 0.95)
const HOVER_RING_RADIUS_BALLISTA := 3.8
const HOVER_RING_RADIUS_LUMBER := 4.7
const HOVER_RING_RADIUS_MINE := 4.15
const HOVER_PROMPT_BALLISTA := "点击：瞄准发射"
const HOVER_PROMPT_LUMBER := "点击：指派砍伐"
const HOVER_PROMPT_MINE := "点击：指派挖矿"
const HOVER_PROMPT_COLOR := Color(1.0, 0.94, 0.62, 1.0)

## 研究树（顺序即面板顺序）
const RESEARCH_TECHS: Array = [
	{
		"id": "power_plant", "name": "发电厂",
		"desc": "为无人机生产线与苍穹供电；生产无人机时每秒消耗 1 木头",
		"cost": {"wood": 30, "iron": 20, "copper": 10},
		"time": 14.0, "requires": [], "placeholder": false,
	},
	{
		"id": "power_plant_l2", "name": "发电厂升级 I",
		"desc": "无人机生产时间 25 → 20 秒",
		"cost": {"wood": 40, "iron": 35, "copper": 20},
		"time": 18.0, "requires": ["power_plant"], "placeholder": false,
	},
	{
		"id": "power_plant_l3", "name": "发电厂升级 II",
		"desc": "无人机生产时间 20 → 15 秒",
		"cost": {"wood": 55, "iron": 50, "copper": 30},
		"time": 22.0, "requires": ["power_plant_l2"], "placeholder": false,
	},
	{
		"id": "ballista", "name": "弩炮图纸",
		"desc": "解锁基地弩炮（远程抛射武器）",
		"cost": {"wood": 25, "iron": 15, "copper": 10},
		"time": 12.0, "requires": [], "placeholder": false,
	},
	{
		"id": "drone_factory", "name": "无人机生产线发射塔",
		"desc": "生产 + 发射二合一；生产无人机需要发电厂供电",
		"cost": {"wood": 40, "iron": 25, "copper": 15},
		"time": 18.0, "requires": [], "placeholder": false,
	},
	{
		"id": "drone_bomb", "name": "无人机航弹",
		"desc": "可为无人机挂载航弹，命中后爆炸并造成伤害",
		"cost": {"wood": 20, "iron": 25, "copper": 15},
		"time": 12.0, "requires": ["drone_factory"], "placeholder": false,
	},
	{
		"id": "drone_bomb_slot", "name": "双弹挂架",
		"desc": "无人机挂载槽位 1 → 2 枚（每枚航弹伤害为原伤害的一半，两枚合计与旧版相同）",
		"cost": {"wood": 25, "iron": 35, "copper": 25},
		"time": 16.0, "requires": ["drone_bomb"], "placeholder": false,
	},
	{
		"id": "drone_autopilot", "name": "无人机自动飞控",
		"desc": "自动飞向敌岛随机目标；成功/失败各 50% 概率（失败则飞丢）",
		"cost": {"wood": 25, "iron": 20, "copper": 30},
		"time": 20.0, "requires": ["drone_factory"], "placeholder": false,
	},
	{
		"id": "drone_programmable", "name": "无人机编程飞控",
		"desc": "用积木程序控制无人机：前往/等待/投放/返航",
		"cost": {"wood": 30, "iron": 30, "copper": 30},
		"time": 20.0, "requires": ["drone_factory"], "placeholder": false,
	},
	{
		"id": "drone_remote", "name": "无人机远控飞控",
		"desc": "手动遥控无人机，显示 30×30 雷达扫描屏",
		"cost": {"wood": 30, "iron": 30, "copper": 40},
		"time": 22.0, "requires": ["drone_factory"], "placeholder": false,
	},
	{
		"id": "sky_guard", "name": "“苍穹”防卫系统",
		"desc": "自动拦截抵近飞行器；正常工作需要发电厂供电",
		"cost": {"wood": 45, "iron": 55, "copper": 35},
		"time": 25.0, "requires": [], "placeholder": false,
	},
	{
		"id": "sky_guard_l2", "name": "“苍穹”升级 I",
		"desc": "拦截弹冷却时间 -2 秒（15 → 13 秒）",
		"cost": {"wood": 40, "iron": 50, "copper": 30},
		"time": 20.0, "requires": ["sky_guard"], "placeholder": false,
	},
	{
		"id": "sky_guard_l3", "name": "“苍穹”升级 II",
		"desc": "拦截弹冷却时间 -2 秒（13 → 11 秒）",
		"cost": {"wood": 50, "iron": 60, "copper": 40},
		"time": 22.0, "requires": ["sky_guard_l2"], "placeholder": false,
	},
	{
		"id": "sky_guard_l4", "name": "“苍穹”升级 III",
		"desc": "拦截弹冷却时间 -2 秒（11 → 9 秒）",
		"cost": {"wood": 60, "iron": 70, "copper": 50},
		"time": 24.0, "requires": ["sky_guard_l3"], "placeholder": false,
	},
]

## 研究所
const LAB_HP := 150
const LAB_RESPAWN_TIME := 25.0

## 无人机
const DRONE_BODY_COST := {"wood": 30, "iron": 20, "copper": 10}
const DRONE_BOMB_COST := {"iron": 15, "copper": 10}
const DRONE_SPEED := 20.0
const DRONE_TURN_RATE := 2.4
## 手动远控加速：长按加速键（键鼠 Shift / 手柄 RT-ZR）时飞行速度提高 1/3（×4/3）。
const DRONE_BOOST_MULT := 4.0 / 3.0
## 九阶段：每枚航弹伤害减半（120 → 60）；默认 1 个挂载槽位，研究「双弹挂架」后 2 个槽位。
const DRONE_BOMB_DAMAGE := 60
const DRONE_BOMB_SLOTS_BASE := 1
const DRONE_BOMB_SLOTS_DUAL := 2
const DRONE_CONTACT_DIST := 9.0
const DRONE_ALTITUDE := 10.0
const DRONE_MAX_LIFETIME := 24.0
## 九阶段：手动远控存活时间 +50%（24 → 36 秒），给新手更多操作容错；自动/编程飞控不变。
const DRONE_REMOTE_LIFETIME_MULT := 1.5
const DRONE_DETONATE_RADIUS := 14.0
const DRONE_PRODUCTION_TIME := 25.0
## 七阶段：发电厂等级 → 无人机生产时间（Lv1/Lv2/Lv3）
const DRONE_PRODUCTION_TIME_BY_POWER: Array = [25.0, 20.0, 15.0]
const POWER_PLANT_WOOD_PER_SECOND := 1

## 无人机积木编程（七阶段框架）
const DRONE_PROGRAM_MAX_BLOCKS := 6
const DRONE_PROGRAM_MAX_REPEAT := 5
const DRONE_PROGRAM_MAX_RUNTIME := 25.0
const DRONE_PROGRAM_DEFAULT := {
	"name": "默认突袭",
	"repeat": 1,
	"blocks": [
		{"type": "goto", "target": "enemy_base"},
		{"type": "drop_bomb", "when": "in_range"},
		{"type": "return_home"},
	],
}
const DRONE_BLOCKS: Array = [
	{
		"type": "goto", "name": "前往",
		"targets": ["enemy_base", "enemy_lab", "enemy_npc", "enemy_locked"],
		"target_names": ["敌方基地", "敌方研究所", "敌方 NPC", "最近敌方基地"],
	},
	{
		"type": "wait", "name": "等待",
		"values": [0.5, 1.0, 2.0, 3.0],
	},
	{
		"type": "drop_bomb", "name": "投放航弹",
		"whens": ["in_range", "now"],
		"when_names": ["到达目标后", "立即"],
	},
	{
		"type": "return_home", "name": "返航",
	},
]
## 十一阶段：自动飞控成功/失败概率各 50%（原 70% 飞丢）；roll < 0.5 判飞丢
const AUTOPILOT_LOST_CHANCE := 0.5
const AUTOPILOT_LOST_OFFSET := 70.0

## 远控雷达
const RADAR_GRID := 30
const RADAR_CELL_WORLD := 10.0
const RADAR_SCAN_TIME := 5.0
const RADAR_REVEAL_RADIUS := 3
## 九阶段：雷达己方标记 code 偏移（避免与敌方 1+p / 100+p / 200+p / 300+p 冲突）
const RADAR_OWN_ISLAND_CODE := 10
const RADAR_OWN_BASE_CODE := 110
const RADAR_OWN_LAB_CODE := 210
const RADAR_OWN_NPC_CODE := 310

## “苍穹”防卫（三阶段：基础冷却 15 秒，可研究升级每级 -2 秒；拦截弹需手动装填）
const SKY_GUARD_RADIUS := 85.0
const SKY_GUARD_COOLDOWN := 15.0
const AA_COOLDOWN_STEP := 2.0
const AA_MAX_LEVEL := 4
const AA_MAX_AMMO := 4
const AA_MIN_COOLDOWN := 3.0
const INTERCEPTOR_COST := {"iron": 10, "copper": 5}
const INTERCEPTOR_SPEED := 60.0

## 建筑位置（岛屿本地坐标）
const LAB_OFFSET := Vector3(-9.5, 0.0, -7.5)
const PAD_OFFSET := Vector3(9.5, 0.0, -7.5)
const SKY_GUARD_OFFSET := Vector3(0.0, 0.0, -11.5)
const POWER_PLANT_OFFSET := Vector3(0.0, 0.0, 12.5)
const BALLISTA_OFFSETS: Array = [Vector3(-7.0, 0.0, 6.5), Vector3(7.0, 0.0, 6.5)]

## 建筑占位半径（八阶段：林场/矿场生成时避让；也预留未来建筑位置）
const SITE_RADIUS_BASE := 6.5
const SITE_RADIUS_LAB := 5.0
const SITE_RADIUS_PAD := 5.0
const SITE_RADIUS_SKY := 4.0
const SITE_RADIUS_POWER := 4.5
const SITE_RADIUS_BALLISTA := 3.0
const SITE_RADIUS_CAMP := 3.2

## 九阶段：岛屿面积 ×1.5（半径按 √1.5 ≈ 1.2247 放大；形状另由不规则轮廓控制）
const ISLAND_AREA_SCALE := 1.5

static func resource_ids() -> Array:
	var ids: Array = []
	for r in RESOURCES:
		ids.append(String(r["id"]))
	return ids


static func resource_name(res_index: int) -> String:
	return String(RESOURCES[res_index]["name"])


static func resource_name_by_id(id: String) -> String:
	for r in RESOURCES:
		if String(r["id"]) == id:
			return String(r["name"])
	return id


static func resource_label(res_index: int) -> String:
	return resource_name(res_index)


static func resource_index(id: String) -> int:
	for i in range(RESOURCES.size()):
		if String(RESOURCES[i]["id"]) == id:
			return i
	return -1


static func tech_def(id: String) -> Dictionary:
	for t in RESEARCH_TECHS:
		if String(t["id"]) == id:
			return t
	return {}


static func tech_index(id: String) -> int:
	for i in range(RESEARCH_TECHS.size()):
		if String(RESEARCH_TECHS[i]["id"]) == id:
			return i
	return -1


static func player_color(index: int) -> Color:
	return PLAYER_COLORS[index % PLAYER_COLORS.size()]


static func player_name(index: int) -> String:
	return PLAYER_NAMES[index % PLAYER_NAMES.size()]


## 十阶段：按颜色槽位从预置池随机选一个未使用过的岛名。
## 正常情况各颜色池互不重叠 → 1 次 rng 抽取且必不重复；若出现同池多次调用（或未来人数扩展）则显式跳过已用名并回退到全池未用名。
static func pick_island_name(index: int, used: Dictionary, rng: RandomNumberGenerator) -> String:
	var pool: Array = ISLAND_NAMES_BY_SLOT[index % ISLAND_NAMES_BY_SLOT.size()]
	var unused: Array = []
	for n in pool:
		if not used.has(String(n)):
			unused.append(String(n))
	if unused.is_empty():
		for arr in ISLAND_NAMES_BY_SLOT:
			for n in arr:
				if not used.has(String(n)):
					unused.append(String(n))
	if unused.is_empty():
		unused = pool
	return String(unused[rng.randi_range(0, unused.size() - 1)])


## 自动飞控是否飞丢：roll ∈ [0,1)。返回 true = 飞丢。
static func autopilot_is_lost(roll: float) -> bool:
	return roll < AUTOPILOT_LOST_CHANCE


## 弩炮抛物瞄准：给定水平距离时，可命中该距离所需的理论仰角（度）。
static func ballista_elevation_for(distance: float) -> float:
	var ratio: float = clampf(distance * BALLISTA_GRAVITY / (BALLISTA_SHOT_SPEED * BALLISTA_SHOT_SPEED), 0.0, 1.0)
	return rad_to_deg(0.5 * asin(ratio))


## 弩炮抛物瞄准：给定仰角时的理论射程。
static func ballista_range_for(elevation_deg: float) -> float:
	var e: float = deg_to_rad(elevation_deg)
	return BALLISTA_SHOT_SPEED * BALLISTA_SHOT_SPEED * sin(2.0 * e) / BALLISTA_GRAVITY


## 九阶段：弩炮瞄准解算（多目标共用）。返回目标距离/方位/偏差/理论射程/是否命中/建议仰角。
## aim_bearing 是面板显示角；实际弹道方向 = aim_bearing - 当前命中偏移 aim_offset（每次发射后重新随机）。
static func ballista_aim_solution(aim_bearing: float, aim_elevation: float, aim_offset: float, origin: Vector3, target_pos: Vector3) -> Dictionary:
	var to_target: Vector3 = target_pos - origin
	var dist := Vector2(to_target.x, to_target.z).length()
	var target_bearing := rad_to_deg(atan2(to_target.x, to_target.z))
	var effective_bearing: float = aim_bearing - aim_offset
	var diff := wrapf(effective_bearing - target_bearing, -180.0, 180.0)
	var range_now := ballista_range_for(aim_elevation)
	var apex := pow(BALLISTA_SHOT_SPEED * sin(deg_to_rad(aim_elevation)), 2.0) / (2.0 * BALLISTA_GRAVITY)
	return {
		"dist": dist,
		"target_bearing": target_bearing,
		"bearing_diff": diff,
		"effective_bearing": effective_bearing,
		"range": range_now,
		"range_diff": range_now - dist,
		"apex": apex,
		"hit": absf(diff) <= BALLISTA_HIT_ANGLE_TOL and absf(range_now - dist) <= BALLISTA_HIT_RANGE_TOL,
		"suggested": ballista_elevation_for(dist),
	}


## 发电厂等级（0=未研究，1-3）对应的无人机生产时间。
static func drone_production_time_for_power(level: int) -> float:
	var idx: int = clampi(level - 1, 0, DRONE_PRODUCTION_TIME_BY_POWER.size() - 1)
	return float(DRONE_PRODUCTION_TIME_BY_POWER[idx])


## 十二阶段：岛屿上所有设施（基地/研究所/林场/矿场/弩炮/无人机发射塔/发电厂/苍穹塔）的视觉整体缩放。
## 只作用于设施根节点 scale（子网格/标签/纸片投影/悬停高亮随之缩放）；逻辑坐标、占位、点击/悬停半径不变。
const FACILITY_VISUAL_SCALE := 0.8
## 十二阶段：NPC（Worker）视觉整体缩放（只作用于 Worker 根节点，逻辑坐标/槽位/寻路半径不变）。
const NPC_VISUAL_SCALE := 0.8

