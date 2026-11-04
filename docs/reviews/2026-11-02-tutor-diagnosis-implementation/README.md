# 单题诊断与 Harness 配合：实施记录（2026-11-02）

本轮落实单题诊断审查的两项 P1 与相关 P2。保留单一 TutorAgent 和通用 Harness，不增加模型调用。所有会话均为合成输入、ScriptedModel 和隔离 SQLite；没有读真实学生会话，没有部署或安装 iPad。

修改基于已有未提交工作区。`baseline.json` 保存本轮修改前的哈希和本机备份；`implementation.patch` 只含本轮生产源码、文档及测试增量。旧审查目录 `../2026-10-30-tutor-agent-diagnosis/` 的反例、原始轨迹与结论保留，旧 audit.py 断言的是旧缺陷，不能作为修复后的通过标准，也不要直接重跑覆盖旧 evidence。

## 改了什么，为什么这样改

| 审查发现 | 本轮改动 | 保留的边界 |
|---|---|---|
| 原题答案核验被误当成全部小问核验 | ScriptStep 单独持有 answerAssessment；有界四则运算独立核验，冲突预案不下发，已展示的旧冲突小问记 unsure。其他参考保留限定反馈 | 概念、应用题、证明等仍可带练，但不能靠模型参考的匹配直接产生客观错误 |
| 诊断只查证据 ID，且缺省补最新记录 | 领域 `diagnosis.admit` 要求显式引用、支持/反证互斥、可用的已提交作答；确认/排除/纠正另须审定目标与有核验依据的相关判断。记录逐条接纳/拒绝原因 | 模型自行添加的“目标”不构成审定；PlannedStep 不开放 diagnosisTargets |
| 任意正确作答可以宣称错误根因已纠正 | repaired 要求当前 confirmed，并在之后的同一目标上无帮助答对；保留原确认的 confirmation_ids | 原题做对不自动修复诊断；修复也不证明长期掌握 |
| 多条 new 互相覆盖 | hypothesis_id 与库内标签分开；服务端分配新实例 ID，后续显式引用 | 旧 new 按记录分配 legacy ID，不通过文案相似性猜测身份 |
| 来源与引用在上下文中丢失 | Evidence 保存判断来源、当时的参考资格、objective 与 turn；上下文含当前作答、活跃引用和最近记录，最多 24 条。缺失引用明确列出 | 被裁剪的旧证据不会被虚构；强状态缺证据时退为待验证 |
| 教学尝试影响客观学情 | Ledger 保留教学尝试与 verified_wrong_attempts 两种计数；对外 wrongAttempts 仅投影后者，结果归因也使用有依据的错误 | 教学卡点和提示仍按实际过程工作；未知独立性保持保守 |

工程验收只能证明上述条件被执行，不能替代对参考题意、错答信号、区分性和教学效果的审定。

## 职责与控制流

调整前，原题核验通过后，中间小问直接按模型参考判定；诊断引用可默认补为最近证据，后续直接导出标签。调整后将参考范围、教学进展和诊断准入分别处理：

```mermaid
flowchart LR
    S[学生作答] --> R[本问参考资格与答题模块]
    R --> E[Evidence 保存当时来源与资格]
    E --> T[教学尝试计数与下一步帮助]
    E --> O[有依据的错答计数与客观结果]
    E --> A[TutorAgent 提出诊断与教学动作]
    P[服务端审定的目标与错答映射] --> D[diagnosis.admit]
    A --> D
    D --> N[接纳或记录拒绝原因]
    N --> F[领域 snapshot / verify]
    O --> F
    F --> H[Harness 原子提交或回滚]
```

学生多轮教学循环、单轮内部技能调用、提议拒绝修正及提交恢复循环沿用原运行时。本轮只改变教学领域对证据、诊断和结果的准入，没有把教学策略移入 Harness。备课仍共用；审定元数据不由备课模型决定。

主要内部接口：

- `ScriptStep.assessment / diagnosis_targets`：题目本身的答案资格，以及服务端审定目标；均随内部脚本持久化，模型生成结构不开放后者。
- `Evidence.reference_assessment / objective / turn`：在作答发生时冻结来源；之后的核验不会重写历史。
- `Ledger.answered(..., objective=False)`：教学尝试与客观计数分开。未显式给出资格就不能算客观错误。
- `DiagnosisUpdate.hypothesis_id`：可选，旧模型输出仍可解析；强结论现在需要显式支持和审定依据。
- `diagnosis.admit(...) -> (note | None, reason)`：相关性、置信状态、支持链与身份的领域准入。
- `TutorAgent.verify`：额外核对对外诊断和有依据的错误计数，拒绝与检查点不一致的结果。

`diagnosis_admissions` 与判分、教学状态一起参与原事务。结果被 Runner 拒绝时，即使诊断先在本轮内被接纳，也不写入恢复点；可能已交付的帮助按既有保守语义保留。

## 对照与可复核证据

| 对照 | 旧轨迹 / 旧行为 | 新验收与轨迹 |
|---|---|---|
| 小问 `2+3` 参考写 `6`，原题参考仍为正确的 `160` | 旧 `evidence/07-checkpoint-answer-trust.json`：学生答 5 被程序判错 | `test_conflicting_planned_checkpoint_is_never_shown_or_graded`；新 `evidence/01-conflicting-reference.json`：错误小问未展示，后续正确小问可正常判对 |
| 同一个正确作答同时作为支持和反证 | 旧 `evidence/01-contradictory-confirmation.json`：确认错误的折扣误解 | `test_overlapping_diagnosis_evidence_is_rejected_and_persisted`；新 `evidence/03-rejected-diagnosis-recovery.json`：拒绝 overlap，重启后拒绝原因仍可读，最终无该诊断 |
| 无关的算术正确作答修复折扣误解 | 旧 `evidence/02-unrelated-repair.json`：repaired 被接受 | `test_arithmetic_verification_alone_cannot_repair_a_concept`；只核验计算结果不能替代审定目标 |
| 有效相关探针 | 旧准入没有证明相关性的条件 | 新 `evidence/04-reviewed-probe-positive.json`：测试专用审定的加法探针可确认、随后独立探针可修复；原题做对不重写状态 |
| 不同 new；跨最近 12 条的引用；旧确认；引用消失 | 旧 03 / 05 / 06 轨迹分别展示身份碰撞、来源丢失、悬空引用 | `test_new_hypotheses...`、`test_context_retains...`、`test_lost_reference...`、`test_repair_keeps_confirmation_lineage...` |
| 未核验参考的错答影响结果 | 即使原题答案核验通过，中间错误参考也能产生客观错误计数 | 新 `evidence/02-provisional-reference.json` 及 `test_only_verified_mistakes_reach_objective_results_even_after_solving`：教学尝试继续记录，对外客观计数不受污染 |
| 准入已发生，但提交失败 | 缺少针对新诊断记录的事务反例 | `test_runner_rejection_rolls_back_an_admitted_diagnosis_and_its_grade`：在 verify 边界明确拒绝，核对内存与 SQLite 中诊断、作答、客观错误全部回滚 |

这些轨迹均是合成反例或正例，不是实际学生样本。原题最终答案 160 的评分依据是 `128 ÷ 0.8 = 160`；算术探针的评分依据直接从原题面独立计算。正例里的目标映射由测试夹具配置，验证的是程序对审定材料的执行，不证明现实题库已经经过教研审定。

## 兼容与回退

本轮已更新产品、运行时与协议语义说明。没有增加 SSE / SessionOutcome 字段，也没有改变客户端答案匹配算法；对 wrongAttempts 的修正使用原有客观错误含义。客户端已有 evidenceEligible 分流，`tutor_controller.dart` 会把不具备资格的结果记录为 activityOnly。

旧内部脚本缺少小问资格时补做可机械核验的检查，其余保持未核验；旧 Evidence 缺少资格和来源保证时按非客观处理；旧 Ledger 缺少 verified_wrong_attempts 时按 0。旧诊断保留 legacy_status，强结论降为疑似。已经提交过的结果、事件重放及客户端既有学情不会被追溯修改，本轮没有做历史数据清洗。离线演示的固定参考与真实服务端审定流程仍需区别对待，不用离线示例的命中频次替代服务端准入。

回退前先检查补丁是否仍与本轮末尾一致：

```bash
git apply -R --check docs/reviews/2026-11-02-tutor-diagnosis-implementation/implementation.patch
```

本轮已执行上述只读检查。真正回退时才去掉 `--check`；若之后已有新编辑导致检查失败，应按增量逐项合并。不要对整个工作区执行 reset。没有数据库 schema 迁移；旧代码可忽略内部新增字段，但会恢复旧的诊断准入局限。

## 验收命令

最终验证：Ruff 代码检查与格式检查均通过；pytest 收集 1,479 个节点，14 个互不重叠的分组全部真实退出为 0，共 1,479 passed（含 Harness 330 项），无失败或跳过。分组验证脚本整体退出码为 0。另在临时副本反向应用本轮补丁，还原的全部原有文件哈希与 baseline.json 一致，新增文件被正确移除；实际工作区未执行回退。机器可读结果及最终文件哈希见 final-summary.json。

在仓库根目录运行完整检查：

```bash
services/ai-gateway/.venv/bin/python docs/reviews/2026-11-02-tutor-diagnosis-implementation/verify_gateway.py
```

脚本先运行 make lint、收集全部 pytest 节点并验证唯一分组，再启动普通 pytest 子进程；只在每组真实退出为 0 时成功。日志及退出码在 `checks/` 与 `verification.json`。本轮先运行过 make check，单进程出现旧断言失败并在累计运行中耗时很长，已中断，保留 `make-check.log`；没有把它记成通过。`first-pass/` 保留分组发现的旧断言问题，最终检查另行记录。

聚焦这次准入与恢复验收（在 services/ai-gateway 中）：

```bash
PYTHONPATH=src:. .venv/bin/python -m pytest tests/tutor/test_diagnosis.py tests/api/test_tutor_diagnosis.py tests/api/test_tutor_integrity.py -q
```

需要重新导出合成会话时给上述命令设置 `TUTOR_DIAGNOSIS_EVIDENCE_DIR` 到新的输出目录，保留旧 evidence 便于比较。无需真实模型或真实学生库。

教研验收：独立解原题与每个探针，列出各选项/错答能支持和不能支持的解释，设计相近但能区分候选误解的问题，明确哪些提示会污染“独立”判断；复核正确、错误、相关反证和无关正确作答是否进入预期状态。只有完成这一步，才能为生产脚本配置 diagnosisTargets；当前生成备课没有审定映射，因此仍以疑似诊断支持带练。未核验参考仍可能影响带练路线与卡点询问，模型自由文本也可能提出不当解释；这些不能由本轮结构准入保证消除。真实模型的反馈准确性、策略优劣与长期学习效果仍需独立样本或对照研究，本轮未证明。
