---
type: design-review
object_slug: 20261204-vector-isles-phase1
generated_at: 2026-12-04T01:02:00+08:00
reviewer_instance: design-reviewer
advisory: true
---

# Design Review · 20261204-vector-isles-phase1

> 单轮、咨询式、不阻断。审查对象：设计决策本身（7 维 DR1-DR7），不进入 blocking→repair 管道。
> 用户决策：**待定**（下一阶段启动时确认修复/延后/忽略；本轮未修改任何产物）。

## Summary

已读 `README.md`、`docs/DESIGN.md`、`docs/REQUIREMENTS-phase1.md`、`project.godot`、3 个场景、全部 15 个 GDScript、主题、`tests/smoke_test.gd`，以及归档中的 `plan.md`、`round-1.md`、`retrospective.md`。审查对象是设计决策本身，不是“实现是否符合规格”。

Round-1 已记录并显式延后的 7 条 suggestion（`retrospective.md:53-59`）大多属于实现细节，本报告不重复；唯一关联处是“敌方弹道可见”——那里只记录了一个接线症状，本报告指出其根因是**每玩家信息可见性缺少统一的归属规则**（属设计层）。7 个维度均有真实发现，集中在三处：①可见性模型未定义，且层分配没有单一所有者；②“框架搭建”承诺的扩展接缝没有落地（资源、玩家数、输入均为散落的字面量）；③固定环境在三个场景中复制并已漂移，文档同步失真。另有流程缺口（对局中无退出路径）、文档与代码的绑定不一致（LB/RB）、以及配置/过程残留等。

全程只读：未修改任何文件，未运行会改动项目的命令；设计审查不依赖冒烟测试运行结果，故未复跑。

## Findings

### consistency — concerns_found

1. **README 的需求对照表把三个场景并列为「WorldEnvironment … Sea … Sun、远景岛屿」的宿主**
   （README.md:22），目录说明与技术要点也用「全部写在场景文件里」的口径（README.md:53、83；docs/DESIGN.md:13），但 `scenes/game.tscn:28-56` 只有 Game/WorldEnvironment/Sun/Sea/IslandRoot/SplitScreen/VictoryLayer，没有任何 DecoIsland；实际只有 `main_menu.tscn:54-70` 有 3 座、`join_screen.tscn:54-64` 有 2 座。
   - location: README.md:22, 53, 83; docs/DESIGN.md:13 vs scenes/game.tscn:28-56
   - impact: 文档把“对局场景与菜单场景的固定环境构成一致”写成了事实。读者无法判断对局只有空海面是刻意构图还是遗漏，也无法据此复验需求 1。

2. **手柄控制文档与代码直接冲突**：README 写「切换攻击目标 | E | LB（右肩键）」（README.md:40），HUD 提示同样写「LB 换目标」（player_hud.gd:237），但代码监听的是 `JOY_BUTTON_RIGHT_SHOULDER`，即 RB（player_rig.gd:103）。且「LB（右肩键）」本身自相矛盾（LB 是左肩键）。
   - location: README.md:40, scripts/game/player_hud.gd:237 vs scripts/game/player_rig.gd:103
   - impact: 照文档操作的手柄玩家按 LB 不会有任何反应。这是唯一发现的、文档与实现直接冲突的用户可见问题；结构性原因见 maintainability 的绑定分散一条。

3. **README 声称「树木与矿脉数量」是随机的**（README.md:25），但铜矿数量写死：`island_builder.gd:45` 用 `range(rng.randi_range(2, 2))`（上下界相同，恒为 2），而铁矿是 `randi_range(2,3)`（:40）、树木是 `randi_range(10,15)`（:32）。
   - location: README.md:25 vs scripts/game/island_builder.gd:45
   - impact: 文档宣称的随机性不成立；同一处残留还会让读代码的人误以为存在随机分支。

4. **README 作为唯一入口，不指向 docs/DESIGN.md 或 docs/REQUIREMENTS-phase1.md**；其目录结构（README.md:50-62）只列 scenes/scripts/assets/tests，未列 docs/、addons/ 与 .converge/；DESIGN.md 也不回指 README。设计文档目前只被收敛归档 plan.md:7-8 引用。
   - location: README.md:50-62; docs/DESIGN.md; .converge/done/20261204-vector-isles-phase1/plan.md:7-8
   - impact: 新 agent/协作者从 README 出发找不到架构与原始需求文档，只能翻收敛归档。

### completeness — concerns_found

1. **运行流程缺少从「进行中的对局」退出或重开的边**：game_manager.gd:152-158 只在 finished 后接受返回键，`_return_to_menu`（:428-430）只有胜利界面按钮和 finished 分支可达；集结界面有 Backspace/B 退出（join_screen.gd:56-57、63-64），对局内没有等价操作。
   - impact: 本地多人原型最常需要“这局不打了”，现在只能杀进程。

2. **文档只给了本机绝对路径的运行/测试命令**（README.md:14-16、64-69；plan.md:39-41），没有导出/打包步骤（无 export_presets.cfg），工作区本身也不是 git 仓库，但已有 .gitignore/.gitattributes/.editorconfig。
   - impact: 交付物只能在作者这台机器上按说明跑；没有版本历史与回滚。

3. **手柄断连无定义行为**：手柄输入按设备号每帧轮询（player_rig.gd:59-74、88-114），断连后该席位相机与操作静默失效、比赛继续、无提示。
   - impact: 4 人同屏最常见故障会表现为“某人突然不能动”，易被当成游戏 bug。

### maintainability — concerns_found

1. **项目没有使用 InputMap**（全仓无 Input.is_action/InputMap 调用，project.godot 无 [input] 段），每个动作的绑定就地硬编码并重复：键盘分派 game_manager.gd:163-178，手柄分派 player_rig.gd:94-108，提示文案 player_hud.gd:236-237、join_screen.tscn:108/156，胜利提示 game_manager.gd:421-423，文档 README.md:31-41。
   - impact: 改一个键要同步 4 个代码/场景文件、2 处 UI 文案与文档；LB/RB 偏差已是代价。

2. **玩法数值分散**：弩箭飞行 2.4s 与弧高 24 在 projectile.gd:7-8，岛形参数 island_builder.gd:73-98，相机偏移/缩放 player_rig.gd:15/39，焦点比例 0.62 在 game_manager.gd:144，分屏布局数字 game_manager.gd:39-80；README.md:45-48 又用散文重复一遍。
   - impact: “去哪里调数值”没有唯一答案，调平衡要同时改代码与 README。

3. **中文字体链定义两份**：assets/theme/ui_theme.tres:3-7 与 island_builder.gd:310-315（Label3D 用，`_font_cache`）。
   - impact: 换字体时 3D 标签与 UI 会不一致，现有测试抓不到。

### boundary_clarity — concerns_found

1. **DESIGN 声称 game_session「只由集结界面写入；对局只读」**（DESIGN.md:21），但 game_manager 在名单为空时写入调试名单（:20-21），返回主菜单时又清空（:429）。同一静态全局有三个生命周期动作，所有权无归属。
   - impact: “单写者”不变式无法由代码/测试保证；加“再来一局/AI 自动开局”时成为灰色地带。

2. **每玩家可见性由渲染层实现，但“谁负责声明一个视觉对象的归属层”没有约定**：layer 由 island_builder 的每个 `_add_*` 各自设置（:268-307），worker.gd 手动复制（:51/64/76），projectile.gd:23-38 的弩箭与爆炸完全没设 layers（默认公共层 1，相机 cull_mask 含层 1：game_manager.gd:131）。
   - impact: 需求 4 的核心规则靠每个创建点自觉；二阶段新增任何实体都会重演同一缺口。

3. **UI 有三种产出方式且无规则**：菜单/集结界面在 .tscn 搭建，对局 HUD 由 player_hud.gd 代码新建，胜利结算界面由 game_manager.gd:370-425 代码新建整套 Control；game_manager（431 行）同时承担流程、输入、经济、战斗与 UI 构造。
   - impact: 新界面（暂停菜单、战报、结算重开）放哪里没有答案。

4. **IslandBuilder 承担三层职责**：随机岛屿生成（:9-50）、运行时建筑放置（build_ballista，:53-67）、通用网格/材质/标签工具库与 3D 字体缓存（:251-316）。
   - impact: 生成逻辑与绘制原语耦合；“画一个模型”没有独立模块。

### residue_and_redundancy — concerns_found

1. **三个场景把 SkyMat/Sky/Environment/SeaMesh/SeaMat 五个 sub_resource 逐字复制**（main_menu.tscn:5-36、join_screen.tscn:5-36、game.tscn:5-26），没有共享 .tres 或继承场景；复制已漂移：远景岛 3/2/0 座，而文档声称三场景都有。
   - impact: 同一信息维护三份且已经不一致，是本项目最典型的“改一处忘另一处”风险点。

2. **归档后 .converge/active/ 里仍留有 tmp/reviewer-prompt.md（约 5 KB）**，其引用路径在归档时已移到 done/；文件内绝对路径指向作者机器。另外 addons/ziva_agent（13 文件，约 18 MB）是编辑器工具插件，README 目录结构完全没提。
   - impact: 工作区混着“游戏产物/收敛过程产物/工具插件”三类东西，文档只描述第一类。

3. **配置与注释残留与当前设计不符**：project.godot:25-27 有 [dotnet] 但全仓无 C# 代码；project.godot:33-35 声明 Jolt Physics 但游戏无任何物理体；tests/smoke_test.gd:3 注释说测试由 MCP execute_script 运行，而 README:66-68/plan:39-41 记录的是 --script 命令行。
   - impact: 误导维护者并说明配置从模板继承后无人收敛。

4. **`island_builder.gd:45` 的 `range(rng.randi_range(2, 2))` 是空随机**，让读代码的人错误推断存在随机分支（README.md:25 正是这样描述的）。

### portability — concerns_found

1. **唯一运行/测试入口写成作者机器绝对路径与 PowerShell 语法**（README.md:14-16、64-69；plan.md:39-41），并锁定 mono 版 Godot；项目本身是纯 GDScript 却带 [dotnet] 配置。仓库无“目标平台/最低环境”声明。
   - impact: 交付物在别的机器上无法按文档复现。

2. **中文显示完全依赖系统字体**：主题用 SystemFont 指定 Microsoft YaHei/SimHei/Noto Sans CJK/PingFang（ui_theme.tres:3-7），无内置字体；3D 标签另有一份相同链。DESIGN 未说明这条取舍。
   - impact: 缺少这些字体的环境（精简 Linux、CI headless 截图、其他 OS）中文可能回退成方框。

### scalability — concerns_found

1. **资源被建模成固定三个键而非数据表**：RESOURCE_KEYS/RESOURCE_NAMES（game_const.gd:22-23）、resources 字面量（player_state.gd:15、28-32）、HUD 面板 `range(3)`（player_hud.gd:161-165、223-225）、README 数值表（:45-46）。需求原文“木头数量，铁数量，铜数量等”的“等”隐含后续会增加。
   - impact: 加第四种资源要同步改 5 处并记得改 README。

2. **AI/联机没有接缝**：玩家只以 kind 字符串 "keyboard"/"gamepad" 区分（game_manager.gd:84-90），输入由 PlayerRig 直接轮询物理设备（player_rig.gd:59-114），所有命令都是 game_manager 上的 per-index 方法（:210-327）——没有“输入源”抽象或统一命令入口。
   - impact: 二阶段的 AI/联机大概率不是“加一个模块”，而是改玩家创建、输入路由与命令分派；一阶段看起来干净的架构可能被推翻。

3. **「2-4 人」多处字面量重复**：分屏布局 match count 的 2/3/_ 分支（:39-80）、渲染层 `1 << (index+1)`（:95）、四色/四名数组（game_const.gd:9-16）、四个 Slot 标签（join_screen.tscn:116-138）；MAX_PLAYERS 存在但这些位置都不读它。
   - impact: “支持更多玩家”不是改常量，而要重写布局、扩数组、加 Slot 文案；作为框架，至少应显式承认“≤4”边界。

## Highlights（优先展示给用户）

1. **可见性模型缺少所有者/规则**（需求 4 核心规则的设计层根因）。需求 4 被实现为“岛 mesh 用独立渲染层 + 相机 cull_mask”，但没有把“哪些视觉对象对谁可见、由谁声明归属”变成有所有者的规则；弩箭与爆炸落在公共层 1，防守方能看到敌方弩箭从看不见的敌岛上空掠过，与 README 的 HUD 反馈意图相反；层分配分散在 island_builder、worker、projectile 三处。`why_it_matters`: 这是二阶段“雷达/战报”和 AI 对手的信息基础，没有规则时每加一种实体都会持续产生灰色地带；联机化后信息边界会变成公平性问题。`suggested_direction`: 在 DESIGN 补一节“信息可见性模型”（归属单位、允许跨边界的信息、统一约定或可见性服务）。

2. **“框架搭建”承诺的扩展接缝没有落地**。资源固定三键、玩家数量散落多处、输入映射两处维护、玩家类型只靠字符串区分。`why_it_matters`: 二阶段计划（更多兵种、AI、联机、更多资源）都要改散落字面量而非实现接口，“框架”实际没立起来。`suggested_direction`: 文档显式声明扩展契约（资源表、玩家/输入源、布局策略）；至少为“输入源→玩家命令”抽接口，让键鼠/手柄/AI/网络走同一入口；资源模型数据表驱动。

3. **固定环境三场景逐字复制且已漂移**（远景岛 3/2/0 座 vs 文档声称都有）。`why_it_matters`: 任何天色/海面/阳光调整需三处同步，漏改导致菜单与对局观感不一致，现有测试与截图难发现。`suggested_direction`: 抽共享 Environment/Sky/Sea 资源或公共环境基场景；DESIGN 写清每个场景应具备的固定元素。
