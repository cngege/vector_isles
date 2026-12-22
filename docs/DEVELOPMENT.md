# 开发指南（vector-isles）

> 面向接手的开发者/AI。先读 [AGENTS.md](AGENTS.md)；MCP 连接见 [docs/MCP.md](MCP.md)。

## 1. 技术栈

- Godot 4.7.2 stable mono，纯 GDScript；Forward Mobile，D3D12；1440×810。
- 本地分屏 2–4 人：每玩家 `SubViewportContainer` + `SubViewport` + 独立 `Camera3D`，共享 `World3D`。
- 无物理体移动；用位置更新 + 导航网格 + 轻量排斥。
- 无外部脚本运行时（Lua/JS/Python）；积木编程用 `DroneProgram`/`DroneProgramRunner` 纯 GDScript 解释 JSON。

## 2. 目录与职责

```
scenes/                  主菜单 / 集结 / 对局 / 共享环境
scripts/core/            GameConst（数值/研究/建筑占位/积木表）、GameSession、Visibility、
                         PlayerInputSource、GamepadMap
scripts/game/            GameManager（唯一命令入口）、PlayerState、IslandBuilder、Buildings、
                         Worker、ResourceNode、Drone、DroneProgram/DroneProgramRunner、
                         PlayerHUD、PlayerRig、Projectile、Interceptor、Explosion
scripts/ui/              MainMenu、JoinScreen、PauseMenu、UIStyle、UIBackdrop
assets/theme/            ui_theme.tres（ZCOOL KuaiLe 字体、深紫/薄荷 StyleBox）
tests/                   smoke_test.gd + preview_phase*.tscn/gd
docs/                    REQUIREMENTS/DESIGN/CREDITS/DRONE_PROGRAMMING/MCP/screenshots
addons/ziva_agent/       编辑器 AI 插件，不参与游戏运行；无需修改
```

## 3. 编码规范

- GDScript 风格：`class_name` PascalCase；函数/变量/信号 snake_case；常量 UPPER_SNAKE。
- 注释/UI 文案中文；新逻辑优先拆小函数，保持 `GameManager` 可读。
- 数值/科技/建筑位置/积木定义集中在 `GameConst`；不要在场景或 UI 里硬编码数值。
- 场景固定节点路径（如 `UI/Root/VBox/...`）被脚本和测试使用；要重构就同步改脚本、测试和文档。
- 修改 `project.godot`/`export_presets.cfg` 前确认必要；不要提交编辑器自动添加的无关 preset（如 Android）。
- 不要用 PowerShell `Set-Content` 改 UTF-8 源码/文档；用编辑工具。

## 4. 分屏 / 可见性 / 输入

- 岛层 `1 << (i+1)`；相机 `cull_mask = 公共层 | 本岛层`。
- 攻击特效/无人机等公共对象用 `Visibility.layers_for_players([...])`。
- 每玩家输入源 `PlayerInputSource`；面键一律走 `GamepadMap.button/logical_of`（兼容 Switch Pro）。
- 面板状态机：`PlayerRig._panel_input()`：面板打开时按对应键（R/T/Tab、LB/RB/BACK）关闭或切换。
- 菜单打开时游戏不暂停（除暂停菜单），手柄事件要 `set_input_as_handled()` 避免二次触发。

## 5. 功能开发流程

1. 在 `docs/REQUIREMENTS-phaseN.md` 记录需求原文（用户逐字要求）。
2. 设计：更新 `docs/DESIGN.md` 对应章节；涉及数值先改 `GameConst`。
3. 实现：小步修改；保留现有节点路径/存档格式兼容。
4. 测试：`tests/smoke_test.gd` 加断言；视觉功能加 `tests/preview_phaseN_*.tscn`。
5. 视觉：Godot MCP 截图，更新 `docs/screenshots/`（必要时 `.import` 一并提交）。
6. 文档：README 阶段表/数值/测试数量、DESIGN 说明、CREDITS（若新增素材）。
7. 验证：headless 测试 + 导出 + 启动冒烟；检查 `git status`。
8. 提交：一个阶段/功能一个 commit，中文/英文均按现有仓库风格。

## 6. 测试规范

- 测试入口：`tests/smoke_test.gd`，SceneTree 脚本，不依赖渲染；当前 **698** 断言。
- 固定种子/注入随机：岛布局用固定 RNG seed；自动飞控用 `lost_roll` 注入；避免真实手柄依赖。
- 新测试失败要修到 green；不要通过放宽断言掩盖逻辑错误（尤其是数值/冷却/可见性）。
- 4 人分屏/紧凑 HUD 需要断言面板不越界、关键控件可见。
- 视觉改动后跑一次 `--import`，避免字体/截图资源未导入。

## 7. 数值/机制入口

- `GameConst.RESEARCH_TECHS`：科技树（新增科技会自动进研究面板）。
- `GameConst.RESOURCES` / `RES_*`：资源表；`ResourceNode` 的 `infinite` 仅矿脉为真；九阶段树木有限单棵（`TREE_AMOUNT`）+ 耗尽补种（`TREE_MIN_TREES`），不要改回林场 `infinite`。
- `GameConst.BALLISTA_*`：弩炮伤害/装填/耗材/命中角容差/随机偏移范围/长按调角速率（`BALLISTA_AIM_HOLD_*`）。
- `GameConst.DRONE_*` / `POWER_PLANT_*`：无人机成本/速度/生产时间/发电厂供电；九阶段：`DRONE_BOMB_DAMAGE=60`、`DRONE_BOMB_SLOTS_BASE/DUAL`、`DRONE_REMOTE_LIFETIME_MULT`、`RADAR_OWN_*_CODE`、`ISLAND_AREA_SCALE`。
- `PlayerState.drone_bombs` 记录已挂载航弹数（`drone_has_bomb` 为只读 getter）；`bomb_slots()` = 1/2；`aim_initialized` 控制首次打开自动校准。
- 九阶段已移除 `target_index/target_display`：自动飞控随机选敌、编程暂取最近敌、弩炮多目标解算（`ballista_solutions`）；不要再恢复手动选敌。
- NPC 视觉契约：`Worker._body` 必须仍是 `MeshInstance3D`（`_process` 浮动其 `position.y`，基准 0.55）；`Worker._build_visual()` 纸片网格坐标统一减去 0.55，新增网格须为 `Worker` 子节点以便渲染层递归应用。**十阶段起用户明确要求保留该剪纸 2D 风格，不要退回胶囊/球体**；测试 `_test_phase10_island_names` 有 `Body/Marker/Shadow` 结构回归断言。
- 十阶段：`GameConst.ISLAND_NAMES_BY_SLOT`（按蓝/红/绿/黄各 3 个主题岛名）与 `GameConst.pick_island_name(index, used, rng)`；`GameManager._used_island_names` 记录本局已用名——改岛名/加颜色时必须保持颜色池互不重叠与去重。
- 十阶段：手柄断连提示由 `GameManager._on_joy_connection_changed`（连接 `Input.joy_connection_changed`）→ `PlayerHUD.set_controller_disconnected()`；HUD 最上层 `DisconnectOverlay` + `_tick_disconnect_pulse(delta)`；文案/缩放常量在 `GameConst.CONTROLLER_DISCONNECT_*`；只影响 `kind=="gamepad"` 且 `joy_device` 匹配的玩家。
- 十阶段：瞄准面板标题固定「弩炮瞄准」，冷却进度只在内容第 1 行（`_aim_row_text(0)`）与橙色高亮；不要再把冷却加回标题。
- 十一阶段：全局设置统一走 `GameSettings`（`scripts/core/game_settings.gd`）：`load_all/save_all`，新增 `video/three_player_layout`（`equal_area` 默认 / `equal_size`）；主菜单 `ThreeRow/ThreeLayoutButton` 切换，对局 `GameManager._ready` 读取，`set_three_player_layout(mode)` 可即时重建并写回。
- 十一阶段：`GameManager._make_player_box(n==3)` 分 `_make_three_equal_area_box`（三列等宽）/ `_make_three_equal_size_box`（左列上下两人 + 右列 `ThirdColumn` 内第三人锚点 `top=0.25/bottom=0.75`、`offset_bottom=-2` 垂直居中）；`_apply_layout` 先重置所有 cell 锚点；等尺寸模式由 `_add_three_centered_backdrop()` 在 `_layout_root` 最底层加 `ThreeCenteredBackdrop`（`UIBackdrop` 深紫星光）；淘汰后 `alive_cells<3` 自动回普通布局。
- 十一阶段：面板长按连发在 `PlayerRig._tick_panel_nav_hold(delta)`（`PANEL_NAV_HOLD_*`：0.35s 延迟、8→18 行/秒）；`PlayerInputSource.nav_hold_vector()` 为持续按住方向（`aim_hold_vector()` 委托它）；短按边沿仍由 `nav_vector()` 处理；不要把它并进 `nav_vector()`（否则短按会重复）。
- 十一阶段：弩炮点击入口 `GameManager.click_world(index, point)`（鼠标 `_mouse_click_gather` 与手柄光标 `PlayerRig._actions gather` 共用）→ `_try_click_ballista`（最近建造的弩炮节点水平距离 ≤ `BALLISTA_CLICK_RADIUS=4.8`）→ `open_aim_panel`，否则 `order_gather`；F/X 热键只保留给远控无人机手动投弹，不再打开瞄准面板。
- 十一阶段：NPC 分配在 `GameManager.order_gather`：`Worker.is_idle()/is_mining()/is_chopping()` 判定；闲置优先 → 无闲置从另一工种调拨 1 名 → 都没有则提示不重复指派；1/2/3 键走 `order_gather_nearest` → `order_gather`；`Worker._tick_move` 目标失效时按原 `res_type` 保持工种。
- 十一阶段：自动起飞 = `PlayerState.drone_auto_launch` + `drone_produced` 信号 → `GameManager._on_drone_produced` / `_try_auto_launch`；`toggle_auto_launch(index)` 为作战面板第 6 行（作战面板 8 行：0 弩炮/1 生产/2 挂弹/3 飞控/4 发射/5 自动起飞/6 装填拦截弹/7 编写程序）；`mount_bomb` 已允许生产前/生产中预挂；自动飞控 `AUTOPILOT_LOST_CHANCE=0.5`。
- 十一阶段补充（悬停高亮）：`FacilityHighlight`（`buildings.gd::_attach_highlight` 在弩炮/林场/矿场构建时挂 `Highlight` 子节点，须在 `Visibility.apply_layers` 之前）+ `GameManager.update_hover/clear_hover/hover_facility` + `PlayerRig._update_hover/_clear_hover` + `PlayerHUD.HoverOutline`（`_update_hover_outline`）。
  **不要再试「复制建筑网格 + 反向外壳」做描边**：项目剪纸网格绕序不统一（`_paper_box` 与 `_paper_cone` 相反、纸感材质 `cull_disabled`），外壳会盖住建筑正面变成整栋金色；现在的做法是 HUD 按纸片网格投影凸包画三层轮廓线（`HoverOutline._draw`），建筑本体不变色。
  悬停时 `FacilityHighlight.set_active(true)` 会隐藏设施顶层名称标签并由 `Prompt` 接替，清除时恢复；`update_hover` 的半径常量在 `GameConst.HOVER_RADIUS_*`；光环参数 `HOVER_RING_*`；描边颜色 `HOVER_OUTLINE_*`；新增可交互设施时需同步：`Buildings` 挂 Highlight、`GameManager.update_hover` 判定、`GameConst.HOVER_*` 常量。
- 十一阶段补充（二）：设置页分页在 `scenes/main_menu.tscn`（`TabRow/TabBasicButton|TabGamepadButton`、`GamepadPage` 引用 `scripts/ui/gamepad_guide.gd`）与 `scripts/ui/main_menu.gd`（`_switch_settings_page`/`_update_tab_styles`/`current_settings_page`；`PANEL_HALF_BASIC/GAMEPAD`；`_open_settings` 默认基础页；焦点在分页按钮时十字键左右切页，否则仍调滑条）。
  `GamepadGuide`（`scripts/ui/gamepad_guide.gd`）为纯 `_draw()` 代码手绘（无图片素材；M4 子代理做截图视觉复核并给出修改点：RT 锚点、X 引线走顶部通道、BACK/START 字号、显式换行、机身比例、分页固定顶边）；改按键功能/文案时同步改 `CALLOUTS`（11 项：LB/左摇杆/十字键/BACK/右摇杆/RB/A/B/X/START/RT / ZR）与测试 `_test_gamepad_guide_page` 的关键词断言；锚点用 `anchor_points()`、引线数 `line_count()`；预览 `tests/preview_gamepad_guide.tscn`。手柄分页面板 1180×750、基础页 700×590（两页共用顶边 offset_top=-375，VBox 顶对齐 + Spacer，切换时分页按钮不跳动；1440×810 窗口内）；新增设置行请放在基础页分组，不要破坏 `VideoRow/ThreeRow/AudioRow/FullscreenCheck/ThreeLayoutButton/BackButton` 节点路径。
- `GameConst.BUILDING_SITES` 与 `IslandBuilder._reserved_sites()`：建筑占位防重叠；新增固定建筑必须同时加占位半径。
- `PlayerState`：资源、研究、弩炮/瞄准、NPC、无人机/程序、发电厂、统计。

## 8. 导出 / 发布

- 仅导出 Windows Desktop：`exe/vector-isles.exe` + `vector-isles.pck`（构建产物不入库）。
- 导出后至少做一次 `--headless --quit-after 5` 冒烟，退出码应为 0。
- 构建不含 Ziva 插件运行依赖；`addons/ziva_agent` 只供编辑器使用。

## 9. 常见坑

- 新增 `class_name` 后必须 `--import`；否则测试报 Identifier not declared。
- 字体/截图新增后必须 `--import`，否则 .import 缺失。
- `--import` 时 Ziva 插件 DLL 被编辑器锁定可能报错；关闭编辑器或忽略该插件噪声。
- 文档/源码含中文，避免 PowerShell 编码转换；使用编辑工具。
- `project.godot*.tmp`、`~libziva_agent...dll` 是临时文件，不应提交；`.acl-recovery/` 是本地 sandbox 恢复产物，已忽略。
- `.dsh/`（godomaster 技能等）是本地 agent 配置，git 忽略；其他 AI 不能从仓库继承，请按 AGENTS.md/文档执行。
- 视觉子代理（MiniMax M4）**不能直接生图**：Logo/图标/画面类任务让它产**代码**（手写 SVG、HTML/CSS、`.gdshader`、`MeshKit` 程序化网格），再用 `--import` + `run_scene`/截图在引擎内验收；不要依赖图像生成通道。

## 10. 验收清单

- [ ] `--headless --import` 无项目脚本错误
- [ ] `--headless --script res://tests/smoke_test.gd`：PASS，0 FAIL，stderr 无错误
- [ ] UI 改动：新截图 + 4 人分屏不越界
- [ ] `--export-release` 成功；exe `--headless --quit-after 5` 退出 0
- [ ] README/DESIGN/测试数量更新；`git status` 干净
- [ ] 报告实际命令/结果/限制/回滚方式
