---
type: retrospective
object_slug: 20261204-vector-isles-phase1
generated_at: 2026-12-04T00:52:00+08:00
---

# Retrospective · 20261204-vector-isles-phase1

## 1. 结束模式

**终止-a 严格首轮通过**：Round 1 由 fresh Reviewer 独立评议，verdict = `可执行`，blocking_issues = 0，deterministic_check = pass。
共 1 轮 outer loop（未触发盲审复核：盲审仅在经历 ≥2 轮 outer loop 且 verdict=可执行时触发）。

## 2. 阻断轨迹

R1 = 0（唯一一轮即零阻断；无单调下降过程可报告）。

## 3. Antipattern 巡查

| Round | 类型 | 对象 | 触发结果 |
|-------|------|------|---------|
| — | 无（Round 1 无 attempts.md 历史，Reviewer 未记录 design-layer 反模式） | — | — |

## 4. Executor 路径依赖评估

- 本轮**未 spawn Executor**（零阻断，无修复轮），不存在反折中 / 方案锚定 / 最小补丁的实际触发。
- 产物在 Round 1 之前由 Orchestrator（lead）作为**收敛前置初稿**完成，并已在 plan.md 与 Reviewer prompt 中向 Reviewer 诚实披露；Round 1 期间 Orchestrator 未直接修改任何产物文件（boundary_check: pass）。

## 5. Reviewer 间 Verdict 分歧分布

| 轮次 | Verdict | 阻断数 | 归因分布 |
|------|---------|--------|----------|
| R1 | 可执行 | 0 | 无阻断；7 条 suggestion（场景/渲染层/HUD 测试缺口、失败 UI 未接线、弹道层可见性、随机性断言自证、死分支/未用字段、手柄路径未覆盖、退出清理告警） |

## 6. 降级影响评估

无降级：
- Reviewer 为真实 fresh-context Spawn（DSH subagent，独立实例 `r1-reviewer`），非 orchestrator_self。
- 未发生 inner loop 降级（无修复轮）。
- 确定性检查由 Reviewer 独立复跑两次（exit 0，55 PASS / 0 FAIL），非采信 Orchestrator 自测。
- 披露项：初始草稿由 Orchestrator 在收敛循环外产出（前置产物），已向 Reviewer 明示，按「前置草稿 → Round 1 起仅 Executor 修改」的边界执行。

## 7. 经验教训

1. **需求结构化直接决定验收可推导性**：用户 5 条需求 + 玩法描述可机械转成 A1-A9 断言，Round 0 合同谈判跳过未造成返工；这是「对象已足够清晰时跳过 R0」的正面样本（仍保留 `_orchestrator-state.md` 的 skip_reason 记录）。
2. **独立验证 > 自测**：Reviewer 不仅复跑 headless 冒烟测试，还额外用 `execute_script` 做了 4 组独立断言（场景固定元素、渲染层/cull_mask、HUD 面板、2/3/4 人分屏）与 MCP `run_scene` 实机截图；这些验证抓到了自测未覆盖的场景级断言缺口（suggestion #1），也确认了 A1/A6/A8 实机成立。
3. **需求原文与产物检查顺序**：按模板先读产物形成独立判断、再读原始需求，Reviewer 因此能同时给出「需求覆盖通过」与「产物内部质量问题」两类独立结论，未被需求锚定。
4. **机械层成本可接受**：单轮评议使用 orchest.py reserve/register/record + budget gate 全链路，1 次 spawn、0 修复；流程开销主要在准备 plan/prompt，可控。
5. **值得固化的测试缺口**：场景结构（固定环境）、渲染层/相机可见性、分屏 HUD 归属目前只靠人工/Reviewer 复验，未进入提交的测试套件——下一阶段应把这些转成确定性测试，否则回归风险随场景改动上升。

## 8. 后续建议

1. **（延后，下一阶段）把 A1/A6/A8 场景级断言并入 `tests/smoke_test.gd`**：断言三场景含 WorldEnvironment/Sky/Sea/Sun、岛层唯一且 camera.cull_mask 只含公共层+本岛层、HUD 位于各自 SubViewport 内并可按 Tab 打开。
2. **（延后）接线失败 UI**：`_on_player_eliminated` 中调用 `rigs[st.index].hud.show_defeated()`（现为死代码）。
3. **（延后）弹道渲染层**：按设计意图把弩箭分配到攻击方/受击方相关层或独立反馈层，避免「敌方岛屿不可见但敌方弹道可见」的张力；或明确保留为受击预警。
4. **（延后）测试随机性断言**：改为跨 seed / 跨两次对局比较中心与半径差异，替换当前同义反复断言。
5. **（延后）清理死分支/未用字段**：`join_roster.gd` 不可达 DUPLICATE 分支、`PlayerState.spawn_point`。
6. **（延后）手柄路径合成事件测试**：用 `Input.parse_input_event` 构造 InputEventJoypadButton 覆盖加入/准备/面板路径。
7. **（延后）headless 退出清理**：释放测试节点 + quit 前等待一帧，消除 ObjectDB/资源泄漏告警。

## 9. Round 0 合同谈判评估

- **决策**：跳过（contract_status: skipped）。理由：用户需求逐条明确，验收断言可直接从需求推导；初始草稿已自测通过，合同谈判的边际收益低于成本（SKILL「对象极简 → 跳过并记录理由」）。
- **结果**：Round 1 直接以 plan.md 中的 A1-A9 作为验收断言，Reviewer 未提出 `contract_amendment_required`，未发生「合同缺口导致返工」。决策成立。

## 10. Rubrics 评估

无 contract.md，未定义 Rubric 维度，故无 rubric_scores。

## 成本数据

- Spawn 次数：1（outer-reviewer R1）；Executor spawn：0；盲审：0；设计审查：按 SKILL 可选触发，归档后单轮 advisory 执行。
- outer loop：1 / 预算上限（默认 8）。
- 修复轮：0；inner loop：0。
- 产物：3 场景 + 15 脚本 + 主题 + 文档 + headless 冒烟测试（55 断言 PASS）。
- Reviewer 独立复验：headless 测试 ×2、`execute_script` 独立断言 ×4 组、MCP 实机场景验证 ×3 场景 + 交互截图。

## 11. 收敛后修订记录

无（本次为首次收敛，无 reopen 修订）。
terminal_decision_event_id: 7754406a-67fa-466a-a714-84390863e14f
terminal_decision_value: 可执行
