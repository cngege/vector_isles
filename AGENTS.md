# AI / 新开发者接管说明（vector-isles）

> 任何新接手的 AI 或开发者，先按顺序读：
> 1. 本文件
> 2. [README.md](README.md)（玩法、操作、阶段对照、数值）
> 3. [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)（架构、编码规范、测试/导出流程）
> 4. [docs/MCP.md](docs/MCP.md)（Godot MCP 连接方法）
> 5. [docs/DESIGN.md](docs/DESIGN.md)（设计决策与边界）
>
> 当前进度：一到十二阶段（含九阶段修复调整、十一阶段补充与十二阶段）+ HUD 精简已完成；测试 **877 项断言 PASS / 0 FAIL**；Git 最新提交见 `git log -1`。

---

## 1. 项目快照

| 项 | 值 |
|---|---|
| 游戏 | 《矢量群岛：飞控战争》本地分屏 3D/2.5D 即时战略，2–4 人 |
| 引擎 | Godot **4.7.2 stable mono**；项目是**纯 GDScript**，未使用 C# |
| 渲染 | Forward Mobile，Windows D3D12；窗口 1440×810 |
| Godot 可执行文件 | `D:\noinstall\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe` |
| 项目路径 | `D:\GodotEngineGame\vector_isles` |
| 主场景 | `res://scenes/main_menu.tscn` |
| 导出预设 | `Windows Desktop` → `exe/vector-isles.exe` |
| 版本控制 | Git；`.godot/`、`exe/`、`.dsh/` 等已忽略 |

---

## 2. 环境与命令

```powershell
$godot = 'D:\noinstall\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64.exe'
$proj  = 'D:\GodotEngineGame\vector_isles'

# 运行编辑器
& $godot --path $proj --editor

# 导入（新增 class_name / 字体 / 截图后必须执行）
& $godot --headless --path $proj --import

# 确定性测试（提交前必须跑；期望 877 PASS / 0 FAIL、stderr 无错误）
& $godot --headless --path $proj --script 'res://tests/smoke_test.gd'

# 导出 Windows
& $godot --headless --path $proj --export-release 'Windows Desktop' "$proj\exe\vector-isles.exe"

# 构建冒烟（退出码 0）
Start-Process "$proj\exe\vector-isles.exe" -ArgumentList '--headless','--quit-after','5' -Wait
```

- `--import` 时如果 Godot 编辑器正开着 Ziva 插件，可能出现 `ziva_agent` DLL 复制/加载错误；这是编辑器锁文件导致的插件噪声，不等于脚本错误。关掉编辑器再导入即可。
- 新增 `class_name` 后不导入会报 “Identifier not declared”；先 `--import`。
- 用 `read` / `edit` / `write` 工具改文本文件。**不要用 PowerShell `Set-Content`/`Get-Content -Raw` 改源码**：本机 PowerShell 默认编码曾把中文文档写成乱码。

---

## 3. MCP（Godot 编辑器内工具）

- 已配置 **Ziva MCP**：`streamable-http`，`http://127.0.0.1:7012/api/mcp`，工具超时 300000ms；仓库根目录 `.mcp.json` 可直接被 Claude Code 等客户端使用。
- 前提：Godot 编辑器打开本项目，且 Ziva 插件已启用；MCP 服务由编辑器内插件提供，编辑器关闭则不可用。
- DSH 侧插件：`@local/ziva-mcp`，源码在项目外 `D:\GodotEngineGame\dsh-plugins\ziva-mcp`（`cordis.patch.yml` 内含 endpoint）。
- 其他 MCP 客户端（Claude Desktop/Codex/Cursor 等）可把上面的 URL 配成 HTTP/streamable-http server；字段名因客户端而异。
- 不可用时的兜底：所有验证都能用上面的 Godot CLI/headless 完成；MCP 只是方便编辑场景/截图/读取运行错误。
- 排障：先看编辑器 Ziva 面板是否在线；必要时在 DSH 里禁用再启用 `@local/ziva-mcp`；端口/配置变化以 `cordis.patch.yml` 为准。

详见 [docs/MCP.md](docs/MCP.md)。

---

## 4. 开发规范（强制）

1. **纯 GDScript**：不引入 Lua/JS/Python/自定义脚本运行时，不新增 GDExtension（Ziva 插件本身除外，它不参与游戏运行）。
2. **数据驱动**：资源/科技/无人机积木等优先放 `scripts/core/game_const.gd`，不要散落魔法数字。
3. **命名**：`class_name` 用 PascalCase；变量/函数/信号 snake_case；常量 UPPER_SNAKE；UI/注释用中文，保持现有风格。
4. **节点路径稳定**：`scenes/main_menu.tscn`、`join_screen.tscn`、`game.tscn` 的既有节点路径被测试和脚本依赖；改结构要同步改脚本/测试。
5. **每个功能必配测试**：在 `tests/smoke_test.gd` 增加断言；视觉功能补 `tests/preview_*.tscn`；改 UI 后更新 `docs/screenshots/`。
6. **分屏不变量**：每玩家一个 `SubViewport`+相机；`Visibility` 层级控制可见性；共享同一 `World3D`；不要改成各玩家独立世界。
7. **无物理依赖**：项目用直接位置更新/导航网格，不要恢复 Jolt/物理体来实现移动。
8. **手柄**：所有面键逻辑走 `GamepadMap`（Switch Pro 自动交换 AB/XY）；菜单/面板要保留键鼠与手柄两套可达路径。
9. **UI 风格**：沿用 `assets/theme/ui_theme.tres` + `UIStyle/UIBackdrop` 的薄荷绿+深紫卡通风格；字体/参考素材鸣谢见 `docs/CREDITS.md`，不要移除鸣谢。
10. **文档同步**：功能变更更新 README 阶段表/数值、DESIGN 对应章节、测试数量（当前 877 → 新数字）。
11. **提交卫生**：不要提交 `.godot/`、`exe/`、`*.pck`、`.dsh/`、`.acl-recovery/`、临时 `~*.dll`；已有历史入库的 `.converge/` 不要继续扩展或新增；提交前 `git status --short` 应为空（除已忽略文件）。
12. **完成标准**：测试通过 + 构建可启动 + README/DESIGN/测试数同步 + 截图（若 UI）+ Git 提交；报告里写清实际运行命令与结果，不要声称未执行的验证。
13. **视觉任务的产出方式**：视觉子代理（MiniMax M4）**不能直接生成图片**——画面/图标/Logo/UI 图形类任务一律让它用**代码**完成：手写 `SVG`、`HTML/CSS`、`.gdshader`、`MeshKit` 程序化网格等；不要依赖图像生成通道，也不要让位图素材成为唯一来源。代码产出的视觉物必须在本仓库内 `--import` 后用 `run_scene`/截图验收。

---

## 5. 关键架构不变量

- `scripts/core/`: `GameConst` 数值/研究表/建筑位置、`GameSession` 名单、`Visibility` 渲染层、`PlayerInputSource` 设备输入、`GamepadMap` 面键映射。
- `scripts/game/`: `GameManager` 对局唯一命令入口（研究/建造/发射/采集/结算）；`PlayerState` 资源/科技/冷却/程序；`IslandBuilder` 随机岛+建筑占位；`Buildings` 模型构建；`Worker` 寻路/采集；`Drone`/`DroneProgramRunner` 无人机；`PlayerHUD`/`PlayerRig` 分屏 UI/相机。
- `scripts/ui/`: 主菜单/设置、集结、暂停、UI 主题工具。
- 玩家只能看到公共层 + 自己岛屿层；跨玩家攻击特效使用双方层。
- 游戏结束/返回主菜单使用 deferred 切场景 + 输入缓冲，勿改回同步 `change_scene`。

---

## 6. 当前进度

- 一到十一阶段完成：随机岛/采集/研究/弩炮瞄准与装填/无人机三种飞控/苍穹/分屏/结算/UI 重制/积木编程框架/建筑防重叠/发电厂/弩炮随机校准/剪纸视觉/岛名归属与手柄断连提示/三人分屏与自动起飞。
- 十一阶段（见 `docs/DESIGN.md` 第 37 节与 `docs/REQUIREMENTS-phase11.md`）：① 研究/作战/积木面板长按上下键连续快速切换（0.35s 延迟后 8→18 行/秒；短按仍 1 行）；② 三人分屏两方案可在主菜单设置切换并持久化（`GameSettings` / `video/three_player_layout`）：等面积三列（各 1/3）或等尺寸居中+深紫星光背景填充；③ 自动飞控成功/失败各 50%；④ 点击砍树/挖矿每次只调 1 名 NPC（闲置优先，否则从另一工种调拨）；⑤ 自动飞控可开「自动起飞」：主体生产完成即自动发射（可预挂弹）；⑥ 取消 F/X 热键打开瞄准面板，改为鼠标/手柄光标点击弩炮设施（水平半径 4.8）打开；HUD 提示同步更新。
- 十一阶段补充（见 `docs/DESIGN.md` 第 37 节末与 `docs/REQUIREMENTS-phase11.md`）：**可交互设施（弩炮/林场/矿场）悬停高亮描边**——`FacilityHighlight` 挂光环+提示并隐藏原名标签，`PlayerHUD.HoverOutline` 按设施纸片网格投影凸包绘制三层金纸描边（不覆盖本体，位于 HUD 文字/面板下）；键盘鼠标与手柄圆形光标均生效，开面板/遥控/淘汰/移出视口自动清除。
- 十一阶段补充（二）：**设置页「手柄按键介绍」分页**——`scenes/main_menu.tscn` 设置页顶部新增 `TabRow`（基础设置/手柄按键介绍），`main_menu.gd::_switch_settings_page` 切换内容与面板尺寸（700×590 ↔ 1180×750，两页固定顶边/分页按钮不跳动）；手柄分页 `GamepadPage` 使用 `scripts/ui/gamepad_guide.gd`（`GamepadGuide`，纯 GDScript `_draw()` 代码手绘 1080×460，M4 子代理视觉复核：Xbox 布局手柄 + 11 条锚点引线 + 功能文字块，`CALLOUTS`/`callout_entries()`/`anchor_points()`/`line_count()` 供测试）；`tests/preview_gamepad_guide.tscn` 单独预览；`tests/smoke_test.gd::_test_gamepad_guide_page` 覆盖分页切换/面板不越界/11 条按键文案与锚点/手柄 A·B·十字键/Esc 操作。
- **十二阶段（见 `docs/DESIGN.md` 第 38 节与 `docs/REQUIREMENTS-phase12.md`）**：① 两首原创循环 BGM（`assets/audio/bgm_menu.wav` 轻快 / `bgm_game.wav` 极轻量；`GameAudio`；`tools/gen_phase12_bgm.py`；主菜单/集结播 menu，对局播 game）；② 弩炮未开面板且光标选中时：**单击开瞄准面板、长按 ≥0.55s 快速发射**（`HoldProgressRing` 小型圆形进度，`quick_fire_ballista` 自动初始化最近目标）；面板内仍按下即发射；③ 林场/矿场仅光标选中时点击/A 或 1/2/3 才指派（`click_world` 先 `update_hover`→`hover_kind`；未选中不指派）；④ `GameClockOverlay` 全局显示已游玩+系统时间，设置「时间显示位置」五档（上方正中/四角），`ui/time_display`；⑤ 设置第三分页「键鼠按键介绍」`MouseKeyboardGuide`（1080×460 代码手绘：鼠标+键帽+19 锚点/19 引线/11 说明；`tests/preview_mouse_keyboard_guide.tscn`）；⑥ 设施与 NPC 视觉 0.8（`FACILITY_VISUAL_SCALE`/`NPC_VISUAL_SCALE`，`Buildings.apply_facility_scale` 幂等；Worker 根 0.8；`mine_entrance` 正交化）；⑦ **局域网联机**：autoload `Net`（`scripts/net/net_manager.gd`，ENet 主机权威/大厅/分配 `client_id`/断线同 ID 重连/白名单指令/0.1s 快照）+ `GameReplicator`（客户端应用全部玩家状态/NPC/弩炮/无人机/弹道/树木/淘汰结算）；主菜单「加入游戏」浮层、集结页多人开关/等待被加入/准备、设置默认多人+端口；每台机器分屏显示全部玩家（本机席位受控、远程只读无手柄光标）；`tests/lan_selftest_host.gd` + `lan_selftest_client.gd` 双进程端到端自检；⑧ `InputTypeBadge` 分屏右上角 64×40 纯图标显示键鼠/手柄（`input_badge_kind()`/`input_badge_rect()`）。
- 十二阶段测试：`_test_phase12_ballista_hold / scale80 / time_and_badges / audio / settings_and_lobby / mouse_guide / multiplayer_replication`（合计 877 断言）。
- 十阶段（见 `docs/DESIGN.md` 第 36 节与 `docs/REQUIREMENTS-phase10.md`）：① 岛屿名按颜色预置（蓝/红/绿/黄各 3 个主题名）随机抽取且同局不重复，修复红蓝都叫「赤岩岛」；② 手柄断开时只在该玩家分屏区域居中大字显示「玩家控制器已经断开」+ 半透明压暗 + 持续小幅循环缩放（1.0±0.06），重连隐藏；③ NPC 保持九阶段剪纸 2D 风格并加结构回归断言；④ 瞄准面板冷却只在内容第 1 行显示，标题固定「弩炮瞄准」不重复。
- 最近一轮（九阶段，见 `docs/DESIGN.md` 第 35 节与 `docs/REQUIREMENTS-phase9.md`）：采集飘字（林场/矿场上方）；远控存活 36 秒、雷达己方薄荷绿标记+图例、取消自动投弹改手动逐枚投掷；双弹挂架研究（槽位 1→2、每枚 60 伤害）；弩炮长按快速调角、重开面板不刷新角度、多瞄准单位；删除手动选敌（自动随机选敌/编程暂取最近）；树木缩小→耗尽→≤3 棵自动补种（生长动画）；岛屿恢复不规则轮廓且面积 ×1.5；NPC 改层叠剪纸小人（M4 视觉子代理）。
- 九阶段问题修复调整（用户试玩反馈）：① 弩炮装填冷却显示在瞄准面板内容第 1 行（实时「装填中 X.X 秒 / 装填就绪」，装填中橙色高亮；十阶段起标题固定「弩炮瞄准」不再重复显示）；② 弩炮偏差角改为**每次发射后重新随机**（`_roll_ballista_offset`，±8–22°、与上次至少差 4°），修复后续几发角度固定；③ 补种新树生成在**林场附近**（4.2–8.5，拥挤放宽到 11、≤11.5），不再全岛随机；④ 研究显示名「无人机多弹挂架」改为「**双弹挂架**」（科技 id `drone_bomb_slot` 不变）。
- 手动远控加速：远控飞控中长按 Shift（手柄 RT / Switch Pro ZR）飞行速度 ×4/3（快 1/3，`GameConst.DRONE_BOOST_MULT`）；自动/编程飞控速度不变，HUD 遥控提示/雷达提示按设备显示加速键。
- 已知限制：积木编程为框架版（6 块上限/无嵌套条件变量，见 DRONE_PROGRAMMING；编辑器支持块重排/选中操作）；无存档/AI；**十二阶段已有两首 BGM + 局域网联机（无音效/语音/公网穿透）**；单棵树有限 30 木但 ≤3 棵时在林场附近自动补种（不会枯竭）；发电厂不会被摧毁；弩炮偏差角每发重新随机、需按预览重新试射校准；手柄断连提示只响应运行期信号（不检测开局缺失手柄）、不暂停对局；NPC 为正面朝 +Z 的剪纸纸片人（不随移动转向）；三人分屏方案只在主菜单设置切换（对局开始读取）；自动起飞不自动生产/挂弹（可预挂弹）；弩炮点击用水平半径近似（4.8）；悬停描边为 HUD 屏幕空间凸包（绘制在前景树之上、整体外轮廓不是逐纸片镂空；林场光环可能被树挡一部分；悬停时隐藏原名标签）；手柄/键鼠按键介绍页为静态手绘图（不做动态按键高亮/设备识别），面向固定 1440×810 窗口（更小窗口可能超出面板）；**联机限制**：主机权威 + 10Hz 快照（约 0.1s 级延迟；苍穹拦截弹实体/部分爆炸/伤害飘字等瞬时特效未逐项同步；客户端不跑模拟；远程玩家分屏只读无手柄光标；主机暂停仅本地；仅主机可「再来一局」；断线重连依赖本机保存的 `client_id` + 同一主机，主机退出/换主机不保留对局；ENet/UDP 需防火墙放行、面向同局域网 IPv4）；长按阈值 0.55s；时间浮层分屏避让；缩放仅视觉 0.8。
- 推荐下一步：程序命名/多套保存与预设模板、条件积木、遥测条、编程飞控目标系统大改、平衡与 4 人试玩；见 `docs/DRONE_PROGRAMMING.md` 与 `docs/IMPROVEMENTS-phase4.md`。

---

## 7. 接手检查清单

- [ ] 读 README / DEVELOPMENT / DESIGN / MCP
- [ ] 跑一次 headless 测试，确认 877 PASS
- [ ] 打开编辑器，确认 Ziva MCP 在线（若需要场景/截图工具）
- [ ] `git status` 干净，确认最新提交
- [ ] 新增功能先加/改测试，再改代码
- [ ] 完成后跑测试 + 导出冒烟 + 更新文档 + 提交
