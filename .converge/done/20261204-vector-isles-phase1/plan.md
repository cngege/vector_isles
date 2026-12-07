# 收敛对象：矢量群岛 · 一阶段开发（代码项目）

## 对象说明

- **对象类型**：可运行的 Godot 4.7 游戏项目（GDScript），不是计划文档。
- **一阶段范围**：3D 场景 + 2.5D 玩法框架；本地分屏 2-4 人；随机岛屿；采集经济；远程武器攻击；物资面板。
- **原始需求**：`docs/REQUIREMENTS-phase1.md`（逐字保存）。
- **项目说明**：`README.md`；架构说明 `docs/DESIGN.md`。

## 产物清单

| 路径 | 说明 |
|------|------|
| `scenes/main_menu.tscn` / `scripts/ui/main_menu.gd` | 主菜单（固定天空盒/海面/远景岛） |
| `scenes/join_screen.tscn` / `scripts/ui/join_screen.gd` | 集结界面（键鼠/手柄按加入键确定人数、准备、倒计时） |
| `scripts/ui/join_roster.gd` | 集结规则纯逻辑（人数/准备/锁定） |
| `scenes/game.tscn` / `scripts/game/game_manager.gd` | 对局场景（固定环境）与对局主控（分屏、岛屿、战斗） |
| `scripts/game/island_builder.gd` / `island.gd` | 随机岛屿与建筑/资源点生成 |
| `scripts/game/player_state.gd` / `worker.gd` / `resource_node.gd` / `projectile.gd` | 经济、采集、远程攻击 |
| `scripts/game/player_rig.gd` / `player_hud.gd` | 每人相机/输入与 HUD/物资面板 |
| `scripts/core/game_const.gd` / `game_session.gd` | 常量与跨场景玩家名单 |
| `assets/theme/ui_theme.tres` | 中文 SystemFont 主题 |
| `tests/smoke_test.gd` | headless 确定性冒烟测试 |

## 验收断言（Reviewer 须逐条独立验证）

- **A1 固定环境在场景中**：三个场景文件内含 `WorldEnvironment`（ProceduralSkyMaterial + Sky + Environment）、`Sea`（PlaneMesh + 材质）、`Sun`；运行脚本不动态创建天空盒/海面。
- **A2 键鼠/手柄加入**：集结界面监听键盘/鼠标/`InputEventJoypadButton`；同一设备不重复占位；最多 4 人。
- **A3 最少 2 人 + 全员准备**：`JoinRoster.can_start()` 仅当 ≥2 人且全部 ready；界面倒计时后自动开始。
- **A4 中途无法加入**：开战时名单 `close()`，此后加入/离开被拒绝。
- **A5 随机岛屿与归属**：对局开始时按玩家数生成岛屿（位置/半径/资源随机），每名玩家绑定一座岛作为基地。
- **A6 只能看到自己的岛屿**：岛屿 i 使用独立渲染层；相机 `cull_mask` 只含公共层 + 本岛层；相机焦点限制在本岛范围。
- **A7 林场/矿场存在**：每座岛有 `lumber_camp`、`mine_camp` 以及可采集的树木/铁矿/铜矿。
- **A8 物资面板**：每名玩家可打开面板查看木头/铁/铜（键鼠 Tab、手柄 Back），面板由该玩家分屏内的 HUD 渲染。
- **A9 采集→建造→攻击→胜负**：工人采集增加资源；资源足够时建造弩炮；发射弩箭对敌方基地造成伤害；基地耐久归零淘汰；只剩 1 人时结算。

## 可机械验证手段

```powershell
& 'D:\noinstall\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe' `
  --headless --path 'D:\GodotEngineGame\vector_isles' --script 'res://tests/smoke_test.gd'
```

- 期望最后一行 `SMOKE RESULT: PASS`（exit code 0）。
- 场景级：Godot MCP `run_scene`（`res://scenes/main_menu.tscn`、`join_screen.tscn`、`game.tscn`）截图；
  集结界面可按 `Space` 两次验证加入/准备；对局内按 `Tab` 验证物资面板。

## 明确不在本阶段范围

- 联网对战、AI 对手、存档、音效/音乐、多兵种、寻路、经济平衡与美术资源。
- 敌方岛屿在己方视口不可见（需求 4 的直接结果）；攻击反馈通过 HUD。

## 流程约定（给 Reviewer 的说明）

- **本产物是 Round 1 之前的初始草稿**（由 lead 在进入收敛循环前产出，属收敛的前置条件）。
- **Round 1 起，任何产物修改只允许经独立 Executor 完成**；Orchestrator 不直接编辑产物文件。
- Round 0 合同谈判跳过（需求已逐条列出且验收断言可由需求直接推导，见 `_orchestrator-state.md`）。
- 本轮无 `attempts.md` 历史（Round 1）。

## Reviewer 关注点建议（非限制）

1. 五条原始需求是否都有可运行、可验证的实现（尤其 A1 固定元素、A6 可见性、A8 面板）。
2. 是否存在"声称实现、实际未接线"的路径（例如手柄输入、开战锁定、经济扣费）。
3. 单机分屏/多视口/渲染层实现是否有明显缺陷（相同时中重复渲染、输入路由失效、跨岛可视）。
4. 测试是否真实覆盖上述断言、是否存在测试自证（断言写死/空转）。
5. 是否引入需求之外的过度设计或未说明的行为。
