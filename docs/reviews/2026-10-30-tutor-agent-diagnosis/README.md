# 单个 TutorAgent 的诊断与 Harness 协作审查

2026-10-30。范围：当前工作区中的 `TutorAgent`、诊断、判分和通用 Harness 的接合处。本轮只增加审查材料，没有修改生产实现、客户端、生产数据库或部署。基线 HEAD 为 `54c3f7e4d59596734b216cdd0d01665bc1e06257`，但结论针对**包含原有未提交更改的工作区**，不能只凭这个 commit 复核。原始来源哈希、实际依赖版本、验证命令见 [verification.json](verification.json)。

## 结论

**单个 Agent 的定位基本合适，Harness 的执行边界也应保留；诊断的证据语义还不足以支持“已确认误解／已经纠正”的强结论。**

这里已有真实的观察、决策、行动和反馈：Agent 根据学生作答、最近对话、备课资源和学情，选择诊断、追问、解释、前置检查或最终核对。它不是只有名称的 Agent，也不需要通过增加工具、循环或 Agent 数量证明自己。对于一题一人的教学任务，这种受约束自主性合理。

主要缺口在业务层：程序匹配到了答案，并不证明参考答案正确；引用了作答 ID，并不证明它支持某条误解；答对了一问，也不证明某条误解被纠正。通用 Runner 能保证一个结果被一致地交付，却不能替代这些教学判断。

本次用 7 个固定模型边界实验复现了这些条件下的行为，并运行了 108 项现有相关回归。**7 个实验的通过表示“成功复现当前缺口”，不是诊断质量验收通过。**没有用真实模型或学生数据测量发生频率，也没有验证长期学习收益。

## 从产品目标建立标准

产品依据是：学生自己完成题目；从错答推断具体困难而非从头机械带练；帮助后仍验证理解；学习记录不夸大独立完成。参照当前 [讲题产品要求](/Users/liuxiao/Desktop/vibe-coding/aiclass/docs/product/features/tutor.md:130)，但不把历史实现和文档描述当作正确性证明。

| 标准 | 为什么影响这个产品 | 可复核的要求 |
|---|---|---|
| 作答、判分、诊断分开 | 同一个错答可能来自误解、计算失误或偶然选择 | 记录学生原话、判分方法、参考依据；错答只产生候选假设 |
| 诊断问题有区分力 | 反复让学生算数不能确认他是否理解“谁是谁的八折” | 明确在区分哪些假设，各类回答将怎样支持或排除它们 |
| 修正能真正生效 | 被排除的假设不能继续成为教学和错因依据 | 假设身份稳定，状态变化引用相关证据；保留独立的历史记录 |
| 帮助和验证分开 | 刚听过结论再答对，不能证明会独立做 | 记录帮助暴露、核验题与目标能力的关系，以及答案依据 |
| 运行保障不替代教学政策 | 可靠持久化错误诊断仍然是错误 | Harness 保证权限、预算、取消和原子提交；Tutor 负责诊断准入和结果含义 |
| 完成不等于掌握 | 一次原题答对只证明该次表现 | 区分本题完成、历史误解、当前诊断、独立迁移和长期学习 |

## 实际职责与控制流

`AgentDefinition` 是可执行能力契约：身份、版本、技能白名单和预算，不是完整的教学角色说明。教学角色分布在 `TutorAgent`、`tutor.decide` 指令、账本及领域守卫中。定义见 [tutor/agent.py:85](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:85)，通用定义见 [harness/agent.py:41](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/agent.py:41)。

| 对象 | 实际观察/职责 | 决策边界 |
|---|---|---|
| TutorAgent | 学生输入、程序/模型判分、作答记录、帮助、诊断历史、最近对话、学情、备课 | 读非最终题的自然语言回答；形成假设；选择问题与帮助；遇失败降级 |
| Ledger/领域政策 | 当前题、通过状态、错误次数、帮助阶梯、最终核对、变式 | 维护事实及产品底线；不会因为模型说“做完了”而完成 |
| Skill Harness | 组装指令与 Schema，调用路由模型，解析/校验，追踪 | 对 `tutor.decide` 用流式字段；该技能不带工具。其他技能可有自己的调用规则 |
| AgentRunner/TaskStore | eventId、任务版本、运行锁、预算、停止、Reserve、Finish | 重放、回滚、期限、原子提交；提交前调用 **Tutor 自己的** `verify` |

```mermaid
flowchart TD
    S[学生输入] --> R[TaskManager / AgentRunner]
    R --> T[TutorAgent]
    T --> J{本次作答能否判定}
    J -->|数值/选项/表达式| L[领域判题与 Ledger]
    J -->|最终题文字| C[tutor.judge 与答案出现值检查]
    J -->|非最终题自然语言| D[tutor.decide 的 read]
    C --> L
    D --> E[Evidence]
    L --> E
    E --> A[本轮上下文与决策编排]
    A --> H[Skill Harness / ModelRouter]
    H --> A
    A --> G[Tutor 领域准入与文字守卫]
    G --> O[Reply / SSE]
    O --> F[Finish 与领域 verify]
    F --> R
    R -->|waiting| S
    R -->|completed| X[本题结果与可选变式结果]
```

模型的教学决策是 `read → diagnosis → move → resource/question → message → reason`；判读反馈可以先发，诊断在被采用的决策完成时才写入。被拒绝的诊断不会写进有效状态，这点已经实现。**因此“读学生回答”和“接纳后续教学决策”是两个准入阶段，不能把整段 JSON 理解为一次不可分的提交。**

四类循环应分别理解：

1. **学生参与循环**：接收作答 → 判断/记账 → 更新诊断并选择帮助/下一问 → waiting → 等待学生。全部原题最终核对通过后进入收尾/变式。见 [agent.py:900](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:900)。
2. **模型内部循环**：`tutor.decide` 是一次流式结构化决策，没有工具循环；在这个产品中不是缺陷。文字最终核对、提示和收尾是同一个 Agent 调用的技能，并非需要独立状态的多个 Agent。
3. **被拒后的修正**：下一问不存在、重复、超额或不可核验时，可在 12 秒窗口内重新决定一次；已经读出的作答判定不重复读取。之后走完整降级路线。见 [agent.py:1283](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:1283)。
4. **执行/提交/恢复**：Runner 恢复检查点并驱动 Agent；Reserve 先保留已消耗编号及可能暴露的帮助；Finish 经 Tutor.verify 后把检查点与可重放事件原子提交；未提交则回滚到 Reserve。见 [harness/agent.py:139](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/agent.py:139) 和 [tutor/agent.py:656](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:656)。

```mermaid
flowchart LR
    I[输入 eventId] --> Q{已提交过?}
    Q -->|是| P[重放已提交事件]
    Q -->|否| B[恢复检查点并执行]
    B --> V[Reserve 编号/帮助暴露]
    V --> Y[对外 SSE]
    Y --> K{领域结果核验}
    K -->|通过| M[原子提交 / 等待或完成]
    B -->|停止/失败/超期| Z[回滚至最近 Reserve]
    K -->|失败| Z
```

预算分两层有其必要性：通用定义默认每任务 128 次模型调用、256 次工具调用、262144 个预留输出 token，每输入最长 180 秒；Tutor 另有 32 次教学决策、8 个自适应小问和流式等待期限。这不是简单重复：前者含提示、判题、收尾等执行支出，后者是教学范围限制。它们是否适合真实学生仍需时延与轨迹数据，不能从常数本身断言最佳。

共享备课还有明确的旁路：[planning.py:375](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/planning.py:375) 在 `execution_scope(None)` 下运行供多个会话复用的任务，因此 Tutor 的白名单和每任务预算不包含这些共享备课调用。复用任务不归属某个学生回合是合理选择，但不能把 Tutor budget 解释为整题全部成本上限。本轮未做共享备课全局并发、成本上限或缓存隔离的压力验证，列为未知，不据此建议把备课搬进学生回合。

## 按影响排序的发现与建议

### F1 · P1：小问参考答案的正确性不在核验范围内，却能产生确定的错误证据

**问题与原始证据。** [07-checkpoint-answer-trust.json](evidence/07-checkpoint-answer-trust.json)：原题为八折卖 128 元求标价；独立最终答案为 160。合成备课中只有一个小问故意写错：`计算 2+3 的值` 的参考答案是 `6`。系统接纳备课并将整课 `assessment.status` 记作 `verified`；学生答 `5` 后被记作 `source=program, verdict=incorrect`，账本增加错误，教学模型收到这条错误判定。独立评分依据 `Fraction(2)+Fraction(3)=5` 和 `128/(8/10)=160` 随轨迹保存。

**根因。** [planning.py:306](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/planning.py:306) 核验的是原题最终值；[ledger.py:35](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/ledger.py:35) 只将学生答案与小问 accept 匹配；[agent.py:979](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:979) 的答案信任守卫只针对 final。动态新出的小问已有独立四则运算核验，[turn.py:541](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:541)，但备课小问没有同等依据。程序匹配正确和数学命题正确是两件事。

**建议改变的职责/接口。** 保留 final assessment，但明确其范围；为检查点记录自己的 reference assessment。支持的四则运算复用现有独立校验；题库教研审核使用明确来源与版本。不能独立确认的概念/证明题保留模型评议属性，不伪装成已由程序证明的判分。`Evidence` 同时记录“怎样判的”和“参考答案凭什么可信”。这项责任属于备课/领域判题，不能搬进通用 Runner。

**收益。** 避免错误参考答案通过“程序判定”被放大为学生误解、错误次数和学习结果。

**代价与风险。** 不能把所有文字题都塞进算式核验；一律拒绝未认证小问会削弱可用性，需要明确哪些只做反馈、哪些可产出客观证据。独立模型最终值一致仍然不是数学证明。

**验证。** F1 反例修改后应得到 `reference conflict/未确认` 而非错误判分；原题 160 的核验仍有效。追加教研独立解答对照，覆盖正确小问、错误小问、不能程序判的概念题。无需对每问新增一个模型。

### F2 · P1：诊断准入检查了证据存在，未检查支持关系与诊断转移

**问题与原始证据。** [01-contradictory-confirmation.json](evidence/01-contradictory-confirmation.json)：学生正确选择“八折卖标价的 80%”，同一 `answer:1` 同时放在 support 和 contradict 中，模型却声称确认“八折是便宜了 80%”。更新通过领域准入、Runner 提交，并出现在最终 `outcome.diagnosis`。[02-unrelated-repair.json](evidence/02-unrelated-repair.json)：学生无帮助答对 `2+3=5`，被用于把折扣对象错误 `m1` 更新为 repaired；它没有验证折扣对象。

**根因。** [agent.py:588](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:588) 只检查已提交 ID、确认有支持、修复至少有一条无帮助的正确作答。缺失“证据在验证什么”和状态转移的约束；空 support 还会自动补最近一条。`TutorAgent.verify` 检查结果与账本的一致性，并不核对诊断链，[agent.py:310](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:310)。后者不是 Harness 错误地绕过了保护，而是领域没有提供这条保证。

**建议改变的职责/接口。** 在 Tutor 内集中一个诊断准入函数：拒绝相同 ID 同时作为支持与反证；确认/修复必须显式引用证据；给诊断问题标明 target hypothesis 及区分的备选解释。未建立相关性的作答不能把状态升级为 confirmed/repaired。规则验证引用、范围和转移；语义相关性需要教研映射或独立评阅，不能靠再加一个字段就称为已证明。诊断更新不合格时只保留假设/拒绝更新并记录原因，可以继续合法教学，不必把学生看到的整轮回复推倒重来。

**收益。** “有作答记录”不再被等同于“有诊断依据”；错误更新不污染下一轮与错题结果。

**代价与风险。** 过严会漏掉开放问题中的有效推理；教研映射也可能错。应保留模型说明和完整原话，允许待定，不通过程序猜语义。取消静默补最近证据前需对旧检查点作保守兼容。

**验证。** F2 两个反例必须禁止升级；增加一组教研认可的区分性作答正例，避免所有诊断都被拒；既有“被拒诊断不进状态”“排除覆盖确认”继续成立。最终验收看误确认、误修复和过度保守的逐例结果，不看测试总数。

### F3 · P2：所有库外假设用 `new` 作身份，新的猜测会覆盖另一条诊断

**证据。** [03-new-hypothesis-collision.json](evidence/03-new-hypothesis-collision.json)：先记录 `new/confirmed/把折扣对象用错了`，再记录 `new/suspected/把百分数当整数`。历史有两条，current_diagnosis 只剩第二条，第一条既未被排除也未被修复就失去有效身份；snapshot/restore 后相同。

**根因。** [agent.py:468](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:468) 按 misconception 字符串聚合最新状态；[turn.py:79](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:79) 将库外误解规定为 `new`。类型与实例身份混在一起。

**建议。** 每条假设有稳定 hypothesis_id；misconception_id 只是可选的题库映射。新发现由程序分配 ID，修正必须指向已有 ID。保留历史事件和当前视图；合并两假设应是显式操作。

**收益/代价/风险。** 避免模型发现新问题时抹掉旧问题；需要检查点版本兼容。旧 `new` 历史无法可靠自动拆分，不根据 note 字符串相似度假装重建事实。

**验证。** 两个库外假设可并存、可分别排除、重启身份不变；旧记录标 legacy/待确认，不能迁移为更强结论。

### F4 · P2：送给模型的上下文丢掉了证据来源，也可能丢掉正在引用的证据

**证据。** [05-evidence-provenance-loss.json](evidence/05-evidence-provenance-loss.json)：同一 Evidence 的 source 在 `program/agent/check` 间变化时，渲染出的作答行完全相同。[06-dangling-prompt-reference.json](evidence/06-dangling-prompt-reference.json)：在隔离 SQLite 中构造 13 条后续记录边界状态；旧 practice-entry 仍在检查点，仍被 active diagnosis 引用，但下一轮只取最近 12 条作答，模型看到 ID 却看不到原证据。此项是构造状态实验，不是从线上抽到的长会话。

**根因。** [turn.py:225](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:225) 不输出 source；[turn.py:242](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:242) 将作答、对话各按条数截断。`check` 也是模型参与的文字核对，不能简单写成“所有 program/check 都是真理”，应同时保留核验范围和方法。

**建议。** 由单个上下文投影函数构造：当前作答 + 当前假设引用的可追溯证据 + 最近对话；逐条注明判分者、参考依据、帮助与提交状态。超预算时明确哪些原证据不可见，不用孤立 ID 支撑强诊断。维持条数/token 上限，不通过无限扩上下文解决。

**收益/代价/风险。** 模型可识别自己的旧判断及旧证据；代价是有限 token 的重新分配，不能保证模型一定会正确利用来源。超出 MAX_EVIDENCE 的历史证据还需确定归档或失效语义，这次未做完整长期状态复现。

**验证。** 来源改变会改变上下文；所有 active 支持/反证都能看到原记录或明确标为不可用；超额时不会静默输出伪完整证据。随后用盲评对照判断这些信息是否改善真实诊断，而不能从字段出现就宣称改善。

### F5 · P2，结果语义建议：本题完成、历史误解和当前修复状态应明确区分

**证据。** [04-terminal-diagnosis-not-reassessed.json](evidence/04-terminal-diagnosis-not-reassessed.json)：入口错答被确认 m1，随后未获提示答对原题 160，本题 solved，current_diagnosis 仍为 confirmed，只引用入口记录。最终正确走 [agent.py:1069](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:1069) 的收尾，不再经过诊断决策。confirmed 与 repaired 在 [agent.py:477](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:477) 都映射为同一误解描述；[protocol/tutor.py:92](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/protocol/tutor.py:92) 的结果只是诊断字符串。

**解释边界。** 保留“曾经发生的错误”作为错题本说明是合理的；原题答对也不能自动宣称误解已修复。因此此轨迹不单独证明错误教学或错误掌握度。缺口是内部 current 状态和对外历史诊断缺少清楚的解释，不宜让调用方猜测。

**建议。** 保留兼容的历史 diagnosis 展示；内部或新字段明确 historical/current/resolution evidence。最终作答、变式和收尾形成一次明确的诊断复核触发，可以保持待定，不强制额外模型调用，不机械改成 repaired。

**收益/代价/风险。** 后续推荐与展示可区分“曾错在这里”和“仍需验证这里”；涉及协议版本与旧客户端默认值。若只修改文字却不改变状态使用者，不能算完成。

**验证。** 分别验收未解决、带帮助答对、原题独立答对、独立迁移成功这几条轨迹；教研定义各自可声称什么。延迟迁移与长期保持仍需真实学习研究。

## 哪些应保留，哪些应调整

| 选项 | 证据与判断 | 取舍 |
|---|---|---|
| 维持现状 | 现有执行保障可用；F1/F2 可使错误依据变成已提交诊断 | 可作为对照基线，不作为可信诊断完成态 |
| 最小调整 | F1–F4 均可在现有备课、Evidence、诊断准入和上下文投影中处理 | **优先建议**；保留单 Agent 与 Harness |
| 必要时局部拆职责 | 若状态转移仍散落，可将诊断状态及纯验证函数从 1500 行 TutorAgent 中抽出 | 以同一状态由一个入口修改为目标，不以文件数为目标 |
| 多 Agent/换框架/新通用循环 | 本次没有证明这些能解决任何一个反例 | 不建议；增加协作一致性成本，不能弥补原始依据缺失 |

应保留：单任务 TutorAgent、Ledger 作为执行事实、Skill 调用边界、Runner 的版本/权限/预算/幂等/回滚、诊断提议延迟写入、帮助暴露的保守持久化、原题最终核对与变式资格分开。

应删除或替换：`new` 作为实例键；强诊断静默补最近证据；把只验证最终值的课级资格暗示为全部小问资格；孤立证据 ID 的上下文。

应集中：诊断更新准入、状态投影与接纳/拒绝原因记录。应留在领域：何时算确认/修复、帮助策略、最终核对；**不应移动进通用 Harness**。

## 接口草案与迁移顺序

这是供评审的接口方向，本轮未实施，不要求新建这些模块或类。

```python
# 之前：misconception 同时充当分类和身份；verdict source 未表达参考资格。
DiagnosisUpdate(misconception="new", status="repaired", support_ids=["answer:1"])

# 之后：角色边界更明确；可以直接扩现有模型，而非创建更多 Agent。
Hypothesis(id="h:2", misconception_id=None, claim="折扣对象用错", status="suspected")
Probe(resource_id="p1", targets=["h:2"], discriminates=["对象用错", "偶然计算失误"])
Evidence(id="answer:1", verdict="correct", judged_by="program_match",
         reference_assessment=..., probe_id=..., assisted=False)
admit_diagnosis(previous, proposal, evidence, probes) -> (accepted_update, reason)
build_turn_context(current_input, active_hypotheses, evidence, conversation, budget)
```

Probe 的 discriminates 必须有教研/独立评阅依据；“模型写了这个字段”不构成证据。第一阶段先做已有题库资源的映射和结构不变量，不要求把所有自由表达都程序化。

1. 固化现状轨迹与验收 oracle；本报告已提供基线。先修 F1 参考范围与 F2 机械矛盾，合法教学及 SSE 不变。
2. 统一诊断更新入口，记录 proposal/admission/rejection；没有足够证据只维持 suspected。加 hypothesis_id、旧 new 记录保守迁移；更新 checkpoint 版本策略，不能直接让所有旧任务不可恢复。
3. 调整上下文选择与来源表达，使用原会话固定输入做对照，不同时更换模型或提示其他部分。
4. 明确历史/当前/修复结果含义；协议只作可兼容扩展，客户端未知时默认未证明修复。
5. 用小规模盲评验证有用后才扩大范围。只有局部准入仍无法保持单一事实来源时，再抽出纯诊断状态组件。

回退：保留旧字段读取和旧轨迹、备份检查点并做双向版本验收；新语义不要在回退时被旧解释器误当作更强结论。若并行比较两版诊断，只允许一版作为有效写入，另一版只写隔离审查轨迹。停止、已暴露帮助、累计预算等不可撤回事实不能随功能回退丢掉。

## 实验、复现与独立验收

原始材料均为源码和合成输入，不读取 `.env`、现有学生数据库或实际题库会话。每个 evidence JSON 包含：原题、合成入口、实际模型上下文、捕获的原始 ScriptedModel 文本、SSE、最后检查点；涉及合成改题还保留具体 plan。固定模型不具备教学能力，它用来证明输入某种合法但错误的提议时系统会如何行动。

| 实验 | 可被推翻的假设 | 观察结果 |
|---|---|---|
| 01 | 同一证据同时支持/反驳会被拒绝 | 否；被确认并进入结果 |
| 02 | repaired 必须由目标误解相关作答支持 | 否；无关 2+3 正确即可 |
| 03 | 不同库外假设有独立身份 | 否；都归到 new |
| 04 | 最终反馈会触发诊断复核，结果区分当前/历史 | 否；旧 confirmed 直接保留 |
| 05 | 模型逐条知道判分来源 | 否；三种 source 渲染相同 |
| 06 | active 诊断的引用在上下文可读 | 否；仍在状态的引用可被最近 12 条截掉 |
| 07 | 已核验原题不会带着错误小问产生确定判分 | 否；参考 6 使正确的 5 被判错 |

从仓库执行：

```bash
cd /Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway
PYTHONPATH=src:. .venv/bin/python -m pytest -c pyproject.toml ../../docs/reviews/2026-10-30-tutor-agent-diagnosis/audit.py -q
PYTHONPATH=src:. .venv/bin/python -m pytest tests/harness/test_runner.py tests/harness/test_runtime.py tests/api/test_tutor_integrity.py tests/api/test_tutor_agent.py -q
```

当前输出：定向探针 `7 passed in 3.81s`，相关回归 `108 passed in 27.74s`，两个进程均正常 exit 0。[原始探针日志](evidence/probes.log)、[回归日志](evidence/regression.log)。探针是当前行为断言；将来修复后应把对应断言改成拒绝/保守接纳的目标行为，不能要求坏行为测试继续通过。

其他工程师验收：独立重跑这两个命令；核对原始 JSON 与 SQLite 结果、`eventId` 重放不重新诊断、取消后帮助不消失、非法诊断不进下一轮；参照代码哈希确认审的是同一工作区。生产实现行为保持以有效正例的 SSE、判分、帮助与任务恢复为准，不能只核对消息文字。

教研验收：不看 Agent 的 reason，先独立解原题及每个检查点；对同一个最终错答给出至少两种合理学生思路，明确哪些证据能区分；盲评系统提出的问题、接纳的证据与诊断结论。再将现状和最小调整用相同题目/学生轨迹作配对对照，控制模型版本、提示版本、输入、缓存和预算；逐例统计误确认、误修复、相关反证被忽略、无法确认和重复追问，公布分歧及原始评分理由。改进目标与可接受误报率应在看结果前定好。

四层证明不能互相代替：

- **工程交付**：本轮相关回归支持 Harness 的权限、预算、幂等、取消和原子提交工作；范围限这些测试路径。
- **数学与诊断正确性**：独立算术 oracle 已证明 07 的判分错误；01–03 证明准入/身份缺口。复杂概念诊断尚需教研原始评分，不能由模型自评分证明。
- **教学策略效果**：尚未验证；要看问题是否消除歧义、下一步是否适合该学生，而非输出格式通过。
- **长期学习**：未知；需要新的无帮助迁移题与延迟测量。原题 solved、一次变式正确及 108 项回归都不能替代长期效果证据。

本次可确定的是机制允许哪些失败及执行保障有哪些；不能确定真实模型发生频率、学生实际收益或重构后的教学提升。建议先做上述最小职责调整，再用预先确定的教研标准判断是否值得继续。
