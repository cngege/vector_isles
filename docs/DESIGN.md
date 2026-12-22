# 设计说明 · 矢量群岛：飞控战争（八阶段）

## 1. 场景与运行流程

```
main_menu.tscn ──(开始游戏)──> join_screen.tscn ──(≥2 人且全部准备 + 3s)──> game.tscn
     │                              │                                             │
  固定 3D 背景                   固定 3D 背景                               固定环境 + 运行时岛屿
  共享环境资源                   共享环境资源                                Esc/START → 暂停菜单
```

固定元素（天空盒/海面/太阳/远景装饰岛）**序列化在场景文件**中，且三个场景共享
`assets/env/*.tres`（Environment / Sky / ProceduralSkyMaterial / 海面网格与材质 / 远景岛），
避免一阶段的复制漂移。岛屿、建筑、NPC、资源点在对局开始时随机生成。

## 2. 模块边界

| 模块 | 职责 | 关键约束 |
|------|------|----------|
| `game_const.gd` | 资源表、研究树、弩炮/NPC/无人机/防卫数值、配色、自动飞控 50%、面板长按常量、弩炮点击半径 | 数据驱动；新增资源/科技主要改这里 |
| `game_settings.gd` | 全局设置读写（`GameSettings`）：`load_all/save_all`、三人分屏布局 `get/set_three_player_layout`、布局中文名；兼容 `video/fullscreen`、`audio/volume`，新增 `video/three_player_layout` | 主菜单与对局共用；缺失/非法回退默认（`equal_area`） |
| `game_session.gd` | 跨场景玩家名单（静态类） | 只由集结界面写入；对局只读（空名单时仅编辑器调试兜底） |
| `visibility.gd` | **渲染层单一所有者**：公共层 1 + 玩家岛层 2..5 | 所有视觉对象必须经它声明层，禁止手写层号 |
| `input_source.gd` | 玩家输入源抽象（键鼠/手柄动作语义 + 边沿检测 + `nav_hold_vector()` 持续按住导航） | 动作映射集中一处；AI/网络玩家可实现同一接口 |
| `join_roster.gd` | 集结规则纯逻辑（人数/准备/锁定） | 不依赖场景树，可单测 |
| `join_screen.gd` | 设备输入 → 名单；倒计时；写名单并切场景；**返回主菜单**（按钮 / Esc / 手柄 START） | 开战后 `close()` |
| `gamepad_map.gd` | 逻辑手柄按键映射：标准 XInput 与 Nintendo Switch Pro（AB/XY 交换）检测 | 菜单/输入/提示统一入口 |
| `ui_style.gd` / `ui_backdrop.gd` | 卡通风 UI 调色板/StyleBox 工具、薄荷绿星光背景绘制 | 六阶段 UI 风格 |
| `drone_program.gd` | 积木程序数据模型、校验、摘要、JSON 序列化与 `user://` 存档 | 不执行动态代码 |
| `drone_program_runner.gd` | 积木解释器（5Hz、超时保护），调用 GameManager/Drone 受限接口 | 程序一定结束 |
| `game_manager.gd` | 岛屿与玩家初始化、分屏（含三人两种布局/背景）、输入路由（`click_world` 点击弩炮设施/采集）、研究/NPC/无人机/防卫/胜负/菜单、自动起飞、自动飞控 50% | 玩家命令（采集/建造/研究/发射/自动起飞）的唯一入口 |
| `island_builder.gd` | 随机地形 + 摆放建筑/资源节点 + 生成环形导航网格 | 只做岛屿组成；网格原语在 `mesh_kit.gd`，建筑与导航在 `buildings.gd` |
| `mesh_kit.gd` | 通用网格/材质/3D 标签/字体工具库 | 不负责渲染层（由 Visibility 统一写入） |
| `buildings.gd` | 基地/林场/矿场/研究所/无人机发射塔/苍穹塔/发电厂/弩炮/导航区域；为弩炮/林场/矿场挂 `Highlight`（`FacilityHighlight`） | 构建后写入本岛渲染层 |
| `facility_highlight.gd` | 可交互设施悬停高亮：地面金纸光环 + 悬浮操作提示 + 设施纸片网格投影凸包（`outline_local_points(camera)`，缓存）供 HUD 描边；悬停时隐藏原名称标签 | 不复制建筑网格做外壳（剪纸网格绕序不统一）；随设施渲染层；`set_active` 切换 |
| `player_state.gd` | 资源、研究状态机、研究所、NPC 列表、弩炮/无人机状态（含 `drone_auto_launch`、`drone_produced` 信号）、苍穹弹药/等级、瞄准角、结算统计、基地耐久 | 信号 changed / eliminated / research_completed / drone_produced |
| `resource_node.gd` | 资源点：树木（地表，有限单棵/采集缩小/耗尽补种）/ 矿脉（`subsurface`，矿场内部，无地表模型，`infinite` 无限可采） | `is_harvestable()` / `subsurface` / `infinite` 供 NPC 判断 |
| `worker.gd` | NPC 剪纸小人（`Body` 合并纸片网格 + `Marker` + `Shadow`）；IDLE→MOVE→GATHER / MINE_MOVE→MINE→MINE_EXIT；NavigationAgent3D 寻路 + 槽位 + 同岛排斥；矿场内部隐藏采集；`is_idle()/is_mining()/is_chopping()` 供分配 | 树木地表采集 1.1 秒；矿场内部隐藏 2.0 秒并同时产出所有矿脉类型；采集后在对应建筑上方飘字；目标失效时保持原工种 |
| `drone.gd` | 无人机：自动飞控（成功/失败各 50%）/ 远控飞控 / 编程飞控 / 30×30 雷达扫描（敌方 + 己方薄荷绿标记） | 挂载枚数 `bombs` 决定伤害与可投次数；远控 36 秒、其余 24 秒；公共层可见 |
| `interceptor.gd` | “苍穹”拦截导弹 | 命中回调由管理器注入 |
| `explosion.gd` | 通用爆炸特效 | 层由调用方声明（攻防双方可见） |
| `projectile.gd` | 弩箭抛物线（时长/弧高可参数化） | 可被拦截（`intercept()`）；命中爆炸+回调 |
| `player_rig.gd` | 每玩家相机（放大 1.5×，可缩放到 2.2）、手柄圆形光标、屏幕震动、输入状态机（含瞄准面板与无人机引爆、面板长按连发、`click_world` 采集/点弩炮） | 状态机：菜单 > 面板 > 无人机遥控（含引爆）> 常规；F/X 不再打开瞄准面板 |
| `player_hud.gd` | 简化左上角信息（仅岛名+血条）、物资面板（合并资源/研究/NPC/弩炮/苍穹/发电厂/无人机状态/自动起飞）、研究/作战（8 行）/瞄准面板（含弹道预览）、30×30 雷达屏、低血量红框、受击闪屏、紧凑模式、按设备按键提示、淘汰观战模式、**悬停描边层 `HoverOutline`（屏幕空间凸包三层金描边）** | 每个 HUD 位于该玩家的 SubViewport 内 |
| `main_menu.gd` | 主菜单（左选项/右 Logo）与设置页（**基础设置 / 手柄按键介绍两分页**；全屏 / 三人分屏切换 / 主音量；`GameSettings` 持久化） | 设置改动即时生效并保存；分页切换时面板 700×590 ↔ 1180×750 |
| `gamepad_guide.gd` | `GamepadGuide`：设置页「手柄按键介绍」的代码手绘页面（Xbox 布局手柄 + 11 条引线功能说明 + 未用键灰显 + Switch Pro 底注；`CALLOUTS` 数据接口） | 纯 `_draw()`，无外部图片；1080×460；主代理代码实现 + M4 子代理视觉复核迭代 |

## 3. 可见性模型（normative）

- 公共层 `1`：天空/海面/太阳等所有玩家可见的固定元素，以及无人机/爆炸等不属于某个岛的对象。
- 岛屿 i 的视觉层：`1 << (i + 1)`（玩家 0→层 2，1→层 3，2→层 4，3→层 5）。
- 相机 `cull_mask = 1 | 本岛层`：玩家只能看到自己的岛屿。
- 攻击反馈对象（弩箭、无人机弹道、爆炸）的层 = 攻方层|守方层（`Visibility.layers_for_players([attacker, defender])`），
  第三名玩家不可见；守方能看到来袭攻击与爆炸并获得受击闪屏（二阶段需求）。
- 3D 光标仅属于该玩家（公共层 + 本岛层）。
- 所有层声明必须经 `Visibility.apply_layers/layers_for_players`；`island_builder.gd` 在构建整岛后统一写入。

## 4. 输入模型

- 键盘/鼠标：鼠标点击与滚轮由 `GameManager._unhandled_input` 处理（射线投射到地面/缩放）；其余按键由
  `PlayerInputSource` 轮询并做边沿检测。
- 手柄：按设备号轮询 `Input.get_joy_*`（左摇杆移动、十字键缩放/菜单导航、右摇杆光标、A/X/Y/LB/RB/BACK/START）。
- `PlayerRig` 的状态机保证同一帧只走一个输入分支：
  `菜单 → 面板（导航/确认/关闭）→ 无人机遥控（转向）→ 常规（移动/采集/建造/发射/面板开关）`。
- 所有玩家命令都收敛到 `GameManager` 的同一组方法（`order_gather / build_ballista / fire_ballista /
  start_research / produce_drone / mount_bomb / launch_drone / ...`），为后续 AI/联机输入源留出接缝。
- 暂停菜单使用 `PROCESS_MODE_ALWAYS` + `get_tree().paused`，暂停时只响应菜单输入。
- 四阶段补强：
  - 主菜单/设置/暂停菜单增加**手柄 A 兜底激活**（`_activate_focus()`：Button 发 pressed、CheckButton 切换、
    HSlider 左右调整），即使 InputMap 的 `ui_accept` 未映射到手柄也能点击；
  - 按键提示按输入设备生成：`PlayerHUD.key_name(action)` 返回键鼠或手柄按键，HUD/面板/雷达/管理器提示统一使用；
  - 每个玩家只看到自己设备的提示，避免"键鼠玩家看到手柄按键"的割裂。
  - 结算画面：手柄 A 优先激活当前聚焦按钮（`_activate_settlement_focus()`），无聚焦按钮时才默认再来一局；
    B/START 返回主菜单，保证纯手柄玩家能离开结算画面。
  - 六阶段：`GamepadMap` 统一手柄物理按键——标准手柄 A=南/B=东/X=西/Y=北；Switch Pro 在 SDL 下按位置映射
    （物理 A=按钮1、物理 B=按钮0、物理 X=按钮3、物理 Y=按钮2），因此逻辑 A/B、X/Y 自动交换；检测基于
    `Input.get_joy_name` / `Input.get_joy_info`（含 switch/nintendo/joy-con/pro controller 关键词）。

## 5. 研究状态机

```
locked --(前置已完成)--> available --(start_research 付费)--> researching --(计时完成)--> done
researching --(研究所被摧毁)--> available（进度取消）
```

- 每名玩家一个研究所；一次只允许一项研究；成本/耗时来自 `GameConst.RESEARCH_TECHS`。
- 研究完成时 `PlayerState.research_completed(tech_id)` 通知管理器：无人机生产线 → 岛上生成发射塔；
  苍穹 → 生成防卫塔；发电厂 1–3 级 → 生成/原地升级发电厂建筑。研究所被摧毁 25 秒后自动修复。

## 6. NPC 与资源刷新

- 初始 2 名 NPC；`npc_spawn_timer` **180 秒**归零时若数量 <6 则从矿场刷新 1 名并重置计时。
- 新 NPC 自动指派最近的合法资源点；玩家用鼠标/手柄圆形光标点击资源，或按 1/2/3 采最近木/铁/铜来指派。
- **十一阶段：每次点击只指派 1 名 NPC**（`GameManager.order_gather` / `click_world`）：
  1. 优先**闲置** NPC（`Worker.is_idle()`：状态 IDLE 或无有效目标）；
  2. 没有闲置则从**另一工种**调拨 1 名（砍树←挖矿 / 挖矿←砍树；`is_mining()` / `is_chopping()`），优先离目标最近者；
  3. 全部已在目标工种时不再重复指派，并提示「没有可调拨的 NPC：全部都在砍树/挖矿」。
  提示会区分「已指派 1 名闲置 NPC …」与「已从砍树/挖矿调拨 1 名 NPC …」；点击空白处不改变分配。
  NPC 目标树被其他 NPC 抢采完时 `_tick_move` 按原 `res_type` 继续找同类目标（保持工种，不擅自转去挖矿）。
  这样 4 名 NPC 可由玩家通过点击分配为 2 砍树 + 2 挖矿，而不再是「点一次全部转工种」。
- 八阶段建筑布局：`IslandBuilder` 先生成固定建筑占位 `Island.building_sites`（基地/研究所/无人机生产线/苍穹/发电厂/两处弩炮预留位，
  各带半径），林场/矿场在岛屿外环随机尝试 150 个候选位置，选择与所有占位保持间距的位置；树木同样避开建筑占位。
  因此矿场不会生成在无人机生产线等建筑上，未来建造生产线/苍穹/发电厂/弩炮时也不会压在既有建筑/资源上。
- 采集耗时：树木 `GATHER_TIME=1.1 秒`（八阶段从 1.2 缩短）；矿场内部 `MINE_GATHER_TIME=2.0 秒`（从 2.2 缩短）。
- 五阶段：铁/铜等矿物改为 `subsurface` 矿脉（无地表模型，玩家不可见，位置在矿场内部）。
  NPC 走到矿场入口后隐藏，内部计时结束同时消耗所有矿脉各 `MINE_TRIP_AMOUNT=4` 并计入资源，
  然后回到入口短暂现身（`MINE_EXIT_TIME=1.2 秒`）再决定继续入矿或去找树木；新增矿物类型自动纳入同一循环。
- 资源节点：八阶段起矿脉为 `infinite` 无限可采，采集不会耗尽、不会出现“无矿可采”的空窗。
  九阶段：**树木改为有限单棵**（`TREE_AMOUNT=30`，3 趟采完）——`ResourceNode` 逐趟缩小（1.0→0.78→0.57，
  0.22 秒缓动），耗尽后缩小消失（`TREE_DEPLETE_TIME=0.35`）；耗尽时 `IslandBuilder.on_tree_depleted` 统计岛上存活树，
  **≤ `TREE_MIN_TREES`（3 棵）时立刻在林场附近空位补种新树**（九阶段调整：围绕林场 4.2–8.5，拥挤时放宽到 11 且 ≤11.5，避开建筑占位与已有树；`regrown=true`）并播放生长动画
  （0.05→基础缩放，0.55 秒）；因此林场/木头仍不会枯竭。矿脉仍为 `infinite`。
- 九阶段：无人机不再自动接触摧毁 NPC/基地；远控仅在玩家手动投掷航弹时结算，详见 §7。
- 九阶段：采集飘字——NPC 每次采到资源后，`GameManager.spawn_resource_gain()` 在对应资源建筑上方生成
  `Label3D` 飘字（木头 → 林场上方「木头+10」；矿场 → 矿场上方「铁+8 铜+8」等，数值为本次各矿脉 `MINE_TRIP_AMOUNT` 之和），
  上浮 3.6 单位并淡出，只对归属玩家可见（`Visibility.owner_layers`）。
- 四阶段寻路（`Worker`）：
  - 每座岛屿生成 `NavigationRegion3D`，导航网格是**环形平面**：内半径 7（基地平台挖空）、外半径 `岛屿半径×0.86`、
    24 段 × 2 三角形；NPC 用 `NavigationAgent3D` 沿路径绕过中央基地。
  - 每个 NPC 在目标资源点周围有独立槽位（按列表序号均分 360°，半径 1.8），同岛 NPC 距离 <1.5 时互相排斥；
    槽位若落入中央导航空洞会被外推到基地中心 ≥8.2。
  - 资源点生成时限制在距离基地中心 **≥10.0** 的环带内，保证目标/槽位都在导航网格上。
  - 导航路径不可用（地图未同步/目标不可达）时，若下一步会进入基地半径 7.4 内则改为沿基地外缘切向绕行，
    不会直线穿过基地；其余情况退化为直线移动。
  - 这解决了"多个 NPC 只显示一个"的根因：此前多个 NPC 被指派到同一资源点、沿同一直线走到同一点，
    模型完全重叠；并非渲染层/模型缺失问题。

## 7. 无人机

- 生产：研究生产线后在作战面板消耗资源生产主体（`drone_ready`）；**生产需要先研究发电厂**
  （`power_plant`）；生产耗时由发电厂等级决定（Lv1/2/3 = 25/20/15 秒），生产期间发电厂每秒消耗 1 木头，
  木头耗尽时生产暂停（`drone_production_stalled`）。可挂载航弹：**默认 1 个槽位**（`drone_bombs`，0–1 枚）；
  九阶段新增研究「双弹挂架」（`drone_bomb_slot`，需先研究航弹；原显示名「无人机多弹挂架」，科技 id 不变）后 **槽位 2 个**，可挂 2 枚；
  **每枚航弹伤害 60**（旧版 120 的一半），两枚合计 120。`mount_bomb` 每次消耗一份 `DRONE_BOMB_COST` 并 +1 枚，
  槽位满时拒绝并提示（默认槽位满时提示可研究「双弹挂架」）。选择飞控模块（自动/远控/编程，取决于已研究项）。
  **十一阶段**：`mount_bomb` 不再要求「主体已生产完成」——允许在生产前/生产中**预先挂载**（无人机执行中禁止挂载，提示任务结束后再挂），
  使自动起飞可以带弹；挂载数在发射时交给无人机并清零。
- 发射：`GameManager.launch_drone(index, override)`；`override` 仅供测试注入（controller/bombs、兼容旧 has_bomb/lost_roll/target_index）。
  发射时把 `drone_bombs` 交给无人机并清零玩家状态。
- 自动飞控：**起飞时从存活敌人中随机选择一名**（`_random_enemy_index`；不再有手动选敌），`roll < 0.5` 判飞丢
  （**十一阶段：成功/失败概率各 50%**，原 0.7；失败时目标点偏移 70 单位，抵达后仅爆炸无伤害）；
  否则抵达所选敌岛后随机选择基地/研究所/NPC，**一次投下全部剩余航弹**（1 枚 60 / 2 枚 120）。
- **十一阶段：自动起飞**（`PlayerState.drone_auto_launch`）：作战面板第 6 行 `toggle_auto_launch(index)`；
  需已研究 `drone_autopilot` 且 `drone_controller == "auto"`，否则拒绝并提示。开启后：
  - `PlayerState` 在主体生产完成（`drone_ready = true`）时发出 `drone_produced` 信号 → `GameManager._try_auto_launch(index)`
    → 若自动起飞开启、飞控为自动、主体就绪、无在飞无人机、有存活敌人 → `launch_drone(index, {"controller": "auto"})`（随机选敌，沿用 50% 飞丢）；
  - 若开启时主体**已生产完成**，则立刻起飞；
  - 飞控切回远控/编程后自动起飞不生效（开关状态保留，作战面板提示需自动飞控）；
  - 未挂弹起飞仍会执行，但提示「未挂载航弹，不会造成伤害」；开启时未挂弹也提示可先挂载再开始生产；
  - 自动起飞会把无人机计入 `drones_launched` 并清空主体/挂载状态。
- 远控飞控：发射后 HUD 显示 30×30 雷达；方向输入改变航向；**不再在敌方建筑上方自动投弹/接触结算**，
  必须由玩家按 F/X **手动投掷**（`detonate_remote_drone`）：每次按键投 1 枚（对附近敌方设施按 60 伤害结算；
  附近无目标则落空爆炸），投完最后一枚后任务结束，仍有剩余航弹时继续飞行可再投。
  **存活时间 +50%**：远控 36 秒（`DRONE_MAX_LIFETIME × DRONE_REMOTE_LIFETIME_MULT`），自动/编程仍 24 秒；
  飞行 36 秒或驶出范围视为失联。
  **手动加速**：按住键盘 Shift / 手柄右扳机（Xbox RT、Switch Pro ZR）时前进速度 ×4/3（快 1/3，
  `GameConst.DRONE_BOOST_MULT`）；只影响 `remote` 模式，自动/编程飞控速度不变；旋翼转速与 HUD 遥控提示
  /雷达提示同步反馈（`PlayerInputSource.boost_held()` → `Drone.set_boost()`）。
- 编程飞控：七阶段起为积木程序（`DroneProgram` + `DroneProgramRunner`）：前往/等待/投放航弹/返航 + 循环；
  程序 JSON 化、5Hz 解释、超时保护；无人机不飞丢，但速度略低且有发射预警。详见 `docs/DRONE_PROGRAMMING.md`。
  九阶段：取消手动选敌后，编程飞控的目标暂按**最近的存活敌人**解析（`program_target_point`），后续大改时再扩展；
  每个 `drop_bomb` 积木投放 1 枚航弹（双弹挂架可分两次投放）。
- 伤害规则：未挂载航弹的无人机不造成伤害（仍会爆炸/结束任务）；每枚 60。基地按 `60×枚数` 扣血；
  研究所/NPC 仍为单次摧毁，统计得分按枚数累计（研究所 60×枚、NPC 30×枚）。
- 雷达算法：以无人机为窗口中心，每格 10 世界单位；对每个敌方岛屿计算
  `时间因子 = clamp(elapsed/5s)` 与 `接近度 = 1 - 距离/220`，岛屿显示半径 = `round(时间因子×接近度×5)` 格
  （初始为单像素）；超出窗口的岛屿在窗口边缘显示方向像素；半径 ≥3 格时叠加基地（亮色）、研究所（青）、NPC（黄）像素。
  **九阶段**：己方岛屿与设施用特殊薄荷绿系显示——己方岛屿 `10+p`、基地 `110+p`、研究所 `210+p`、NPC `310+p`
  （敌方仍为 `1+p / 100+p / 200+p / 300+p`）；己方基地/NPC/研究所在开局即显示；雷达面板顶部增加图例
  「薄荷绿=己方岛/设施 · 玩家色=敌岛 · 亮块=基地/研究所/NPC」。

## 8. “苍穹”防卫（三阶段：冷却升级 + 手动装填弹药）

- 研究完成后拥有塔；**基础发射冷却 15 秒**，可在研究所研究「苍穹升级 I/II/III」，每级 -2 秒（13/11/9 秒）。
- 八阶段：**正常工作前提是研究出发电厂**（`power_plant`）；未供电时即使有科技/弹药也不会发射。
- 拦截弹默认 **0 枚**，需在作战面板手动装填；每枚消耗铁 10 / 铜 5，可连续装填，上限 4 枚；每次发射消耗 1 枚。
- 每帧检查：敌方无人机/弩箭是否进入己方基地 85 单位半径；满足条件且冷却结束、有弹药时发射 `Interceptor`（速度 60）。
- 命中后销毁目标（无人机 `take_down()` / 弩箭 `intercept()`），不造成伤害，并给攻守双方 HUD 提示；弹药耗尽时给出装填提示（8 秒节流）。
- 拦截导弹与爆炸的渲染层 = 守方|攻方，双方可见；导弹从苍穹塔位置发射。

## 9. 反馈规则

- 命中：`Explosion.burst()` 爆炸（分层可见）+ 守方 `PlayerHUD.flash_hit()` 红色全屏闪屏（0.7 秒衰减）。
- 低血量：`base_hp ≤ 30%` 时 `LowHpBorder` 绘制四边红色呼吸边框（约 2.8 秒周期，内浅外深）。
- 左上角信息面板（简化后）：默认仅显示岛名（字体颜色=玩家色）与基地血条；资源、基地耐久、研究所/研究、弩炮等级/装填、NPC、苍穹、发电厂、无人机状态/挂载全部合并进「我的物资」面板（Tab/BACK）；九阶段移除「目标」行（手动选敌已删除）。
- 短暂反馈（命中/资源不足等）与操作提示移到信息面板之外，作为底部提示，避免左上角信息过载。
- 面板：物资（Tab/BACK）、研究树（R/LB）、作战（T/RB）；键盘/手柄同一套导航与确认逻辑。
- 雷达屏：仅远控无人机所有者可见，位于其分屏视口中央，叠加旋转扫描线与扫描扇面。
- 四阶段：命中追加**屏幕震动**（受击相机抖动 0.32 秒衰减）+ 世界空间**伤害飘字**（Label3D 上浮淡出）；
  小视口（<560px 宽）自动切换紧凑 HUD（隐藏长提示、收窄顶栏/面板、缩小字号）。
- 五阶段：若受击玩家使用手柄，`PlayerRig.vibrate_hit()` 调用 `Input.start_joy_vibration(joy_device, 0.45, 0.85, 0.28)`；
  键鼠玩家不触发（测试用 `vibration_count` 计数验证）。
- 八阶段：无人机主体生产需发电厂供电；生产计时由发电厂等级决定（25/20/15 秒），每秒耗 1 木头，缺木暂停；HUD 显示剩余时间/缺料。
- 九阶段：采集飘字（林场/矿场上方 `木头+10` / `铁+8 铜+8`，1 秒上浮淡出，仅归属玩家可见）；雷达图例与薄荷绿己方标记；无人机制导提示统一为「手动投掷航弹」；弩炮面板显示多个瞄准单位并提示「长按方向键快速调整」。
- 九阶段修复调整：**弩炮装填冷却显示在瞄准面板**——第 1 行「水平方位：… · 装填中 X.X 秒 / 装填就绪（长按快调）」，装填中第 1 行橙色高亮，HUD 逐帧刷新（十阶段调整：标题不再重复显示冷却）；**每次发射后偏差角重新随机**（`GameManager._roll_ballista_offset`，新偏移与上次至少差 4°）。
- 十阶段：**控制器断开提示**——监听 `Input.joy_connection_changed`，某玩家（`kind=="gamepad"` 且 `joy_device` 匹配）手柄断开时，只在其分屏 HUD 最上层显示 `DisconnectOverlay`：半透明压暗 + 居中大字「玩家控制器已经断开」+ 160% 描边暖黄字，持续小幅循环缩放（`1.0 ± 0.06`，`sin(t×4.6)` ≈ 1.37 秒/周期）；重连后隐藏，键鼠/其他玩家不受影响。断连提示位于每个玩家自己的 SubViewport 内，不会跨屏。
- 十一阶段：**面板长按连续切换**——`PlayerRig._panel_input(delta)` 对研究/作战/积木面板：`input.nav_vector()` 边沿立即切 1 行，随后 `_tick_panel_nav_hold(delta)` 读取 `input.nav_hold_vector().y`（持续按住）；延迟 0.35 秒后以 8→18 行/秒线性加速连续切行（`PANEL_NAV_HOLD_*`），松开/换向/开关面板即重置；`hud.nav()` 夹紧在 0..行数-1。瞄准面板继续使用更快的 5→14 步/秒调角。
  作战面板扩为 **8 行**（第 6 行「自动起飞」开关，第 7 行装填拦截弹，第 8 行编写程序）；HUD 资源面板在无人机生产/就绪行显示「完成后自动起飞 / 自动起飞已开启」。
  弩炮热键 F/X 不再打开瞄准面板：点击弩炮设施（水平半径 `BALLISTA_CLICK_RADIUS=4.8`）→ `open_aim_panel`，其余位置仍为采集；HUD 提示改为「点击弩炮设施 瞄准发射 / A 采集·点击弩炮」。
- 十一阶段补充：**可交互设施悬停高亮**——`GameManager.update_hover(index, point)` 按玩家自己的弩炮（半径 4.8）/林场（4.4）/矿场（4.6）判定最近设施 → `FacilityHighlight.set_active`；
  `PlayerRig._update_hover()` 每帧提供地面点（手柄=`cursor_pos`；键鼠=鼠标在本分屏 `SubViewportContainer` 内的 `ground_at` 投影；移出/面板/遥控/菜单/阵亡/布局重排则 `clear_hover`）。
  描边由 `PlayerHUD.HoverOutline` 在 HUD 层绘制：`FacilityHighlight.outline_local_points(camera)` 把设施纸片网格（顶点色纸感材质）全部顶点投影后做 2D 凸包（Andrew 单调链，按相机 basis+视口尺寸缓存），`_draw` 再按当前相机投影成屏幕多边形，画三层线（深紫 9.5px + 金纸 5.8px + 亮金 2px，呼吸脉动）；**不覆盖建筑本体**，位于 HUD 文字/面板之下。
  3D 侧：地面金纸光环（`TorusMesh`，半宽 0.14；半径 弩炮 3.8 / 林场 4.7 / 矿场 4.15；未受光金纸、alpha 呼吸+缩放）与 `Label3D` 提示「点击：瞄准发射 / 指派砍伐 / 指派挖矿」（42pt、深紫描边 13、no_depth_test，位于原名称标签上方 1.75 / 1.35 / 1.35）；悬停时隐藏原设施名称标签、清除时恢复。**不复制建筑网格做外壳**（见 §37 补充的踩坑记录）。

## 10. 分屏与相机

- 每名玩家一个 `SubViewportContainer + SubViewport`，`SubViewport.world_3d` 共享同一 World3D；
  各自 `Camera3D`（cull_mask 只含公共层+本岛层）。
- 布局：2 人左右；**3 人两种方案（设置可切换）**；4 人 2×2。
  - **等面积三列（默认 `equal_area`）**：`ThreeEqualArea` HBox 三列等宽，每块约 477×810（全屏 1/3 面积；宽高比与 2 人分屏 718×403 不同但面积相同）。
    修复此前「两人各 1/4、一人 1/2」的分布不均。
  - **等尺寸居中 + 背景填充（`equal_size`）**：`ThreeEqualSize` HBox：左列 VBox 上下两人（各 718×403）；右列 `ThirdColumn` 内第三人
    用锚点 `top=0.25 / bottom=0.75`（底偏移 -2 抵消左侧 4px 间隔的一半）与左侧两人**等宽等高**并垂直居中（中心 y≈405）；
    右侧上下空余区域由 `ThreeCenteredBackdrop`（`UIBackdrop`，深紫 `Color(0.105,0.102,0.160)` + 薄荷星光）铺满填充，位于分屏画面下层。
  - 方案保存在 `user://settings.cfg` 的 `video/three_player_layout`（`GameSettings`）：主菜单 设置 → 三人分屏 按钮点击切换
    （`ThreeLayoutButton`，文本「等面积三列（点击切换）」↔「等尺寸居中 + 背景填充（点击切换）」）；`GameManager._ready` 读取，
    `set_three_player_layout(mode)` 可即时重建布局并写回设置。淘汰一人后 `alive_cells.size()==2` → 回到 2 人左右主区 + 底部缩略条（背景层移除）。
  - 切换布局时 `_apply_layout` 先把所有 cell 重置为 `PRESET_TOP_LEFT` 锚点，避免从右列锚点布局切回容器布局残留锚点。
  - 紧凑 HUD 的面板尺寸按视口收窄（`_apply_compact`：`hw ≤ vp.x/2-6`、`hh ≤ vp.y/2-6`，并在视口尺寸变化时重算）：
    等面积列宽 477 时面板宽 465（x=6..471，不再 480 宽越界 1.5px），研究 14 行 / 作战 8 行/底栏均完整可见（测试断言面板、末行、底栏在视口/面板内）。
- 相机偏移 (0,28,32)（一阶段 (0,42,48) 的 2/3），实现"岛屿显示放大 1.5×"；焦点限制在本岛范围。
  四阶段缩放上限从 1.6 放宽到 **2.2**，小视口下可缩放到看全整座岛（默认仍 1.0 = 1.5×）。

## 11. 数据流

- 采集：`order_gather(player, point)`（或 `click_world`：先判弩炮设施点击）→ 本岛最近资源点 → 按「闲置优先、否则跨工种调拨 1 名」选 1 名 NPC
  → `Worker.assign`（设置导航目标 + 槽位）→ `NavigationAgent3D` 路径移动（同岛排斥）→ GATHER → `node.consume(10)` → `PlayerState.add_resource_by_index` → HUD + 资源建筑上方飘字。
- 研究：面板确认 → `GameManager.start_research` → `PlayerState.start_research`（扣费/计时）→
  `research_completed` → 建筑生成 + HUD 提示。
- 弩炮：`build_ballista`（研究门槛/成本）→ `Buildings.add_ballista` 并把节点记入 `ballista_nodes`；
  `click_world` / `_mouse_click_gather` 命中弩炮设施（≤`BALLISTA_CLICK_RADIUS`）→ `open_aim_panel` → 调整 `aim_bearing/aim_elevation`
  → `fire_ballista_aimed` 对每个存活敌人解算、命中容差内的目标（多命中取方位偏差最小）→ 从**弩炮设备位置**发射（攻防双方层）
  → 命中/落空 → 伤害 + 爆炸 + 闪屏；可被苍穹拦截。**F/X 热键仅保留给远控无人机手动投弹，不再打开瞄准面板。**
- 无人机：`produce_drone` → `mount_bomb`（每次 1 枚，槽位 1/2，可生产前/生产中预挂）→ 选择飞控 → `launch_drone`（自动随机选敌；编程取最近敌；远控任意校验）→
  `Drone` 飞行 → 自动抵达投下全部 / 远控手动逐枚投掷 / 编程每块 1 枚 → `_apply_bomb`（基地按枚数扣血/研究所摧毁/NPC 摧毁+补充）→ `finished` 清理。
  **自动起飞**：`PlayerState.drone_produced` → `_try_auto_launch` → `launch_drone({"controller":"auto"})`。
- 胜负：基地耐久归零 → `eliminated` → 清无人机/停 NPC/压暗岛/淘汰提示（不再清目标字段）；若仍有 ≥2 人存活则重排分屏
  （`_apply_layout`，淘汰者缩为底部缩略条）；只剩 1 人 → `finished` → `_show_settlement` 结算画面。

## 12. 确定性验证

`tests/smoke_test.gd`（headless `--script`，当前 **698 项断言**）覆盖：集结规则、资源/研究状态机、研究所摧毁与修复、
随机岛屿/资源刷新、可见性规则、共享环境资源、NPC 刷新上限与最后一名补充、**NPC 导航网格/寻路路径/6 名 NPC 分散站位**、
弩炮研究门槛与 5/10 伤害、弩炮瞄准面板/弹道预览数据/命中与落空/从设备位置发射、**九阶段多目标瞄准单位/长按快速调角/重开面板不刷新角度/每次发射后偏差角重新随机并按新偏移重新命中/瞄准面板装填冷却显示与就绪态（标题不重复）**、
无人机生产/航弹/自动飞控 50% 成功失败（注入 lost_roll）/远控雷达 900 格与设备像素/**九阶段雷达己方薄荷绿标记与图例/不自动投弹/手动逐枚投掷/36 秒存活/双弹挂架 60×2 伤害/科技显示名「双弹挂架」**、
**树木缩小/耗尽/≤3 棵在林场附近补种（生长动画+距离/净空断言）**、**十阶段：按颜色预置岛名随机且不重复（12 组种子+实际对局）/红蓝不同名/手柄断开仅对应玩家显示断连提示（文案/居中/小幅循环缩放/重连隐藏/4 人隔离）/NPC 剪纸小人结构保留**、
**十一阶段：研究/作战面板长按连续快速切换（延迟内不重复/按住加速/到底夹紧/松开停止/短按 1 行）；NPC 每次点击只调 1 名（闲置优先、跨工种调拨两个方向、全部已在该工种、目标保持工种）；取消 F 热键+点击弩炮设施打开瞄准面板（鼠标与手柄圆形光标、判定半径、远处不触发）；自动飞控 50% + 自动起飞开关（未研究/非自动拒绝、预挂弹、生产完成自动发射、关闭不发射、已就绪立刻起飞、切回远控不生效）；三人分屏等面积三列面积/尺寸/铺满断言、等尺寸居中（同宽同高/垂直居中/右侧列/左侧半高）、背景层存在与铺满/位于下层、切回移除、设置读写持久化、新对局读取、淘汰重排、设置页按钮切换与文本/持久化、窄视口紧凑面板不越界**、
**十一阶段补充（二）（设置页手柄按键介绍）：设置页两个分页按钮存在与初始高亮；默认基础页显示原设置行、隐藏手柄页；点击切到手柄页（标题/高亮/内容切换/面板 700×590↔1180×750/分页按钮不跳动/1440×810 内不越界/手柄图 1080×460）；11 条 callout 数据完整且有功能关键词（LB/RB/BACK/START/A/B/X/RT·ZR/左摇杆/右摇杆/十字键）；11 个锚点在控件范围内且互不重合、实际绘制 11 条引线；手柄 A 激活分页按钮切回、十字键左右在分页按钮上切换且焦点跟随、手柄 A/B/Esc 开关设置、重开默认基础页、基础页音量滑条回归可用**、
苍穹 15 秒冷却与升级（11 秒）/手动装填与弹药消耗/拦截无人机与弩箭、低血量与受击反馈、**按键提示按设备区分**、**手柄 A 点击菜单/开关/暂停菜单**、
淘汰缩略与游戏结束画面、结算画面、主菜单左右布局与设置页、**屏幕震动/缩放上限/伤害飘字**、
暂停菜单、相机 1.5×、分屏/HUD 归属、**建筑占位多种子不重叠**、**矿脉无限可采 / 树木有限+≤3 棵自动补种**、
**弩炮初始命中偏移随机/每发重新随机/装填角度重置/面板装填冷却**、**发电厂 Lv1–3/建筑原地升级/25·20·15 秒/每秒耗木/缺木暂停**、**苍穹无电不工作**、
**剪纸视觉风格（纸感材质参数、海面 ShaderMaterial、岛屿纸层节点与可见性、建筑纸片投影/TiltFrame/发电厂等级标签、darken 淘汰回归）**、
**远控长按加速（×4/3 实际位移、自动飞控不受影响、Shift 输入映射、PlayerRig → Drone.set_boost 端到端接线）**。

场景级验证（Godot MCP `run_scene` 截图）：`tests/preview_phase2.tscn`（远控雷达/低血量/爆炸）、
`tests/preview_phase3_aim.tscn`（瞄准面板 + 弹道可视化）、`tests/preview_phase3_elim.tscn`（淘汰缩略）、
`tests/preview_phase3_end.tscn`（结算）、`tests/preview_phase4_nav.tscn`（6 名 NPC 分散采集）、
`tests/preview_phase4_4p.tscn`（4 人分屏紧凑 HUD + 瞄准面板）、
`tests/preview_phase5_mine.tscn`（矿场内部采集）、`tests/preview_phase5_buildings.tscn`（细化建筑模型）、
`tests/preview_phase7_program.tscn`（积木编程）、`tests/preview_phase7_ballista.tscn`（Lv2 弩炮）、`tests/preview_phase8_power.tscn`（发电厂 Lv3）、
`tests/preview_paper_world.tscn`（剪纸岛缘/海岸纸层与扇贝纸浪，镜头拉远）、
`scenes/main_menu.tscn`（左选项右 Logo + 设置页）。

## 13. 弩炮瞄准 · 装填与经济（三~六阶段）

- 不再单键智能瞄准：**十一阶段起取消 F/X 热键**——鼠标左键点击 / 手柄圆形光标指向弩炮设施（水平半径 `BALLISTA_CLICK_RADIUS=4.8`）打开「弩炮瞄准」面板；
  ↑↓ 调整垂直仰角、←→ 调整水平方位（键盘 W/S·A/D，手柄十字键/左摇杆），回车/A 确认发射，Backspace/B 取消。
  F/X 仍用于远控无人机手动投弹（遥控状态），不再负责打开瞄准面板；点击非弩炮位置仍按 NPC 指派采集处理。
- 九阶段**长按快速调整**：按下方向键立即走 1 步（`BALLISTA_AIM_STEP=2°`）；持续按住超过 `0.28 秒` 后按
  `5→14 步/秒` 线性加速连续调整（`PlayerRig._tick_aim_hold` + `PlayerInputSource.aim_hold_vector()`，键盘/手柄十字键/左摇杆均可）；
  松开即停。`PlayerRig._panel_input(delta)` 需要 delta 以正确累计长按时间。
- **不再自动刷新角度**：仅**首次**打开瞄准面板时自动对准最近的存活敌人（`aim_initialized` 标记，仰角取理论命中角）；
  之后重开面板完全保留玩家当前角度——防止偏差过大时靠重开面板“刷新”回较小角度；装填重置后重开也保持 0°/45°。
- 九阶段**多瞄准单位**：不再手动选敌；打开瞄准面板时，对每个存活敌人各算一组瞄准解算
  （`GameManager.ballista_solutions` / `GameConst.ballista_aim_solution`：距离、目标方位、方位偏差、射程偏差、建议仰角、是否命中）。
  面板第 3 行列出全部目标「名称 距… 方位… 偏差… ✔」；`AimPreview` 俯视图按各自方位/距离画出多个目标点（橙=未命中/绿=可命中），
  侧视图画出各目标距离虚线；发射时命中容差内方位偏差最小的目标（未命中则取最接近的目标仅用于落点/可见性）。
- 弹道模型：v=92、g=30；水平射程 `R(θ)=v²·sin(2θ)/g`。命中条件：`|方位偏差| ≤ 6°` 且 `|R - 目标距离| ≤ 30`。
- 面板实时显示：水平方位（提示可长按）、装填冷却（**仅内容第 1 行**「装填中 X.X 秒 / 装填就绪」，装填中橙色高亮，逐帧刷新；十阶段起标题固定为「弩炮瞄准」不重复显示）、垂直仰角、理论射程、多目标距离/方位/偏差、建议仰角与"可命中"标记。
- 发射点：`PlayerState.ballista_nodes` 中最近建造的一座弩炮的位置（修复了从基地中心发射的问题）；未命中时箭矢按射程落海。
- 发射物复用 `Projectile`（可参数化时长/弧高，可被苍穹拦截），命中结算伤害 Lv1=5 / Lv2=10。
- 四阶段：面板内嵌 `AimPreview` 弹道可视化；五阶段扩展为**上下两段**：
  - 上段**俯视图**：目标方向固定朝上，瞄准线按 `bearing_diff` 旋转，画出 ±6° 容差锥、偏差弧、目标点与落点，
    直接表现水平方位偏差；
  - 下段**侧视图**：横轴距离、纵轴高度、发射点、抛物线（当前仰角）、落点、目标竖线、±30 命中容差带、可命中打勾；
  - 两段数据与命中判定共用 `PlayerHUD.aim_plot_data()`。
- 弩炮：最高 2 级，伤害 **Lv1=5 / Lv2=10**（六阶段从 30 下调）；**发射后装填 10 秒**，每箭消耗木10/铁5/铜1，
  发射后关闭瞄准面板必须重新打开并重新瞄准；装填期间/资源不足时发射被拒绝且不进入冷却。
- 命中偏移 `ballista_aim_offset`（±8–22°）：实际弹道方向 = 当前瞄准角 − 偏移。
  首次打开面板自动对准最近敌人方位，因此初始不会命中；玩家需校准到“瞄准角 = 目标方位 + 偏移”。
  **九阶段修复调整：每次发射后偏差角重新随机**（`_roll_ballista_offset`，并保证与上次至少差 4°；
  修复此前全图固定偏移导致“后面几发角度固定”的问题）；发射/装填时当前角度重置为 0°/45°（`aim_reset=true`），
  重开面板不再自动对回目标（仅首次打开会自动校准），后续每发都必须按新偏移重新校准，避免用重开面板刷新角度。
  九阶段修复调整：瞄准面板显示装填冷却（见上）。
- 七阶段：Lv2 通过 `Buildings.upgrade_ballista()` 在**原有弩炮设备原地重建**外观，不新建第二座；
  `PlayerState.ballista_nodes` 始终只有一座设备。

## 14. 淘汰重排与缩略显示（三阶段）

- 分屏不再是一次性布局：`_player_cells` 保存每名玩家的 Control（含 SubViewportContainer/相机/HUD），
  `_apply_layout()` 按玩家存活状态重建容器并重挂这些 cell（不销毁视口与场景状态）。
- 全部存活时按人数布局（2 人左右 / **3 人：等面积三列 或 等尺寸居中+背景填充（设置可切换，见 §10）** / 4 人 2×2）；出现淘汰者时：
  - 存活玩家放入上方主区域（占据剩余空间）；三人局淘汰一人后变为 2 人左右并移除 `ThreeCenteredBackdrop` 背景层；
  - 被淘汰玩家缩小到底部缩略条（高 138px），视口宽高比随之变化；
  - 淘汰玩家 HUD 进入 `enter_spectator_mode()`：隐藏常规信息/面板/雷达，只保留「游戏结束 你已被淘汰」。
- 若淘汰后只剩 1 名玩家 → 直接进入结算（不再重排）。

## 15. 结算画面（三阶段）

- 最终胜利/平局时 `_show_settlement(winner)` 在 `VictoryLayer` 上生成全屏结算：
  标题（胜者颜色）、对局时长、每名玩家统计行：结果、基地耐久、木/铁/铜、已完成研究数、NPC 数、
  弩炮等级、无人机发射数、苍穹拦截数、造成伤害（`PlayerState` 中的统计字段）。
- 按钮：「再来一局」（保留当前名单，重新加载 game.tscn）与「返回主菜单」；键盘回车/手柄 A 触发默认聚焦的
  再来一局，Esc/点击返回主菜单；手柄 A 会先激活当前聚焦按钮（可把焦点移到「返回主菜单」再按 A），
  手柄 B/START 直接返回主菜单。

## 16. 主菜单与设置（三阶段）

- 场景采用左选项 / 右 Logo 布局：左侧半透明面板放「开始游戏 / 设置 / 退出游戏」与版本号，
  右侧大号「矢量群岛 / 飞控战争 / VECTOR ISLES」。
- 设置页覆盖在主菜单上：**顶部两个分页**——「基础设置」（全屏 CheckButton、三人分屏 ThreeLayoutButton、主音量 HSlider 与数值 Label）与「手柄按键介绍」（`GamepadGuide` 手绘手柄 + 引线功能说明）；修改即时应用并写入
  `user://settings.cfg`（`ConfigFile`，`video/fullscreen`、`video/three_player_layout` 与 `audio/volume`；统一经 `GameSettings` 读写）。
- 分页：`UI/Root/SettingsOverlay/CenterPanel/Margin/VBox/TabRow/TabBasicButton|TabGamepadButton`（`main_menu.gd::_switch_settings_page`）：隐藏/显示基础行（VideoRow/ThreeRow/AudioRow/Hint）与 `GamepadPage`，标题在「设置 / 手柄按键介绍」间切换，面板尺寸在 700×590 ↔ 1180×750 间切换（VBox 间距 16 ↔ 10），活动分页按钮金色 + `● ` 前缀、非活动变暗；`_open_settings` 默认回到基础设置并聚焦 FullscreenCheck；`_close_settings`/Esc/B 关闭。
  分页操作：鼠标点击；焦点在分页按钮时 ←→ / 手柄十字键左右切换（`_unhandled_input` 特判，切后焦点跟随到新分页按钮；焦点不在分页按钮时十字键左右仍调主音量滑条）；回车/手柄 A 激活（`_activate_focus` 复用 BaseButton 分支）。
- 手柄按键介绍页：`scripts/ui/gamepad_guide.gd`（`class_name GamepadGuide extends Control`，1080×460，**代码手绘**（纯 `_draw()`，无外部图片；M4 子代理做视觉复核迭代））：Xbox 布局手柄（左摇杆/十字键/右摇杆/ABXY/LB/RB/LT/RT/BACK/START/Guide），11 个有功能按键各带锚点圆点 + 引线 + 标题/说明文字块（数据 `CALLOUTS`，`callout_entries()/callout_count()/anchor_points()/line_count()` 供测试）；未用 Y/LT 灰色不引线；底部注明 Switch Pro 自动交换 AB/XY。`tests/preview_gamepad_guide.tscn` 可单独预览。
- 应用方式：`DisplayServer.window_set_mode`（headless 下跳过）+ `AudioServer` 主总线音量/静音；三人分屏方案由 `GameManager._ready` 读取，`set_three_player_layout(mode)` 可即时重建布局并写回设置。


## 18. NPC AI 寻路（四阶段）

- `Buildings.add_navigation(island)` 在岛屿构建末尾创建 `NavigationRegion3D`：手工设置 `NavigationMesh.vertices`
  与三角形 `add_polygon`，形成 24 段环形网格（不需烘焙）。
- `Worker.setup` 创建 `NavigationAgent3D`（path/target 距离 0.8、radius 0.5、不使用内置 avoidance）。
- `assign(node)`：记录目标并设置导航目标为**槽位点**；`_tick_move` 优先沿 `get_next_path_position()` 移动；
  路径为空时直接朝槽位移动（兼容导航未同步/不可达）。
- 采集完成后若资源耗尽，`_find_next` 优先找同类型资源点；否则找任意最近资源点。

## 19. 多 NPC 显示问题（四阶段）

- 根因不是模型/渲染层缺失：多个 NPC 被指派到同一资源点后，各自沿同一直线移动到同一点，模型完全重叠。
- 修复：
  - 槽位：按 `owner_state.workers` 中的序号把 NPC 均匀分配到资源点周围（半径 1.8，角度 = 序号/总数 × 360°）；
  - 排斥：移动时对同岛 1.5 单位内其他 NPC 施加反向推力（权重 0.9），避免路径收束时再次重叠；
  - 区分：每个 NPC 头顶增加玩家色发光小锥标记，便于同屏辨认多个单位。
- 测试 `_test_phase4_nav`：同资源点 6 名 NPC 的槽位最小间距 >1.0，模拟 14 秒移动后最小间距 >0.5，6 名均存活，
  资源点最小半径 ≥9.9、NPC 距基地中心最小半径 ≥7.0；`_test_four_player_hud` 验证 4 人分屏紧凑 HUD 4/4 与
  瞄准面板/弹道预览不越界。

## 20. 四阶段改良实施

- 小视口 HUD 紧凑模式（`_apply_compact`）、缩放上限 2.2、受击屏幕震动、伤害飘字、雷达旋转扫描线、
  弹道可视化、按设备按键提示（见 §4/§9/§13）。
- 未实施建议与后续路线记录在 `docs/IMPROVEMENTS-phase4.md`。

## 21. 矿场内部采集（五阶段）

- 矿物节点（铁/铜及未来矿物）标记 `subsurface=true`：不创建地表模型，玩家不可见，位置在矿场内部。
- `Worker.assign` 对 subsurface 目标进入 `MINE_MOVE`：导航到矿场入口槽位 → 到达后 `visible=false` 并进入 `MINE`。
- `MINE` 计时 `MINE_GATHER_TIME=2.0 秒` 后遍历岛上所有可采集矿脉，各消耗 `MINE_TRIP_AMOUNT=4` 并计入玩家资源
  （因此一次内部采集同时获得铁+铜，新矿物类型自动纳入）；随后 `MINE_EXIT` 在入口短暂现身 1.2 秒，
  若仍有矿脉则再次入矿，否则 `_find_next` 找树木/待机。
- 玩家重新指派隐藏 NPC 时会恢复可见并改走新目标；矿脉全部耗尽后 NPC 会退出矿场，不会卡在隐藏状态。
- 资源全部耗尽进入 IDLE 后每 3 秒重试一次 `_find_next`，资源刷新后 NPC 自动恢复采集（无需玩家重新下令）。
- 隐藏中的矿场 NPC 不参与敌方无人机雷达绘制（`scan_grid` 只画 `visible` 的 NPC），不会暴露位置。

## 22. 手柄受击震动与 3D 建模细化（五阶段）

- 受击反馈链：`hud.flash_hit()` + `rig.add_shake()` + `rig.vibrate_hit()`；`vibrate_hit` 仅当 `PlayerInputSource.is_gamepad()`
  时调用 `Input.start_joy_vibration(device, 0.45, 0.85, 0.28)` 并累加 `vibration_count`（供测试断言）。
- 建筑模型仍全部程序化（`MeshKit` 原语），未引入外部 GLB；细化了基地、研究所、无人机生产线、弩炮与矿场入口：
  基座分层、角塔/窗带/雷达/旗帜；圆顶/玻璃带/实验舱/储罐；发射环/龙门吊/控制塔/燃料罐/待发无人机；
  车轮/车架/弓臂/扭力束/绞盘/护盾/阵营旗。所有网格构建完成后统一 `Visibility.apply_layers`。

## 23. 版本控制（五阶段）

- `git init` 建立仓库；`.gitignore` 忽略 `.godot/`、`exe/`、`*.exe`、`*.pck`、`.dsh/` 等构建/本地文件。
- 提交阶段基线后按阶段提交源码/文档/测试；导出构建通过 `--export-release` 重新生成，不入库。

## 24. 六阶段 UI 风格（参考 GodotGameUI）

- 主题 `assets/theme/ui_theme.tres`：ZCOOL KuaiLe 卡通字体（SIL OFL，`assets/fonts/` + 许可证文件）；
  深紫圆角面板（#3F3E56）+ 薄荷描边（#7C9A95）+ 厚阴影；按钮 normal/hover/pressed/focus 四种 StyleBox；
  HSlider 绿色填充、深色轨道；ProgressBar 绿色填充。
- 背景 `UIBackdrop`：薄荷绿底 + 缓慢漂移的四角星光点（纯代码绘制，不复制参考仓库素材）。
- 全部 UI 重制：主菜单左卡片/右大 Logo、集结队伍卡片、设置页、暂停菜单、结算面板、对局 HUD（顶栏/研究/作战/瞄准/雷达）
  使用同一调色板与字体；HUD 仍保留分屏紧凑模式。
- 鸣谢：主菜单底部、结算页、暂停菜单底部 + `docs/CREDITS.md` 标注 UI 风格参考
  ModuleCode / GodotGameUI、字体 ZCOOL KuaiLe（SIL OFL）、Godot Engine。

## 25. Switch Pro 手柄映射与返回崩溃修复（六阶段）

- `GamepadMap` 按设备名/信息识别 Nintendo Switch Pro：逻辑 A/B、X/Y 交换，使
  「提示 B 关闭」时物理 B 真正关闭、「物理 A 确认」时确认；菜单兜底、结算、暂停、HUD 轮询全部走该映射。
- 游戏结束返回主菜单崩溃修复：
  - `_return_to_menu` / `_restart_match` 改为 `call_deferred` 切场景 + `_changing_scene` 防重入，避免在事件分发中释放场景；
  - 主菜单 `_input_ready_at` 300ms 输入缓冲，防止同一手柄 A 在返回菜单后又立即触发「开始游戏」；
  - 手柄事件在游戏内先 `set_input_as_handled()`，不再传给新场景。

## 26. 集结页返回与弩炮伤害（六阶段）

- 集结页新增「返回主菜单」按钮，并支持 Esc / 手柄 START 返回；Backspace / 手柄 B 仍只退出席位。
- 弩炮伤害改为 `BALLISTA_DAMAGE_BY_LEVEL = [5, 10]`（Lv1/Lv2），HUD/结算/测试同步。

## 28. 无人机积木编程框架（七阶段）

- 数据：`DroneProgram`（name/repeat/blocks）→ JSON；校验上限 6 块、循环 ≤5；存档
  `user://drone_program_<player>.json`。**不使用 Lua/JS/Python、不使用 eval/动态 GDScript**。
- 解释：`DroneProgramRunner` 按 5Hz 推进；积木为「前往 / 等待 / 投放航弹 / 返航」，
  总运行 ≤25 秒、单块超时；目标点/投放只通过 `GameManager.program_target_point` 与
  `program_drop_bomb` 两个受限接口。
- 飞行：`Drone` 新增 `programmable` 模式，关闭接触自动引爆，由积木触发投放；程序结束/超时自动终止。
- UI：`PlayerHUD.PANEL_PROGRAM` 积木面板（4 行积木库 + 积木区 + 6 行动作区），
  作战面板第 7 行进入；键鼠与手柄均可操作。动作区支持循环次数、上移/下移选中块、复制插入、删除选中块、清空；
  ←→（A/D）重排选中块且光标跟随同一块；footer 追加「选中：第 N 块 <积木文本>」参数提示。
  当前为**可运行框架**，后续步骤见 `docs/DRONE_PROGRAMMING.md`。

## 29. 七阶段其他修复

- 集结页卡片改为鼠标穿透（`mouse_filter=IGNORE`），点击卡片/背景任意位置都能加入；按钮仍优先响应。
- 弩炮 Lv2 原地升级原设备（`Buildings.upgrade_ballista`），不再生成第二座。
- 研究/作战/物资面板打开时，再次按对应键关闭；按其他面板键直接切换。
- 无人机主体生产需要 25 秒，HUD 显示剩余时间，计时完成后才能挂弹/发射。

## 30. 八阶段：建筑布局 / 无限资源 / 弩炮校准 / 发电厂

- 建筑布局：`Island.building_sites` 登记所有固定建筑占位（含未来建造的发电厂/生产线/苍穹/弩炮），
  林场/矿场通过 `_pick_camp_position` 的候选搜索避让，树木通过 `_find_tree_position` 避让；多种子测试断言无重叠。
- 资源：八阶段树木/矿脉 `infinite=true`；**九阶段改为树木有限单棵（30 木/3 趟）+ 耗尽自动补种**（见 §35），矿脉仍无限；
  采集速度 1.1 / 2.0 秒；不会出现无资源可采。
- 弩炮：`ballista_aim_offset` 初始随机 ±8–22°；九阶段修复调整后**每次发射后重新随机**（新偏移与上次至少差 4°）；实际方向 = 瞄准角 − 偏移；初始瞄准不命中；
  发射后 `aim_bearing=0/aim_elevation=45/aim_reset=true`；装填冷却只显示在瞄准面板内容第 1 行（橙色高亮；十阶段起标题不重复显示）。
- 发电厂：研究「发电厂」/升级 I/II（1–3 级），岛屿生成并原地升级发电厂建筑；`power_plant_level` 决定无人机生产时间
  （25/20/15 秒）；生产期间每秒消耗 1 木头，缺木暂停；未研究发电厂不能生产无人机、苍穹不发射。

## 32. 剪纸视觉风格（paper-cut / layered-cardstock diorama）

世界（海洋 / 天空 / 岛屿 / 树 / 远景岛 / 建筑）统一改为层叠剪纸风格：**平涂色块、硬边、无写实渐变、无塑料高光、
阶梯纸层、扇贝/波浪剪口、纸片投影、深紫描边**。建筑按 32.5 做纸雕化；单位/无人机/弹道沿用同一套纸感材质
（`MeshKit.material`），几何仍为低多边形原语。

### 32.1 配色（`island_builder.gd` 常量 / `paper_sea.gdshader` uniform）

| 用途 | 色值 |
|------|------|
| 海 | 深 `#123B4A`、中 `#1C5A66`、浅 `#2A7880`、纸白浪花 `#EDF3E9` |
| 天空 | 顶 `#8FCFD8`、地平线 `#F4EAD4`、底部 `#123B4A` |
| 岩石/岛底 | `#20323E`、`#2C4450`、`#3A5560` |
| 沙岸 | `#E9D6A8`、暗沙边 `#C9B183` |
| 草地 | 深 `#3E6B3E`、中 `#5C8F4A`、浅 `#7FAF5B`、亮 `#9CC96F` |
| 树冠 | `#2F6B45`、`#3F8354`、`#58A061`；树干 `#7A5230` |
| 纸片描边/投影 | `#2A2436`（`MeshKit.PAPER_INK`，与 UI 主题深紫一致） |

### 32.2 岛屿纸层结构（岛屿局部坐标）

| y | 节点 | 说明 |
|---|------|------|
| -3.0 / -2.0 / -1.1 | `RockBase` | 3 层同心「纸岩」圆盘，半径 r*1.10 → r*1.075 → r*1.045，只露岛缘深色剪影 |
| -1.09 / -1.05 | `ShoreFoam` | 浪花环：外圈 r*1.135 浅青 + 内圈 r*1.065 纸白，扇贝波浪剪口，各垫一圈深紫剪边 |
| -0.62 | `ShoreSand` | 沙岸纸层，半径 r*1.045，向下挤出 0.40 暗沙侧壁 |
| 0.00 | `Terrain` | 中心大草盘，顶面 y=0（建筑/树/单位照旧站在 y=0），外缘挤出 0.12 深色侧壁；含 2 圈同心草环（0.86r / 0.62r，各抬 0.01 并垫深紫剪边），中心 r<0.33r 留空给基地 |
| +0.026 | `PaperDetails` | 草丛 / 小花 / 圆石扁平小纸片，合并为单个网格 |

- 每层都写进同一个 `SurfaceTool`（顶点色平涂），**一层 = 一个 draw call**；整岛新增约 6.2k 三角面。
- 纸层高度差只有 0.01 级别，阴影贴图分辨不出，因此「纸片投影」用**垫在下面、稍大的深紫纸片**实现
  （`add_ring/add_disc` 的 ink 垫层），而不是靠阴影。
- 绕序约定：纸面材质 `cull_mode = DISABLED`，背面法线会被翻转；顶面必须按「俯视顺时针」写，
  否则纸面会被从下方打光而发黑（见 `mesh_kit.gd` 剪纸几何原语注释）。
- 随机序列不变：`_add_terrain` 仍恰好消耗 2 次 `rng.randf_range`（seed_a/seed_b，剪口参数全部派生）；
  `_add_tree` 仍恰好 2 次（先 scale、后 rotation.y）；`PaperDetails` 使用独立伪随机（黄金角 + 位置哈希），
  不触碰地图 rng。

### 32.3 海面 shader（`assets/env/paper_sea.gdshader`）

- 世界坐标 + `TIME` 驱动 8 步往复色序的硬边纸带（深→浅→深），层界用 `step()` 硬切 +
  重复半圆**扇贝弧**（`scallop_arc()`：`sqrt(1-f²)`，顶部圆、两端尖，比 `abs(sin())` 的 V 形更接近剪刀剪口）
  + 低频蜿蜒；绝对层号寻界，天然无接缝。
- 靠近镜头一侧是「上层纸」：其剪口带纸白浪花边（部分层界才有，白边宽度再做一次小扇贝），
  压在下一层纸上的地方画深紫投影。
- `render_mode specular_disabled`、不透明、粗糙度 1.0；网格 `subdivide 48×48` 做轻微顶点起伏；
  **不逐帧改网格**。远处按距离降饱和（纸雾感）。

### 32.4 天空 / 光照 / 雾 / 远景

- `procedural_sky_material.tres`：纸感平涂（top `#8FCFD8` / horizon `#F4EAD4` / ground_horizon `#4E8A86` / ground_bottom `#123B4A`）。
- `environment.tres`：深度雾（纸雾色 `#EADFC8`，`fog_density 0.0016`，`depth_begin 80`，`depth_end 420`）拉开远近纸层；
  色调映射改线性（`tonemap_mode = 0`）避免高光压缩把草色洗白。
- `Sun`：暖色 `#FFF3DA`、energy 1.2、`shadow_enabled`（纸片阴影感），三个场景同步。
- 远景装饰岛 `DecoIslandA/B`：4 层剪纸叠岛 + 小树剪影的 `ArrayMesh`（`assets/env/deco_island_mesh.tres`，
  由 `tests/gen_deco_island_mesh.gd` 生成，材质改顶点色平涂），对局中推远缩小，不抢主体。

### 32.5 建筑纸雕（基地 / 研究所 / 生产线 / 苍穹 / 发电厂 / 弩炮 / 林场 / 矿场）

- 每座建筑 = **1 个合并 `SurfaceTool` 网格**（`material_override = MeshKit.paper_vertex_material()`，顶点色平涂，
  1 个 draw call）+ 少量独立发光件（`MeshKit.emissive`，energy 1.2–1.6）+ 底部 `PaperShadow` 纸片投影
  （`MeshInstance3D`，`#2A2436`、alpha≈0.20、双面、y=0.035、不投影）。
- 纸片层语言与岛屿一致：大块纸片两层错位、下层深 15–25% 并外扩 0.05–0.12 当剪边；屋顶/檐口/平台/圆顶都是
  层叠纸片；剪影可辨「城堡 / 圆顶实验楼 / 发射台+龙门吊 / 防空塔+双发射管 / 厂房+烟囱 / 木制弩车 / 木屋+圆木 / 洞口+矿车」。
- 弩炮保留 `TiltFrame` 节点（-18° 前倾），弓架网格放在其子节点 `PaperBow` 内；`upgrade_ballista()` /
  `upgrade_power_plant()` 清子节点重建逻辑不变，Lv2 金色加固件与发电厂等级件（烟囱/涡轮/指示灯数量）保留。
- 建筑仍在 y=0 地面、footprint 基本不变；主材质均为 StandardMaterial3D，淘汰玩家的 `Island.darken()` 继续生效。

### 32.6 性能取舍

- 每岛新增三角面约 6.2k（上限 2 万），新增 MeshInstance3D 5 个（`RockBase`/`ShoreFoam`/`ShoreSand`/
  `PaperDetails` + 每棵树 1 个），细节纸片全部合并进单网格；建筑由几十个 MeshInstance 压成每座 1 个合并网格，
  draw call 反而下降。
- 未使用 `next_pass` 描边 shader（多一遍 pass 在 4 人分屏下代价高），剪边靠顶点色垫层实现。
- 实测（编辑器 debug 构建、Forward Mobile、开 vsync）：2 人局平均 71 FPS（1% low 62）；
  4 人紧凑分屏平均 65 FPS（1% low 58，≈60 封顶）。均高于 55 / 45 目标，1% low 也稳定在 58+。
  4 人局唯一明显卡顿是首发帧的 shader/pipeline 编译（一次性）。
- `PaperShadow` 是 alpha 透明件且不投影，只提供「纸片贴在岛面」的视觉锚点，不参与任何碰撞/寻路。

## 33. 明确的边界假设

- 本地分屏固定 2-4 人：分屏布局分支、配色数组、集结槽位按 ≤4 硬编码；新增人数需扩展这些位置。
- 导航网格是平面环形：只挖空中央基地平台，树木/矿石/建筑不参与避障（NPC 可穿过树木）；NPC 未使用
  NavigationAgent3D 的 avoidance 代理，使用轻量排斥避让。
- 矿场内部为抽象采集：NPC 隐藏并计时产出，不模拟地底行走或采矿动画；八阶段起矿脉无限可采；九阶段树木有限单棵但自动补种，不会出现资源枯竭。
- UI 产出策略：菜单/集结界面用场景文件搭建；对局 HUD/面板/雷达由代码构建（便于按玩家动态创建）。
- 中文字体为内置 ZCOOL KuaiLe（SIL OFL）；若替换字体需同步更新 `assets/theme/ui_theme.tres` 与鸣谢。
- 积木编程为框架版：最多 6 块、无嵌套条件/变量、无分享码、无飞行遥测条；扩展路线见
  `docs/DRONE_PROGRAMMING.md`。
- 八阶段：林场/矿场无限资源后经济无稀缺压力；弩炮命中偏移为固定随机值（非物理校准），发射后角度重置；
  发电厂只消耗木头、不会被摧毁；生产缺木时暂停而非取消。
- 九阶段：手动选敌已全部删除（`target_index/target_display/cycle_target` 移除，E/Y 不再换目标）；自动飞控随机选敌，
  弩炮多目标解算，远控雷达仍显示所有敌岛，**编程飞控暂按最近存活敌人解析目标**（后续按需求大改，见 `docs/DRONE_PROGRAMMING.md`）。
  树木补种位置为林场附近的随机空位（距林场 4.2–8.5、最多 11.5，非全岛随机）；远控 36 秒、自动/编程 24 秒；双弹挂架研究后每枚 60、最高 2 枚；弩炮偏差角每次发射后重新随机（±8–22°、与上次至少差 4°）。
- 十阶段：岛屿名按颜色预置池随机且同局不重复；手柄断开提示只响应运行期 `joy_connection_changed`（不检测开局缺失手柄），
  仅手柄玩家触发、仅影响其自己的分屏区域、重连自动隐藏、不暂停对局；NPC 保持剪纸 2D 纸片人（正面朝 +Z）；瞄准面板冷却只在内容第 1 行显示，标题固定「弩炮瞄准」。
- 十一阶段：三人分屏方案仅在主菜单设置中切换、对局开始时读取（`set_three_player_layout` 仅供即时重建/测试；对局内无设置入口）；
  「等尺寸居中」固定为第三人位于右列、与左侧两人等大，空余区域用深紫星光 `UIBackdrop`；「等面积三列」每列约 477×810（全屏 1/3，宽高比与 2 人不同）。
  面板长按连发仅作用于研究/作战/积木的上下选择（左右重排仍为单步）；瞄准面板用独立的 5→14 步/秒调角。
  自动飞控成功/失败各 50%；自动起飞只在自动飞控 + 开关开启 + 主体就绪 + 无在飞无人机 + 有存活敌人时触发；已生产完成时开启开关立即起飞；未挂弹起飞会提示且不造成伤害。
  挂载航弹允许在生产前/生产中预先进行（执行中不可挂载）；`mount_bomb` 不再要求 `drone_ready`。
  NPC 每次点击只调 1 名（闲置优先，否则跨工种调拨；全部已在目标工种时提示且不重复指派）；「闲置」= 状态 IDLE 或无有效目标（新刷新 NPC 仍会自动采集最近资源）。
  弩炮点击判定以弩炮设备位置的水平面距离 4.8 为半径（鼠标地面命中点 / 手柄圆形光标位置），F/X 热键不再打开瞄准面板（仍用于远控投弹）。
- 十一阶段补充（悬停高亮）：只判定自己岛的弩炮/林场/矿场（基地/研究所等非点击设施不高亮）；HUD 凸包描边为屏幕空间 2D 绘制，位于 3D 画面之上、前景树/单位之前（遮挡关系与 3D 不完全一致），不覆盖建筑本体；
  凸包为设施全部纸片网格投影后的外轮廓凸包（弩炮含旗杆/弓臂），相机朝向或视口尺寸变化时重算；凸包按 `vertex_color_use_as_albedo` 的纸感主网格收集，排除投影纸片/发光小灯/标签；
  地面光环在 y=0.18 贴地、可能被前景树挡掉一部分；悬停时隐藏原名称标签（`set_active(false)`/清除/淘汰恢复）；描边、提示、光环均随设施渲染层，仅归属玩家可见。
- **十一阶段补充（可交互设施悬停高亮描边）**：
  - 需求：光标在弩炮/林场/矿场等可交互设备上时需要高亮描边。
  - 判定：`GameManager.update_hover(index, point)` 只检查该玩家自己的弩炮（半径 4.8）、林场（4.4）、矿场（4.6），取最近一个；`PlayerRig._update_hover` 每帧给地面点
    （手柄圆形光标 `cursor_pos`；键鼠鼠标在本分屏 `SubViewportContainer` 内 `ground_at()`），面板/遥控/菜单/阵亡/布局重排/鼠标移出视口调用 `clear_hover`；`PlayerRig._actions` 的手柄 A 与 `_mouse_click_gather` 仍走 `click_world` 点击逻辑。
  - 选型踩坑（重要）：最初用**反向外壳**（复制设施网格 + `grow` + `cull`）做描边，实机截图/视觉复核发现整栋建筑被金壳盖住——项目剪纸网格的绕序并不统一（`_paper_box` 正面与 `_paper_cone` 朝向相反、纸片材质 `cull_disabled` 掩盖了该问题），单向外壳会落在建筑正面。改为 **HUD 屏幕空间凸包描边** 后不覆盖本体、轮廓干净。
  - 实现：`FacilityHighlight` 收集设施「顶点色纸感材质」主网格（弩炮 = `PaperBallista` + `TiltFrame/PaperBow`），`outline_local_points(camera)` 把所有顶点按当前相机投到屏幕 → 2D 凸包（Andrew 单调链；`>6000` 顶点时抽稀一半三角形）→ 返回对应建筑局部坐标点并缓存（相机朝向/视口尺寸不变时复用；弩炮底盘 7.7k 顶点仅首次悬停计算一次）。
    `PlayerHUD.HoverOutline`（`Control`，`mouse_filter IGNORE`，位于 3D 之上、HUD 文字/面板之下）每帧投影缓存凸包并用 `draw_polyline` 画三层：深紫底 9.5px + 金纸 5.8px + 亮金内芯 2px（`sin(t×4.6)` 呼吸）。
  - 3D 侧：`Highlight`（设施子节点，随 `Visibility.apply_layers` 继承本岛层，默认隐藏）含 `GroundRing`（`TorusMesh`，半宽 0.14，半径 弩炮 3.8 / 林场 4.7 / 矿场 4.15；未受光金纸、alpha/缩放呼吸）与 `Prompt`（`Label3D`，42pt、深紫描边 13、`no_depth_test`，位于原名称标签上方 1.75 / 1.35 / 1.35）。
    悬停时**隐藏设施原名标签**（`set_active(true)` 记下可见性并隐藏，`false` 恢复；弩炮升级重建后新 Highlight 绑定新标签），既不与提示重叠也不被 HUD 描边压住。
  - 弩炮升级：`upgrade_ballista` 清空子节点重建 → `_build_ballista` 末尾重新 `_attach_highlight`；`update_hover` 每帧按节点名取当前 `Highlight`，`_hover_highlights` 中失效引用被 `is_instance_valid` 跳过并替换。
  - 视觉复核（M4 子代理 3 轮 + 像素统计）：第一轮指出金壳覆盖/提示压标签/光环被树挡；第二轮改为凸包后提示与标签仍拥挤、矿场名称被描边压住、林场光环被树遮挡明显 → 隐藏原名标签、加粗放大光环；第三轮基本通过，仅弩炮提示距描边顶点 2–4px → 提示上移 0.4 单位后第四轮确认间距约 20px、无重叠。最终 4 张截图 `hover_highlight*.png`。
  - 边界：HUD 描边绘制在前景树之上（遮挡关系与 3D 不完全一致，选择指示器常见取舍）；林场光环仍可能被前景树遮约四成（已放大缓解）；凸包是整体外轮廓（弩炮含旗杆/弓臂略松），非逐纸片镂空；基地/研究所/生产线/苍穹/发电厂不参与点击，故不高亮；换相机朝向（当前游戏相机不旋转）或视口尺寸会重算凸包。
- 无物理碰撞模拟（Jolt 已移除），移动均为直接位置更新；无音效、无存档/联机/AI 对手。

## 34. 品牌 / Logo 与窗口图标

- **资源**：根目录 `icon.svg`（1024×1024，透明背景，纯手写 SVG：路径/圆弧/多边形/虚线，无外部图片、
  无字体、无渐变/滤镜）——它同时是**项目图标**（Godot 默认 `icon.svg` 槽位）与**主菜单 Logo**，单一来源避免两份图漂移。主体为「深紫虚线剪纸徽章环 + 奶油沙岸/薄荷绿草地扇贝叠层剪纸岛 + 3 棵纸树 +
  三层扇贝纸浪 + 右上折纸飞机与 7 点金色飞行轨迹 + 金色星点」，配色沿用 32.1 色板。
- **主菜单**：`UI/Root/RightLogo/LogoVBox/LogoImage`（`TextureRect`，190×190，`expand_mode=1`、
  `stretch_mode=5` 等比居中），位于「矢量群岛」标题上方；`LogoVBox` 垂直范围 ±252 以容纳徽标 + 四行标题。
- **窗口图标**：`application/config/icon = res://icon.svg`（Godot 会在运行时把 SVG 光栅化为窗口图标）。
- **可读性**：128×128 下仍可辨识「岛 + 浪 + 纸飞机」；主轮廓 10–16px、小件 6–8px，颜色只使用色板内的 8 个颜色。
- **生成方式**：AI 视觉子代理手写 SVG，主代理在 Godot 内导入渲染校验透明通道/128px 可读性，并把草地圆盘
  改成扇贝叠层纸片以匹配游戏内的剪纸语言；无第三方素材授权问题（见 `docs/CREDITS.md`）。

## 35. 九阶段：采集反馈 / 目标归属 / 平衡 / 岛屿与 NPC

本轮原需求见 `docs/REQUIREMENTS-phase9.md`。核心决策：

- **采集飘字**：`GameManager.spawn_resource_gain(index, gains)` 按本次收益生成 `Label3D`（`木头+10` / `铁+8 铜+8`），
  锚点为林场或矿场建筑上方（+7.2 / +6.8，避开建筑名标签），上浮 3.6 并淡出，`Visibility.owner_layers` 只对归属玩家可见。
- **远控无人机**：存活时间 24→36 秒（`DRONE_REMOTE_LIFETIME_MULT=1.5`，自动/编程不变）；**取消建筑上方自动投弹/接触结算**，
  仅手动投掷（F/X，每次 1 枚）；雷达新增己方特殊标记 `10+p/110+p/210+p/310+p`（薄荷绿系）与图例。
- **双弹挂架**（原显示名「无人机多弹挂架」，科技 id `drone_bomb_slot` 不变）：新研究「双弹挂架」（16 秒，木25/铁35/铜25，需先研究航弹）；`PlayerState.bomb_slots()` 1→2；
  每枚航弹伤害 120→**60**；`drone_bombs` 记录已挂载枚数；`mount_bomb` 每次挂 1 枚并扣一份成本。
  手动：每次投 1 枚、投完最后一枚结束；自动：抵达后一次投下全部剩余；编程：每块 `drop_bomb` 投 1 枚。
  结算：基地 `60×枚数`；研究所/NPC 单次摧毁、统计分数按枚数累计。
- **弩炮**：长按方向键快速调整（0.28 秒延迟后 5→14 步/秒）；仅首次打开自动对准最近敌人，重开面板保留当前角度
  （修复重开刷新角度作弊）；多目标解算为多个「瞄准单位」并分别显示/绘制；装填仍重置 0°/45°。
- **删除手动选敌**：移除 `PlayerState.target_index/target_display`、`GameManager.cycle_target/_next_target/_resolve_target`、
  E/Y `cycle` 输入、HUD 目标行与所有「E/Y 换目标」提示；自动飞控起飞随机选敌，编程暂取最近敌人，远控不变。
- **树木**：单棵有限 30 木（`TRIP_AMOUNT=10`）逐趟缩小，耗尽缩小消失；`IslandBuilder.on_tree_depleted` 统计存活树，
  `≤ TREE_MIN_TREES=3` 时立刻在林场附近补种（`_pick_regrow_position` 以 `lumber_camp` 为中心，4.2–8.5、拥挤放宽到 11 且 ≤11.5；避开建筑占位与树距 2.6）并播放生长动画；`regrown` 标记供测试。
- **岛屿形状与面积**：`MeshKit.contour_factor` 加入一阶段的不规则起伏
  `1 + 0.075·sin(3a+seed_a) + 0.045·sin(7a+seed_b)`（±12%，与扇贝剪口叠加），所有纸层（草地/纸环/纸岩/沙岸/浪花）共用同一组种子，
  岛面细节按轮廓缩放；`GameManager` 生成半径乘以 `√ISLAND_AREA_SCALE = √1.5`（约 29.4–36.7），岛屿面积 ×1.5；
  相机与布局不变（可缩放 2.2 看全岛）。
- **NPC 建模**：由视觉子代理 M4 将 `Worker._build_visual` 改为层叠剪纸小人（合并 1 个网格、顶点色、纸感材质、1 draw call）：
  深紫衬底剪边、玩家色三层身体/围裙、浅色纸头+眼睛、玩家色帽檐+帽顶、木柄金属斧、深色纸脚、头顶玩家色标记；
  保持 `_body` 引用与 `_process` 浮动（纸片坐标统一 −0.55 抵消浮动基准），保持渲染层/节点名/测试契约。
- **已知取舍**：`TREE_AMOUNT` 单棵仍为 30，但树数会随采集在 4→3→补种间循环，木场长期产出速度取决于补种与走位，不会枯竭；
  自动无人机双弹只打同一目标；编程双弹需两块 `drop_bomb`。
- **九阶段修复调整（用户试玩反馈）**：
  1. 弩炮冷却时间进入瞄准面板——内容第 1 行实时显示「装填中 X.X 秒 / 装填就绪」，装填中第 1 行橙色高亮，HUD 逐帧刷新（面板可随时打开查看，装填中发射仍被拒绝并提示剩余秒数）；**十阶段调整：标题不再重复显示冷却，固定为「弩炮瞄准」**。
  2. 修复“后面几发弩炮发射前角度固定”：`ballista_aim_offset` 改为**每次发射后重新随机**（`GameManager._roll_ballista_offset(previous)`，±8–22° 且与上次至少差 `BALLISTA_AIM_OFFSET_REROLL_MIN_DELTA=4°`），发射提示注明「需按新偏差角重新校准 / 偏差角已重新随机」；测试覆盖连续两发偏移变化 + 按新偏移重新校准命中。
  3. 补种新树改为**林场附近**：`_pick_regrow_position` 以 `island.lumber_camp.position` 为中心采样（4.2–8.5，拥挤放宽到 11，≤11.5），岛缘夹紧后超出 11.5 的候选丢弃；仍避开建筑占位与已有树；测试断言新树距林场 3.5–11.5。
  4. 研究显示名「无人机多弹挂架」改为**「双弹挂架」**（`drone_bomb_slot` id 不变，避免破坏存档/测试注入；满槽提示、研究面板、README/DESIGN/DRONE_PROGRAMMING 同步）。

## 36. 十阶段：岛名归属 / 手柄断连提示 / NPC 2D 风格保留 / 瞄准标题去重

本轮原需求见 `docs/REQUIREMENTS-phase10.md`。核心决策：

- **岛屿名按颜色预置、随机不重复**（修复红方/蓝方都叫「赤岩岛」）：
  - `GameConst.ISLAND_NAMES_BY_SLOT` 按玩家配色槽位（蓝/红/绿/黄）各预置 **3 个**主题岛名：
    蓝=青木岛/雾隐岛/碧波岛；红=赤岩岛/绯霞岛/红枫岛；绿=苍翠岛/翡翠岛/青萝岛；黄=金沙滩/琥珀岛/暖沙岛。
  - 颜色池互不重叠，红方不会再抽到蓝色池的「赤岩岛」；`GameConst.pick_island_name(index, used, rng)` 在对应池内随机抽一个并显式跳过已用名
    （正常 1 次 rng 抽取；若同池多次调用/未来扩人数则回退全池未用名），`GameManager._used_island_names` 记录本局已用名 → 同局玩家绝不重名。
  - 旧全局 `ISLAND_NAMES` 移除；随机序列仍保持每名玩家 1 次岛名 rng 调用（`_create_player` 中在岛名后立即标记已用）。
- **控制器断开提示**：`GameManager._ready` 连接 `Input.joy_connection_changed`（`_exit_tree` 断开），
  `_on_joy_connection_changed(device, connected)` 只匹配 `kind != "keyboard"` 且 `joy_device == device` 的玩家 → 调用其 `PlayerHUD.set_controller_disconnected(not connected)`。
  HUD 在 `_build` 末尾创建最上层 `DisconnectOverlay`（半透明压暗 + `CenterContainer` + `DisconnectLabel`）：
  文案 `CONTROLLER_DISCONNECT_TEXT = "玩家控制器已经断开"`，44pt（紧凑 26pt）暖黄字 + 深紫描边；`_tick_disconnect_pulse(delta)` 每帧
  `scale = 1 + 0.06·sin(t·4.6)`（约 1.37 秒/周期，0.94–1.06 小幅等比缩放，pivot 为文字中心），由 `_process` 驱动；重连自动隐藏；不影响键鼠与其他玩家。
  拆出 `_tick_disconnect_pulse` 便于测试确定性步进；`preview_phase10_disconnect.tscn` 可直观预览。
- **NPC 2D 剪纸风格保留**：用户明确喜欢九阶段的纸片小人，保持 `Worker._build_visual` 不变（`Body` 合并纸片网格 + `Marker` + `Shadow`，
  正面朝 +Z 的层叠剪纸），不退回胶囊/球体；十阶段测试加结构回归断言（节点存在、单网格顶点数 ≥60、`_body == Body`），防止后续误删。
- **瞄准面板标题去重**：冷却进度保留在内容第 1 行（「装填中 X.X 秒 / 装填就绪」，装填中橙色高亮、逐帧刷新）；
  标题恢复固定「弩炮瞄准」，不再重复显示「· 装填中/就绪」；测试断言标题恒为「弩炮瞄准」且内容行仍显示冷却/就绪。
- **已知边界**：断连提示只响应运行期 `Input.joy_connection_changed`，不检测开局即缺失手柄（debug/无手柄环境不显示，避免测试/预览误报）；
  岛屿名池按颜色 3 个（同色仅一名玩家，故无需同池去重压力）；断开期间仅显示提示，不暂停对局/不屏蔽其他玩家。

## 37. 十一阶段：面板长按 / 三人分屏 / 自动飞控与自动起飞 / NPC 精确指派 / 点击弩炮

本轮原需求见 `docs/REQUIREMENTS-phase11.md`。核心决策：

- **研究/作战面板长按快速切换**：
  - `PlayerInputSource.nav_hold_vector()` 返回持续按住的方向（键盘 W/S/↑/↓、A/D/←/→；手柄十字键/左摇杆），`aim_hold_vector()` 改为委托它。
  - `PlayerRig._panel_input(delta)`：`nav_vector()` 边沿立即切 1 行；`_tick_panel_nav_hold(delta)` 在按住超过
    `PANEL_NAV_HOLD_DELAY=0.35s` 后按 `8→18 行/秒`（`PANEL_NAV_HOLD_RAMP=0.9s` 线性加速）连续 `hud.nav(axis)`；松开/换向/开关面板重置。
  - 短按仍只切 1 行；`hud.nav()` 夹紧 0..行数-1；对研究（14 行）/作战（8 行）/积木面板的上下选择生效，左右重排仍单步。
- **三人分屏两方案（设置可切换）**：
  - 新 `GameSettings`（`scripts/core/game_settings.gd`）统一读写 `user://settings.cfg`：兼容 `video/fullscreen`、`audio/volume`，新增 `video/three_player_layout`（`equal_area` 默认 / `equal_size`）；缺失/非法回退默认。
  - 主菜单设置页新增 `ThreeRow/ThreeLayoutButton`：点击在两种方案间切换、保存并更新按钮文字（`three_layout_label`）；面板扩为 700×590、行距 16 以容纳新行；手柄 A 经 `_activate_focus` 可切换。
  - 方案一 `ThreeEqualArea`：HBox 三列等宽，每块约 `(W-8)/3 × H`（1440×810 下 477×810；面积各约全屏 1/3，最大/最小≈1.002）。
  - 方案二 `ThreeEqualSize`：HBox 左列 VBox（两人各 718×403）+ 右列 `ThirdColumn`；第三人 cell 锚点 `top=0.25/bottom=0.75`、`offset_bottom=-2`，
    尺寸与左侧两人一致、垂直居中（中心 y≈404）；`_layout_root` 最底层加 `ThreeCenteredBackdrop`（深紫 `UIBackdrop`，薄荷星光，全屏），
    右侧上下空余自然露出背景；`_apply_layout` 先重置所有 cell 锚点再按方案重建；淘汰一人后回到 2 人主区 + 底部缩略条并移除背景。
  - `GameManager._ready` 读 `GameSettings.get_three_player_layout()`；`set_three_player_layout(mode)` 更新内存、写回设置并 `_apply_layout()`。
- **自动飞控成功/失败各 50%**：`AUTOPILOT_LOST_CHANCE` 0.7→0.5；`drone_autopilot` 科技说明、`_controller_label`、HUD 飞控/资源行、发射提示、
  README/DESIGN/DRONE_PROGRAMMING 全量改为 50%；测试覆盖 0.49 飞丢 / 0.5 成功；`lost_roll` 注入仍有效（0.1 飞丢、0.99 成功）。
- **NPC 每次点击只调 1 名**：
  - `Worker.is_idle()/is_mining()/is_chopping()`；`GameManager.order_gather`：找最近资源（≤16）→ 闲置优先（按离目标最近选 1 名）→ 无闲置则从另一工种调拨 1 名（砍树←挖矿 / 挖矿←砍树）→ 都没有则提示不重复指派；
    提示区分「已指派 1 名闲置 NPC …」/「已从砍树/挖矿调拨 1 名 NPC …」；鼠标点击、手柄光标 A、1/2/3 键全部走同一逻辑（`order_gather_nearest` → `order_gather`）。
  - `_tick_move` 在目标被抢采完时按原 `res_type` 重新找同类目标，保持工种；其余状态机（采完/耗尽/矿场循环）不变。
- **自动飞控「自动起飞」**：
  - `PlayerState.drone_auto_launch` + 新信号 `drone_produced`（主体生产完成时发出）；作战面板新增第 6 行 `toggle_auto_launch`，行数 7→8，装填拦截至第 7 行、编写程序至第 8 行。
  - `_try_auto_launch(index)`：require 自动起飞开 + 飞控自动 + 自动飞控科技 + 主体就绪 + 无在飞无人机 + 有存活敌人 → `launch_drone({"controller":"auto"})`（随机选敌、沿用 50% 飞丢）；已就绪时开启立刻起飞；关/切远控不触发；未挂弹提示不造成伤害。
  - `mount_bomb` 放宽为生产前/生产中可预先挂载（仅执行中禁止），挂载数随发射交给无人机；HUD 第 2 行/资源面板同步提示；`toggle_auto_launch` 未研究/非自动给出明确提示。
- **取消弩炮热键、点击弩炮设施**：
  - 删除 `PlayerRig._actions` 中 `fire → open_aim_panel`；`PlayerRig._actions` 的 `gather`（手柄 A）与 `GameManager._mouse_click_gather` 统一走 `GameManager.click_world(index, point)`。
  - `click_world` 先 `_try_click_ballista`（有弩炮且点击点与最近建造弩炮设备的水平距离 ≤ `BALLISTA_CLICK_RADIUS=4.8` → `open_aim_panel`），否则 `order_gather`；点击远处/半径外不触发，仍为采集。
  - HUD 键鼠提示改为「左键或 1/2/3 采集（每按一次调 1 名 NPC）· Q 造弩炮 · 点击弩炮设施 瞄准发射 · R 研究所 · T 作战面板」；手柄提示改为「A 采集/点击弩炮 · LB 研究所 · RB 作战」；`fire` 按键名（F/X）保留给远控投弹与按键提示测试。
- **已知取舍/边界**：三人分屏方案在设置页切换（不在对局中）；自动起飞不带自动生产/自动挂弹（可预挂弹）；未挂弹自动起飞会浪费一架；NPC 初始/新刷新仍自动采集最近资源（真正闲置只在被停止/目标失效时出现），但每次点击「优先闲置、否则跨工种调拨」的规则保证可手动配比；点击弩炮用水平距离近似（非精确模型拾取）。

### 37.1 十一阶段补充（二）：设置页「手柄按键介绍」分页（代码手绘 + M4 视觉复核）

- 需求（`docs/REQUIREMENTS-phase11.md` 补充二）：设置菜单内部加分页「手柄按键介绍」；画一个手柄；游戏中有对应功能的按钮用文字表述功能（如 A 键从按钮处画一条线到旁边再写功能）；用户指定绘制方式为网上找图或 MiniMax M4 子代理绘制。实际执行：两次派 M4 子代理绘制均因调研超时未落盘（零产出），改由主代理按同一规格用纯 GDScript `_draw()` 代码手绘，并让 M4 子代理做两轮截图视觉复核（首轮指出 RT 锚点悬空、X 引线交叉、BACK/START 字号过小、折行、造型偏方、分页跳 150px；逐项修正后二轮复核确认可接受）。未使用网络图片（避免版权/来源不明素材）。
- 设置页改造（`scenes/main_menu.tscn` + `scripts/ui/main_menu.gd`）：
  - `VBox` 在 `Sep1` 后插入 `TabRow`（`TabBasicButton`「基础设置」200×46、`TabGamepadButton`「手柄按键介绍」260×46）；`Hint` 后插入 `GamepadPage`（`ExtResource("9_guide")` = `gamepad_guide.gd`，`custom_minimum_size=1080×460`、`size_flags_horizontal=4` 居中、默认隐藏）。
  - 保留原有 `VideoRow/ThreeRow/AudioRow/FullscreenCheck/ThreeLayoutButton/BackButton` 节点路径不变（测试/脚本依赖）；基础分页仍显示原三行 + Hint。
  - `_switch_settings_page(page)`：基础页 ↔ 手柄页切换；隐藏/显示基础行与 `GamepadPage`；标题 `设置` ↔ `手柄按键介绍`；`CenterPanel` offsets 在 700×590（`PANEL_HALF_BASIC`）↔ 1180×750（`PANEL_HALF_GAMEPAD`）间切换，VBox 间距 16 ↔ 10；`_update_tab_styles()` 活动分页金色 + `● ` 前缀、非活动变暗。
  - 操作：鼠标点击分页；焦点在分页按钮时键盘 ←→ 或手柄十字键左右切换（`_unhandled_input` 特判并让焦点跟到新分页按钮；否则十字键左右仍调主音量滑条）；回车 / 手柄 A 经 `_activate_focus` 激活分页按钮；`_open_settings` 默认回到基础页并聚焦 `FullscreenCheck`；Esc / 手柄 B 关闭；`current_settings_page()` 供测试。
- 手柄图（`scripts/ui/gamepad_guide.gd`，主代理代码绘制，**全部 `_draw()` 代码手绘，无外部图片/生成图**）：
  - 1080×460 设计；Xbox 布局手柄（左摇杆左上、十字键左下、右摇杆右下、ABXY 菱形右上、LB/RB 肩键、LT/RT 扳机、BACK/START 椭圆、中央 Guide、左右握把），深紫底 + 薄荷描边 + 金/薄荷/纸白点缀、圆角平涂、厚阴影，与项目卡通 UI 一致；未使用按键（Y/LT/Guide）灰色不引线。
  - 11 个有功能按键各有锚点圆点 + 引线（深色底 + 金色/薄荷线）+ 标题/说明文字块，数据 `CALLOUTS`（button/title/desc）：
    LB 研究所面板；左摇杆 移动视角（面板选择）；十字键 缩放/选择/瞄准（长按快调）；BACK 我的物资；右摇杆 圆形光标（A 采集/点击弩炮）；
    RB 作战面板；A 确认/采集/点击弩炮（加入准备、菜单确认、面板执行/发射、每按派 1 名 NPC）；B 关闭/取消/返回；X 手动投掷航弹（远控中）；START 暂停菜单（集结返回/结算返回）；RT / ZR 远控加速 ×4/3。
  - 底注「图示为 Xbox 布局 · Switch Pro 自动交换 AB/XY（按手柄上印刷字母对应）· 灰色按键暂未使用」；`callout_entries()` / `callout_count()` / `anchor_points()` / `line_count()` 供 smoke 断言；`tests/preview_gamepad_guide.tscn` 单独预览。
  - 视觉复核：M4 子代理用 `read_image` 复核两轮（手柄可辨识度、按键字母、11 条引线不交叉/不压字、文字不溢出、分页按钮位置）；主代理在设置页内截图并纳入 `docs/screenshots/gamepad_guide.png`、`gamepad_guide_preview.png`、`settings.png`。
- 已知边界：手柄图是静态自定义绘制（不含动态按键反馈/设备检测高亮）；Switch Pro 仅以底注说明按物理位置交换 AB/XY；手柄分页在 1440×810 下完整显示，更小窗口（如 1152×648）可能超出面板，主菜单面向项目固定 1440×810 窗口。



