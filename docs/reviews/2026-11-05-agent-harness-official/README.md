# Agent / Harness / Loop：对照 Anthropic 官方做法的审查

日期：2026-11-05。基线：`dev` 的 48b188b（网关代码没有未提交改动；客户端只有错题详情页相关的未提交改动，不在本次范围）。

**只读**：没有改代码、没有跑真实模型、没有重启网关（8787 上在跑的是 pid 19606，11-04 18:34 启动）。新增内容只有本目录：这份报告和 [evidence/](evidence/) 里的只读查询脚本与输出。

**后续（同日）**：用户让我按报告去改，实施记录见 [implementation.md](implementation.md)。正文保留审查时的结论；实施时发现的新证据推翻或修正了几处说法，这些地方都标了「更正（实施时）」。

## 要点

1. **架构方向和官方现在的做法一致，应保留。** 单个 Agent、每回合一次结构化决策、程序守底线、状态存在模型上下文之外、可重放可回滚。官方 2026-04-08 介绍 Managed Agents 时讲的"会话日志放在外面、harness 随时可以重启接着跑"，就是本项目 TaskStore + AgentRunner 的做法；2026-10-22 的文章还建议把子 Agent 折回单循环。**不建议引入 Claude Agent SDK、Managed Agents 或多 Agent**（第 8 节）。
2. **最大的问题不在运行时，而在 10-30 和 11-02 两轮"可信度修复"的副作用。** 这几条规则当时写进了文档，但代价没有用真实会话量过；存档显示代价比预想的大：
   - **新小题被关掉了**：Agent 现出的小题现在只接受"全文是四则运算"的题。11-03 以来现出的小题是 0 个（之前 48 个）；29 次决策调用里有 7 次白白浪费在被这条规则拒掉的提议上，例如"在数轴上，表示 −2 的点到原点隔了几个单位长度？"。
   - **中间步骤没有对错反馈**：备课出的检查点几乎都算"未核验"，学生每答一步看到的是中性的"你的作答与当前参考不同；参考答案尚待核验，先保留你的想法继续核对。"，没有对 / 错的语气，也没有声音。**更正（实施时）**：抽检发现备课中间步骤的答案键确实会错（115 个里 3 个明显错），会话 356e06c7 里正是这条规则避免了学生被大声判错，所以最后只换了说法，没有恢复对错的语气（见 implementation.md）。
   - **诊断不再写回错题本**：只有"教研审定的诊断目标"才能确认诊断，但仓库里没有任何脚本配了审定目标。所以线上 `outcome.diagnosis` 和 `focusSkill` 不会再出现，错题本里的"讲题时发现的误解"和"针对这个误解练一组"实际失效了。模拟服务还会显示，演示和真机不一致。

   这三条正对着用户的原则"规则误拦就收窄规则，别写死流程"，需要用户拍板（建议 R1–R3）。
3. **新发现一个工程缺口**：流式调用的技能（`tutor.decide`、`ask.turn`、`explain.script`）的 token 从来没有记进用量日志（10-15 至今 0 条）。所以每日 token 预算和 `/v1/admin/usage` 都漏算了最频繁的那类调用（建议 R4）。
4. **效果**：真实使用中（开发者 iPad，10-25～11-04，170 次决策），决策就绪 P50 4.8 秒、P90 10.1 秒；第一句讲解 P50 5.5 秒、P90 10.5 秒，比 10-17 的评测慢。7.6% 的决策被打断（学生停止、发新输入或断线），2.9% 因服务商失败走了降级。教学质量没有人工标注的数据，**11-02 之后一次真实模型评测都没跑过**。
5. **评测是和官方差距最大的地方**：带练评测只有 8 个固定脚本场景，每个只跑一次，场景不来自真实失败；11-02 改变行为的规则没有过真实模型评测就合入了。建议用存档里的真实失败建一个回归集，以后每次改提示词或规则先过这个集（R6）。这正是官方 2026-04-23 事故复盘的核心教训。

## 1. 范围、方法、与已有评审的关系

- **代码**：网关 `harness/`、`tutor/`、`ask/`、`education/`、`protocol/`；客户端 `features/tutor/`、`features/ask/`。**文档**：`docs/tech` 的 agent-harness、learning-agent-runtime、ai-gateway、ai-protocol、explain-agent、ask-agent、ai-evals。**已有评审**：`docs/reviews/` 下的五份。
- **证据**（都只读）：
  - `data/harness.sqlite3`，用 `file:…?mode=ro` 打开：78 个讲题任务、20 个答疑任务，都是 10-22 以后的。更早的在 `harness.before-2026-10-22.sqlite3`，这次没用。
  - 用量日志 `data/usage/*.jsonl`。
  - 网关日志里的追踪记录：`~/Library/Logs/AIClass/gateway.log`（10-25～10-31）和 11-04 的两份。

  这些会话都是**开发者在 iPad 上的测试**，不是学生；11-03、11-04 的几个会话明显是在故意答错、测"卡住了"的路径。所以比例只能看方向，规则本身的效果是确定性的（第 5 节逐条说明）。**更正（实施时）**：523f190e、1f595654 确实是故意答错；356e06c7 不是，那一题备课把"十位上的数字 a 表示的实际数值是多少"的答案键写成了"看 a 具体是几"，学生三次选了正确的 10a 都被判错，Agent 还据此怀疑他混淆了数字和数位。
- **已有结论不重复**。下面这些已经验证过，本报告不再复核，只在它们的产品后果上补充证据，冲突的地方单列在第 6 节：运行时的重放、回滚、取消、预算和强杀后恢复（[2026-10-30](../2026-10-30-agent-harness-loop/README.md) 的 R1–R3，[2026-11-02 独立验证](../2026-11-02-agent-harness-independent-validation/README.md)）；帮助暴露、答案资格、诊断准入 v3 的工程语义（[10-30 实施](../2026-10-30-agent-harness-loop/implementation.md)，[11-02 修复](../2026-11-02-agent-harness-fixes/README.md)，[11-02 诊断实施](../2026-11-02-tutor-diagnosis-implementation/README.md)）。
- **官方资料**：直接抓取 anthropic.com/engineering、claude.com 和 code.claude.com 的页面，日期取页面上标的发布日期。文档页本身不标更新日期，记为抓取日 2026-11-05。

## 2. Anthropic 官方现在怎么做

| 主题 | 官方做法（转述） | 来源（发布日期） |
|---|---|---|
| Agent 和 harness 是什么 | Agent 就是模型在循环里用工具，每一步从环境拿到真实结果再决定下一步。Claude Code 的循环是"收集上下文 → 行动 → 核对结果"；harness 指模型外面那一层：给它工具、管理它看到的上下文 | [How Claude Code works](https://code.claude.com/docs/en/how-claude-code-works)（文档，2026-11-05 抓取）；[Agent SDK：How the agent loop works](https://code.claude.com/docs/en/agent-sdk/agent-loop)（同上）；[Effective context engineering](https://www.anthropic.com/research/effective-context-engineering-for-ai-agents)（2025-09-29） |
| 先简单，需要时再加复杂度 | 区分工作流和 Agent；框架会把提示和响应藏起来，建议先直接用 API | [Building effective agents](https://www.anthropic.com/research/building-effective-agents)（2024-12-19；页首新加了说明：文中工具部分已过时，现行做法看 Managed Agents） |
| harness 的每个部件都是一条假设 | 每个部件都在假设"模型自己做不到某件事"，模型一升级就可能过时。做法是一次拆掉一个部件、看它是否承重；读模型在真实问题上的执行记录来调 | [Harness design for long-running application development](https://www.anthropic.com/research/harness-design-long-running-apps)（2026-03-24）；[Scaling Managed Agents](https://www.anthropic.com/research/managed-agents)（2026-04-08） |
| 单 Agent 优先 | 多家企业部署的对比里，"单 Agent + 按需加载的技能和工具"常常比"路由 + 子 Agent"效果更好，也更便宜、更快。硬限制（校验、审批）放进工具；解析流、拼请求这类机械的事交给代码。要警惕"每个团队往系统提示词里加一句"，最后规则互相打架 | [When to fold subagents into your main agent loop](https://claude.com/resources/articles/building-agents-when-to-fold-subagents-into-your-main-agent-loop)（2026-10-22） |
| 状态和恢复 | 会话是放在上下文窗口之外的只追加事件日志；harness 不存状态，挂了就从最后一个事件接着跑。出错时从出错的地方恢复，而不是从头再来；全量记录生产执行过程，但不读对话内容。首字等待是用户最能感觉到的延迟 | [Scaling Managed Agents](https://www.anthropic.com/research/managed-agents)（2026-04-08）；[How we built our multi-agent research system](https://www.anthropic.com/research/multi-agent-research-system)（2025-06-13） |
| 上下文 | 只放最少、信息量最高的 token。提示词的"高度"要合适：不要写成脆弱的 if-else，也不要空泛。先用最小的提示试，再按失败补；与其罗列边界规则，不如给几个典型示例 | [Effective context engineering](https://www.anthropic.com/research/effective-context-engineering-for-ai-agents)（2025-09-29） |
| 工具 | 工具要少而清楚，返回有用的信息；错误信息要能引导模型改对；JSON Schema 表达不了用法的地方给调用示例 | [Writing effective tools for agents](https://www.anthropic.com/research/writing-tools-for-agents)（2025-09-11）；[Introducing advanced tool use](https://www.anthropic.com/research/advanced-tool-use)（2025-11-24） |
| 守卫 | 先用便宜的确定性规则放行明显没问题的，剩下的才交给分类器。要在真实流量上同时量误拦和漏拦：两段式分类器把误拦从 8.5% 降到 0.4%，对真实越权操作的漏拦是 17%。判断动作的实际效果，不看字面 | [How we built Claude Code auto mode](https://www.anthropic.com/research/claude-code-auto-mode)（2026-03-25） |
| 核对结果 | 最好的反馈是明确的规则，外加说清哪一条没过。让单独的评估者打分比让生成者自评可靠，但只有任务处在模型能力边缘时才值这个成本。单个上下文里常见三种失败：没做完就收工、偏爱自己的结果、偏离原始目标 | [Building agents with the Claude Agent SDK](https://claude.com/blog/building-agents-with-the-claude-agent-sdk)（2025-09-29）；[Harness design](https://www.anthropic.com/research/harness-design-long-running-apps)（2026-03-24）；[Dynamic workflows](https://claude.com/blog/a-harness-for-every-task-dynamic-workflows-in-claude-code)（2026-06-02） |
| 评测 | 区分任务、试验、评分器、执行记录、最终结果。评分器分代码、模型、人工三种；能力评测和回归评测分开；要算 pass^k（连续 k 次都成功的概率）；从真实失败里挑 20～50 个任务起步；任务要没有歧义、带参考解；"该做"和"不该做"两类样本都要有；每次试验在干净的环境里跑；评结果，不评路径；模型评分要先和人工评分对齐；一定要读执行记录；对话型 Agent 要用另一个模型扮演用户 | [Demystifying evals for AI agents](https://www.anthropic.com/research/demystifying-evals-for-ai-agents)（2026-01-09）；[Quantifying infrastructure noise](https://www.anthropic.com/research/infrastructure-noise)（2026-02-05：光是基础设施配置不同就能差 6 个百分点） |
| 改提示词要有把关 | 三处 harness 改动让 Claude Code 变笨了：为降延迟把推理强度从 high 调到 medium；清掉旧思考的缓存优化有 bug；系统提示里加了"工具调用之间不超过 25 字"的长度限制（在更大的评测集上掉了 3%）。之后每改一次系统提示，都按模型跑一遍大评测、逐行删减做对照、灰度上线 | [An update on recent Claude Code quality reports](https://www.anthropic.com/research/april-23-postmortem)（2026-04-23） |
| 已被取代的做法 | think 工具（2025-03-20 发布；2025-12-15 起改推荐扩展思考）；Claude Code best practices 博客（2025-04-18 发布；2026-01-26 起迁到[文档](https://code.claude.com/docs/en/best-practices)）；长任务 harness 里的"上下文重置"（2025-11-26 提出，2026-03-24 说新模型已经不需要）。本报告都不再拿它们当依据 | 各页面页首的更新说明 |

**Agent SDK 本身**（[overview](https://code.claude.com/docs/en/agent-sdk/overview)、[agent loop](https://code.claude.com/docs/en/agent-sdk/agent-loop)、[hosting](https://code.claude.com/docs/en/agent-sdk/hosting)、[structured outputs](https://code.claude.com/docs/en/agent-sdk/structured-outputs)、[configuration](https://code.claude.com/docs/en/agent-sdk/configuration)，2026-11-05 抓取）：
- 它是"把 Claude Code 当成库来用"：每个会话起一个 `claude` 命令行子进程，进程拥有自己的 shell、工作目录和本地盘上的会话记录。
- 循环由模型驱动，模型一直调工具，直到某一次回答里不再调用工具为止；可以用 `max_turns`、`max_budget_usd` 限制轮数和花费。
- 提供 hooks：工具运行前可以拦截或改写，结束时可以校验结果。还有权限模式、会话恢复和分叉、自动压缩上下文、子 Agent。
- 结构化输出是靠一个内置的 `StructuredOutput` 工具，在结束时校验，不合格就让模型重试。
- 官方给的起步资源是每个 Agent 1 GiB 内存、1 个 CPU。
- 模型配置写的是 Claude 型号；可以用 `ANTHROPIC_BASE_URL` 让请求先经过一个网关或代理。

## 3. 本项目现状

### 3.1 单个 Agent 是什么

| 部分 | 讲题 Agent（`tutor` v2） | 答疑 Agent（`ask` v1） |
|---|---|---|
| 定义 | [`TUTOR_AGENT`](../../../services/ai-gateway/src/aigateway/tutor/agent.py)：5 个技能（`tutor.decide` / `tutor.hint` / `tutor.wrapup` / `tutor.judge` / `explain.script`）；预算用默认值，每任务 128 次模型调用、256 次工具调用、262,144 个预留输出 token；单次运行最长 180 秒 | 只有 `ask.turn`；48 次调用；90 秒 |
| 技能 | 档位 + 指令 + 业务政策 + 消息组织 + 输出结构（JSON Schema 连同字段说明放进系统指令，字段顺序就是模型写的顺序） | 同左 |
| 状态（一个 JSON 检查点） | 题目和学情快照、备课的教研分析、账本（每个检查点的尝试 / 提示 / 是否通过、连续答错、询问次数、变式、进度）、帮助暴露记录、证据（最近 24 条）、诊断和准入记录、决策记录（32 条）、提示和收尾记录、对话（12 条）、板书的拍、调用计数 | 焦点、诊断、小题、对话、轮数、降级次数 |
| 会话外的共享部分 | 备课（`tutor.plan` + 第二意见 `problem.solve`）由 PlanService 按题缓存，所有学生共用，不计入单个任务的预算 | 无 |

### 3.2 一回合怎么走

```mermaid
flowchart TD
  IN[学生输入 + eventId] --> LOCK[TaskManager：任务锁、停止标志]
  LOCK --> BEGIN{AgentRunner：这个 eventId 提交过？}
  BEGIN -->|是| REPLAY[重放当时的事件，不调模型]
  BEGIN -->|否| RESTORE[按最后提交的检查点恢复]
  RESTORE --> ROUTE{输入是什么}
  ROUTE -->|要提示、跳过、我做出来了、看板书| CMD[按规则办：账本定能不能给；提示可现写；板书一次生成]
  ROUTE -->|选项、数字、式子| JUDGE[程序判对错，立刻发反馈块]
  ROUTE -->|打字| CHECK[话里有原题答案就并行调 tutor.judge 核对；判对还要程序在话里看到核验值]
  CHECK -->|核对出结果| JUDGE
  CHECK -->|核对不了| READ[交给 Agent 读]
  JUDGE -->|原题最终核对全对| SOLVED[收尾 tutor.wrapup、方法卡、变式]
  JUDGE --> FORCE{连续答错到 5 次？}
  READ --> FORCE
  FORCE -->|是| CHECKIN[程序直接摆出三选一询问]
  FORCE -->|否| DECIDE[tutor.decide 流式决策]
  DECIDE --> ADMIT{字段一到就判底线}
  ADMIT -->|通过| SPEAK[turn_started，讲解逐句过守卫，再摆出下一问]
  ADMIT -->|没过且学生还没看到，12 秒内| RETRY[带着原因再决定一次]
  RETRY --> ADMIT
  ADMIT -->|还不行、超时、模型不可用、预算用尽| FALLBACK[降级路线：固定的下一问]
  SPEAK --> DONE[诊断准入、记决策、turn_completed]
  FALLBACK --> DONE
  CHECKIN --> DONE
  SOLVED --> DONE
  CMD --> DONE
  DONE --> VERIFY{提交前核对：阶段、等待、提示、进度、结果和账本一致？}
  VERIFY -->|是| COMMIT[检查点、可重放事件、任务状态同一事务提交]
  VERIFY -->|否| ROLLBACK[回滚，只保留已送达的帮助和用过的编号]
```

决策的字段顺序是 `read → diagnosis → move → resource_id / question → message → reason`（[turn.py](../../../services/ai-gateway/src/aigateway/tutor/turn.py) 的 `TurnDecision`）。程序边收边做：

- 读到 `read`：程序判不了的那段话，Agent 的判定记进账本，发反馈块。
- 读到 `diagnosis`：先暂存，这一轮结束时再走准入。
- 读到 `move` 和下一问：做底线检查（检查点存在且没答对过；如果是新小题，还要检查额度、结构、能判、答案不是原题答案、文字里不写出原题答案、**全文是四则运算**），通过就算决策就绪。
- `message`：按句子过守卫后推给学生，说完立刻摆出下一问。
- `reason`：最多再等 1.5 秒，读不完也不影响这一轮。

**每回合调几次模型**：

| 这一回合 | 模型调用 | 说明 |
|---|---|---|
| 开场 | 1（`tutor.decide`），外加等备课 | 备课是共享任务，`tutor.plan` 和 `problem.solve` 并行，真实使用中 P50 约 24 秒；预热过或缓存命中时，开场约 3 秒 |
| 在答题区作答（选项、数字、式子） | 1 | 程序先判，反馈块马上到，然后才调 decide |
| 打字，话里有原题答案 | 并行 k 个 `tutor.judge` + 0～1 次 decide | 判对就直接收尾，不再调 decide |
| 打字，程序判不了 | 1 | decide 的 `read` 字段负责读 |
| 提议没过底线 | 再加 1 | 12 秒内重新决定一次 |
| 要提示 | 0～1（`tutor.hint`） | 账本先定能不能给；第 4 级不现写 |
| 解出原题 | 1（`tutor.wrapup`，串行，约 4.5 秒） | 不再调 decide |
| 看板书 | 1（`explain.script`），重放时为 0 | |
| 连续答错到兜底线 | 0 | 程序直接摆出询问 |

常见情况是一回合 1 次模型调用，最多大约 3 次。没有"模型调工具 → 再调模型"的内层循环：只有 `problem.solve` 挂了计算工具。

### 3.3 什么时候停，出错和取消怎么恢复

| 层次 | 什么时候停 |
|---|---|
| 一次决策调用 | 决策就绪前最多等 20 秒；就绪后讲解两段之间最多隔 10 秒；问题摆出后最多再等 1.5 秒读 `reason`。首字 8 秒还没来就换备用模型 |
| 一回合 | 发出 `turn_completed` 并提交了才算生效；停止、出错、超过 180 秒或核对不过，都不提交 |
| 一个会话 | 原题解出且变式做完或跳过；卡住时选了"今天先到这里"；备课失败时如实结束。**决策用满 32 次、新小题用满 8 个都不会结束会话**，只是之后都走降级路线 |
| 预算 | 用尽时只拒绝这一次调用，由 Agent 降级（不是整轮失败）；超期和调用没授权的技能才是整轮致命错误 |
| 答疑 | 到 20 轮、6 道小题、连续两轮降级或预算用尽时收住 |

| 出了什么事 | 怎么恢复 |
|---|---|
| 学生点停止、发了新输入、断线 | Runner 直接取消正在等的模型调用，检查点回到这一轮开始前；已经准备交付的帮助和用过的编号保留（`Reserve`）；同一输入重试会重新执行 |
| 网关进程挂了 | 重启后按最后提交的检查点接管，不重新备课、不重判（10-30 用真实的强杀验证过） |
| 已提交的输入又来一次 | 原样重放当时的事件，不调模型 |
| 模型失败、超时、输出不合格 | 决策就绪前出问题：走降级路线，学生不会看到半句话；就绪后出问题：用已经说完的句子收尾，再摆出这一问 |
| 提交前核对不过 | 不提交，回滚；客户端显示这一轮被打断，可以重试 |

### 3.4 Harness 管什么、不管什么

| Harness 管（通用运行时） | Harness 不管（留在领域里） |
|---|---|
| 技能白名单、按任务累计的预算、单次运行期限（`execution.py`） | 题目、教学阶段、内容块（TutorBlock） |
| 模型路由：档位、备用模型、首字超时、熔断、用量计量（`models/router.py`） | 判对错（`answers.py`，和客户端 `answer_matcher.dart` 一致） |
| 结构化输出：Schema 进提示、校验、不合格修一次、容忍常见的 JSON 小错（`runtime.py` 的 `run`） | 提示解锁、帮助记账、独立性、证据资格（`ledger.py`、`hint_policy.py`、`reply.py`） |
| 边生成边读：字段写完就交出，文字字段逐段交出，数组逐项交出（`stream_object`、`objects.py`） | 诊断准入（`diagnosis.py`）、答案资格（`assessment.py`）、提交前核对（`TutorAgent.verify_transition`） |
| 输出守卫的接口和按句过滤器（`guards.py`）；具体守什么在 `education/` | 防泄露、内容审核、"不写问句"等守卫的具体内容（`education/guards.py`） |
| AgentRunner：重放、回滚、取消、期限、提交前调领域核对 | 降级路线、卡住时的询问、收尾、板书 |
| TaskStore / TaskManager：检查点、幂等、锁、保留期、清除、重启接管 | — |

harness 不导入 `tutor`、`ask`、`education`、`protocol`，有测试守着。这和 Managed Agents 的"大脑 / 手 / 会话"三者分开是同一个思路。区别在于：本项目的"会话"存的是检查点快照加可重放事件，不是只追加的完整事件日志。

### 3.5 哪些是程序判定，哪些是模型判断

| 程序判定（确定性） | 模型判断 |
|---|---|
| 选项、数字、式子判对错；打字写的原题答案由 `tutor.judge` 判，判"对"还要程序在话里看到核验值 | 学生一段话是不是在作答、对不对（只限非最终核对的检查点） |
| 只有原题最终核对全部答对才算解出；进度、结果、证据资格 | 下一步做什么（6 种 move）、用哪个检查点、出什么新小题 |
| 提示能不能给、给第几级；帮助记账；独立性 | 讲解说什么；提示怎么写（`tutor.hint`）；收尾怎么说、变式做不做（`tutor.wrapup`）；板书怎么拆拍 |
| 新小题的底线：结构、能判、答案不是原题答案、文字不写出原题答案、额度；**现在还要求全文是四则运算** | 诊断假设：没有审定目标时只能写"疑似" |
| 讲解逐句检查：内容审核、不写问句、不含还没作答的答案 | 连续答错 3 次起，什么时候停下来问、怎么说 |
| 连续答错 ≥ 5 次且距上次询问又错 ≥ 5 次时强制询问；Agent 自己选询问也要有依据 | — |
| 提交前核对阶段、等待、提示、进度、结果是否和账本一致 | — |

### 3.6 上下文

- **每一轮都从检查点重建**，不把对话历史一直往后累积，所以从来不需要压缩上下文。这和官方"会话放在上下文之外、每次按需取"的思路一致。
- **`tutor.decide` 的系统指令约 8.3k 字符**：指令 2.2k、三段政策（`LEARNING_RULES` / `ANSWER_MODE_RULES` / `QUESTION_RULES`）1.1k、输出结构的 JSON Schema 4.9k。**Schema 占了 59%**，主要是新小题的 `PlannedStep` 和诊断结构。答疑的 `ask.turn` 是 3.2k 指令加 6.8k Schema。
- **用户消息**里依次是：题目、图中事实；内部答案和它的核验资格；方法、误解库；所有检查点（带状态和参考资格）；作答记录（当前这条、诊断引用到的、最近 12 条，最多 24 条）；诊断（含反证的时间顺序）；已经引用不到的证据；最近 3 条诊断准入反馈；"帮助与卡点"一行；学情快照；最近 6 条对话；本轮发生了什么、已经显示了什么、要不要读学生的话、当前这一问、新小题还剩几个额度。学生写的内容都用 `student_content()` 包起来。
- **提示里写了程序在做的事**：诊断准入的内部细节，比如"历史反证不会因省略或改成 suspected 而清除""重验须晚于 reconsider_after_turn"，同时写在了指令第 8 条和 `diagnosis` 字段的说明里。这些都由程序执行，模型并不需要知道这些机制；正是官方说的"把脆弱的 if-else 写进提示"那一类。

### 3.7 工具

只有 `problem.solve` 挂了 `calc` / `solve`（SymPy）。`tutor.plan` 从 10-18 起不挂工具（为了快）。`tutor.decide`、`hint`、`wrapup`、`judge`、`ask.turn`、`explain.script` 都不挂工具。

所以 Agent 能做的动作就是输出结构里的那几样：`move` 枚举、`resource_id`、新小题（`PlannedStep`）、`check_in`。官方的工具设计建议在这里体现为两件事：字段说明当规则用；被拒时用一句话告诉模型原因（`Fallback.retry`）。项目两样都做了。但第 5 节的 N1 和 N4 说明了一点：如果规则本身不自然，或者模型缺少满足规则所需的状态，原因写得再清楚，模型也会一再违反。

### 3.8 流式事件和界面

```mermaid
sequenceDiagram
  participant C as 客户端
  participant G as 网关 TutorAgent
  participant M as GLM（tutor.decide）
  C->>G: POST turns（input + eventId）
  G-->>C: turn_started
  G-->>C: block_completed（feedback，带对或错的语气）
  G-->>C: status（activity：tutor.decide 运行中）
  G->>M: 流式请求
  M-->>G: read、diagnosis、move、resource_id……
  Note over G: 底线检查通过，决策就绪
  M-->>G: message 片段
  G-->>C: block_started（text），block_delta（逐句，过守卫后）
  G-->>C: block_completed（text 全文、question）
  M-->>G: reason（最多再等 1.5 秒）
  Note over G: 诊断准入、核对、原子提交
  G-->>C: turn_completed（phase、awaiting、hint、progress、outcome?）
```

- **事件折叠**：`TurnAssembler` 是纯函数，讲题和答疑共用。`awaiting` 和 `hint` 只在 `turn_completed` 时更新，被打断的一轮不生效，所以问题和选项要等这一轮完成才能作答。
- **渲染**：`TutorBlockView` 按块的类型分发（text、math、steps、question、hint、feedback、function_plot、interactive、summary、variant、next_step；beat 在对话里只是占位）。刚到的文字逐字显现。
- **声音**：只有 feedback 块的 positive / corrective 语气会触发对 / 错的声音，neutral 不响（[tutor_reactions.dart:44](../../../apps/pad/lib/features/tutor/presentation/tutor_reactions.dart)）。这就是 N2 的直接后果。
- **思考行**：`status` 事件里的 activity（技能 + 操作 + 状态）决定思考行显示什么，显示的是最近一个在运行的活动；开场的全屏过程页显示整串活动。
- **讲完面板**：`outcome` 一到就显示 `SessionCompleteCard`。`_onCompleted` 把结果写进 LearningService：`evidenceEligible=false` 的只记一次学习活动，不更新掌握度；独立完成的成就还要求 `independenceEligible`。
- **卡住了的询问**：就是一个 question 块加 `awaiting.kind=choice`（retry / explain / stop），客户端不按 key 写特殊界面。
- **板书**：`beat` 块不进对话。`ExplainController` 只收 beat；`ExplainPlayback` 是播放的状态机（每秒 10 个字，一拍说完停 0.4 秒）；`ExplainBoard.reduce` 每次从头重算板面。
- **模拟服务和远程网关**：`MockTutorEngine` / `MockAskRepository` 发的是同一套事件，界面走同一条路径，这一点成立。**但行为不一样**：模拟讲题用的是示例题脚本，中间步骤答错时给纠正语气的"还差一点"，结束时按错答命中次数给出 `diagnosis`（[mock_tutor_engine.dart:888](../../../apps/pad/lib/features/tutor/data/mock/mock_tutor_engine.dart)），从来不会出现"尚待核验"。所以 N2 和 N3 在演示和客户端测试里都看不到。

## 4. 效果证据

### 4.1 工程验证（已有，不重复）

网关 1,500 项测试全部通过，其中 Harness 332 项（11-02）；客户端 2,453 项通过（10-30）；独立探针、强杀恢复、取消后的预算等都通过（见第 1 节列的评审）。这些证明的是"规则被执行了"，不证明教学效果。

### 4.2 真实模型评测（都在 11-02 之前）

| 评测 | 规模 | 结果 | 来源 |
|---|---|---|---|
| 带练（10-17，重构后） | 8 个自编场景，学生输入是固定脚本，跑了 5 轮 | 系统检查通过 5/8 → 7/8 → 5/8 → 4/4（第 5 轮只跑 4 个场景）。互动轮首段内容 P50 3.5～4.6 秒、P90 6.6～8.6 秒；冷备课开场 33～39 秒，复用备课 2.7～4.4 秒；提议被拒后重新决定的那一轮 14～20 秒。人工看：每轮 8 个会话里有 7 个给出了说得通的诊断 | [ai-evals.md 第 9 节](../../tech/ai-evals.md) |
| 答疑（10-18） | 20 个场景 × 2 次，用模拟学生 | 自动指标全部过门槛；60 道小题里 1 道答案键是错的（1.7%），没过"0 数学错误"的门槛；模型写的讲解首句 P50 6.0 秒、P90 8.8 秒 | [ai-evals.md 第 10 节](../../tech/ai-evals.md) |
| 板书讲解 | 无 | 没跑过真实模型抽样（要用户同意） | [explain-agent.md 第 8 节](../../tech/explain-agent.md) |

**11-02 之后没有任何真实模型评测**，而那次改动恰恰改变了 Agent 能做什么（第 5 节）。

### 4.3 真实使用中的耗时（开发者 iPad，网关追踪，10-25～11-04）

| 指标 | 数值 |
|---|---|
| 决策就绪 | P50 4.8 秒 / P90 10.1 秒（n=138） |
| 第一句讲解 | P50 5.5 秒 / P90 10.5 秒（n=120；就绪的 138 轮里有 18 轮模型没写讲解） |
| 下一问摆出 | P50 5.2 秒 / P90 11.0 秒（n=137） |
| 整个决策调用 | P50 6.0 秒 / P90 12.0 秒（n=170） |
| 被打断（学生停止、发新输入或断线） | 13 / 170（7.6%） |
| 所有模型都失败、走降级 | 5 / 170（2.9%） |
| 备课 `tutor.plan` | P50 23.8 秒 / P90 44.6 秒（n=39；3 次输出不合格要重写） |
| 第二意见 `problem.solve` | P50 16.9 秒 / P90 39.1 秒（n=38；10 次输出不合格要重写） |
| 收尾 `tutor.wrapup` / 现写提示 `tutor.hint` | P50 4.5 秒 / 3.8 秒（n=5 / 4） |
| 答疑 `ask.turn` | 就绪 P50 6.0 秒，首句 P50 8.3 秒（n=8） |
| 板书 `explain.script` | 整块约 11 秒（n=6）；**第一拍没有计时**，explain-agent 定的门槛"第一拍 P50 ≤ 5 秒"量不了 |

时间从决策调用开始算；程序判出的反馈块在这之前就到了。和 10-17 评测的口径不完全一样，只看量级：真实使用比评测慢。170 条决策追踪里有 152 条的结果是 `closed`（读完需要的字段后提前关掉了流），**模型首字时间和 token 一条都没有**（原因见 N5）。数据在 [evidence/trace-latency.txt](evidence/trace-latency.txt)。

### 4.4 存档里的决策去向，11-02 前后对比

| | 10-22～10-30 | 11-03～11-04（11-02 的规则上线后） |
|---|---|---|
| 讲题任务 | 69 | 9 |
| 决策调用 | 129 | 29 |
| 被采用的 Agent 决策 | 118（91%） | 19（66%） |
| 被拒后重新决定 | 7 | 5（3 次"新小题不是四则运算"，2 次"询问没有依据"） |
| 走降级路线 | 4 | 5（4 次"新小题不是四则运算"，1 次服务商失败） |
| Agent 现出的新小题 | 48 | **0** |
| 有已确认或已纠正诊断的会话 | 12 | **0** |

11-03、11-04 的会话大多在测"卡住了"的路径，学生一直答错，本来就更容易让 Agent 出新小题，所以前后不能直接比比例。但规则本身是确定的：不是四则运算的新小题一律拒掉，不配审定目标就一律不能确认。数据在 [evidence/archive-tutor-summary.txt](evidence/archive-tutor-summary.txt) 和 [evidence/archive-recent-sessions.txt](evidence/archive-recent-sessions.txt)。

### 4.5 失败模式和现状

| 失败模式 | 证据 | 现状 |
|---|---|---|
| 卡住时 Agent 越退越简单，没有出口 | 10-29 的会话 1be909ec 连续答错 9 次 | 已加 `check_in` 和兜底。存档里 7 次询问都是 Agent 在连续答错 3 次及以上时自己选的，没有一次要程序兜底，按设计工作。但新小题被关之后，"再试试"以后 Agent 只能重问同一个检查点（523f190e 的 p1 被问了 4 次） |
| 同类题讲解改口、结论和答案对不上 | 10-29：64 条里 3 条改口，4 条结论对不上 | 生成侧加了规则，`solution_check` 发现问题就重写一次；之后没用真实模型量过发生率 |
| 守卫误拦 | 10-16：11 次降级里 7 次是数字守卫误拦 | 10-17 收窄后基本消失；11-02 起改成新小题规则把所有非四则运算的提议都拒掉（N1） |
| 服务商不稳 | 170 次决策里 5 次所有模型失败 | 走降级，学生看到的仍是完整的一轮 |
| 模型写的数学有错 | 答疑小题答案键 1/60 错；带练新小题手工验算 19 个、0 个错（10-16） | 备课的中间步骤从来没被独立核验过，11-02 起明确标成"未核验" |
| 回复中途被打断 | 13 / 170 | 按设计回滚，已送达的帮助保留 |

## 5. 新发现（已有评审没有覆盖到的部分）

### N1：新小题只认四则运算，Agent 最主要的随机应变能力被关掉了

- **规则**：`_new_resource` 要求 `assess_calculation(question, answer).eligible`（[turn.py:620](../../../services/ai-gateway/src/aigateway/tutor/turn.py)）。底下的 `assess_literal` 用正则要求题目全文就是"（请）（计算 / 求）+ 一个只含数字和 + − × ÷ 括号的式子 + 等于多少"（[assessment.py](../../../services/ai-gateway/src/aigateway/tutor/assessment.py)）。所以带字母的、带绝对值号的、带乘方的、带文字的、选择题，全部不行。指令里也写着"新问题目前仅支持全文为四则运算的小题"（turn.py:165）。
- **存档里被拒的提议**："在数轴上，表示 −2 的点到原点隔了几个单位长度？（填一个数）""当 $a=2$，$b=3$ 时，$3a+b$ 的值是多少？""如果一个两位数的十位数字是 2，那么十位上这个数字本身表示的数值是多少？"。这些都是合理的诊断性小问题，答案也都能由程序判。
- **代价**：每次被拒，模型都已经写完了一整道小题（10-17 实测要 6.5～10.3 秒），然后重新决定，再被拒就走降级。11-03 以来 29 次决策调用里有 7 次就是这样浪费掉的。
- **口径不一致**：备课写的检查点同样没法核验，却允许下发，判了也只是不计入客观证据；答疑 Agent 的小题完全不核验（10-18 评测里 1/60 答案键错）。同一类东西（模型写的小题和答案键）在三个地方用了三种口径。
- **由来**：10-30 评审的 F4 建议是"无法核验的题标为未核验，或者退回已核验的检查点"；实施时选了"退回"。实施记录说"会影响出题灵活性，需要后续真实样本评估"，但之后没有评估。

### N2：中间步骤的反馈变成了中性的"尚待核验"

- **代码**：`_judged` 里只要检查点不是 verified，答对就显示"按当前参考，这一步可以继续；参考答案尚待核验。"，答错就显示"你的作答与当前参考不同；参考答案尚待核验，先保留你的想法继续核对。"，语气都是 neutral（[agent.py:1021-1027](../../../services/ai-gateway/src/aigateway/tutor/agent.py)）。
- **覆盖面**：现场备课出的检查点只有全文是四则运算的才是 verified。11-03 以来的会话里，22 个教学检查点全部是 unverified。
- **学生实际看到的**（会话 523f190e，"−3 的绝对值是"）：题目是"绝对值表示一个数在数轴上对应的点到原点的什么？"，这样一道概念选择题，学生每答错一次都只看到上面那句话，没有错的语气和声音（[evidence/session-523f190e-visible-blocks.txt](evidence/session-523f190e-visible-blocks.txt)）。
- **冲突**：learning-agent-runtime.md 第 1 节把"学生答题得不到明确的对 / 错反馈"列为 10-17 已经解决的问题；现在在现场备课的题里又回来了，而且措辞会让初中生以为系统自己也不确定答案。tutor.md（11-02）写了"反馈明确尚待核验，允许继续带练"，可见这是有意的取舍，但没有在真实会话上看过效果。

### N3：线上的诊断不会再写回错题本

- **规则**：`diagnosis.admit` 要求有审定的诊断目标才接受 confirmed / ruled_out / repaired，否则返回 `reviewed_probe_required`（diagnosis.py:126、149）；`description()` 只认 confirmed / repaired；收尾的 `_focus_options()` 在没有已确认诊断时不给候选（wrapup.py:260）。
- **现状**：`apps/pad/assets/data` 和 `services/ai-gateway/content` 里**没有任何脚本带 `diagnosisTargets`**。所以线上的 `outcome.diagnosis` 恒为空，`focusSkill` 也恒为空。存档里 10-25～10-30 有 12 个会话出现过确认诊断，11-03 以后是 0 个。
- **影响**：错题本"讲题时发现的误解"（mistakes.md）和练习"针对上次的误解"（practice.md 的 focusSkill）在真机上都不会再出现，而模拟服务还会照常显示。11-02 的实施记录写了"仍以疑似诊断支持带练"，但没提这两个功能会因此失效、演示和真机会不一致。
- 守住"没有依据就不叫确认"本身是对的；问题在于产品目标"把诊断写回闭环"（learning-agent-runtime.md 第 1 节第 3 条）现在没有任何一条路能走通。

### N4：规则需要的状态没交给 Agent，于是一再被拒

- Agent 自己选 `check_in` 时，要求"连续答错 ≥ 2"并且"距上次询问又答错 ≥ 2"（stuck.py:48）。但上下文里"帮助与卡点"那一行只给了连续答错、累计答错、帮助次数和询问次数，**没有"距上次询问又答错几次"**（turn.py:322）。指令第 6 条又写着"连续答错 3 次起……选 check_in"。
- 结果：学生选"再试试"之后只要再错一次，Agent 照指令又选 check_in，被拒（`check-in without grounds`，存档里 3 次），白白多一次调用和等待。官方的说法是"给模型明确的规则，并说清哪条没过"；这里规则写在拒绝理由里，判断所需的数字却没给模型。

### N5：流式技能的用量从来没被计量

- **原因**：`FallbackModel.stream` 只有在模型的流正常读完时才调用 `_record` 记用量（router.py:161、176）。OpenAI 兼容接口的 usage 在最后一个片段才到，而 `stream_object` 的调用方读到需要的字段就关掉流（runtime.py:183 记成 `closed`）。
- **证据**：170 条 `tutor.decide` 追踪里 152 条是 `closed`，0 条带 token 或首字时间；10-15 以后所有用量文件里 `tutor.decide`、`ask.turn`、`explain.script` 一条都没有（[evidence/usage-streamed-skill-count.txt](evidence/usage-streamed-skill-count.txt)）。
- **影响**：每日 token 预算（`DAILY_TOKEN_BUDGET`）和 `/v1/admin/usage` 漏掉了每一回合都会发生的那次调用；成本估算偏低；决策的首字时间在线上没法看。每个任务内的预算不受影响，因为调用之前已经按上限预留了。ai-gateway.md 第 9 节说"每次模型调用的 token 记入用量统计"，和实际不符。

### N6：几处小的不一致

- 客户端的活动标签里还有 4 个旧技能名（`tutor.solve`、`tutor.review_question`、`tutor.respond`、`tutor.explain`，见 [tutor_labels.dart:23-32](../../../apps/pad/lib/features/tutor/presentation/tutor_labels.dart)），而现在的 `problem.solve`、`tutor.hint`、`tutor.wrapup`、`explain.script` 没有专门的标签，只显示通用的一句。
- learning-agent-runtime.md 5.5 的"程序守 / Agent 判断"表和 ai-gateway.md 4.3 都没写"新小题只认四则运算"，tutor.md 写了；以代码为准，tutor.md 是对的。
- 板书第一拍没有计时（见 4.3）。

## 6. 和已有评审、文档、用户原则的冲突

1. **10-30 评审 F4 与实施的取舍**：评审给了"标为未核验"和"退回检查点"两条路，实施选了退回，而同类的备课检查点走的是"标为未核验"。两种口径并存；而且实施记录自己说要做真实样本评估，结果没做（N1）。
2. **11-02 的三条规则和 10-17 的产品目标**：learning-agent-runtime.md 第 1 节把"诊断写回闭环"和"答题有明确的对错反馈"列为要解决的问题；11-02 在"没有审定目标、中间步骤没有核验"这个现状下，让这两件事在线上都退了回去（N2、N3）。
3. **用户的原则**："Agent 判断 + 程序只给规则和约束；规则误拦就收窄规则，别加分支"（feedback-agent-decides-rules-only），以及"出了毛病先从生成侧改，不要事后关卡"。四则运算准入恰恰是一道事后关卡：Agent 写完一整道小题才被拒，误拦率在存档里是 100%（所有非四则运算的提议都被拒）。
4. **文档和代码不一致**：ai-gateway.md 第 9 节关于用量计量的说法（N5）；learning-agent-runtime.md 5.5 的表（N6）。
5. **依据的时效**：2026-10-30 评审引用的《Building effective agents》页首现在注明工具部分已过时。它关于原则的部分仍然成立，本报告改用 2026 年的几篇做依据。

## 7. 逐项对照

| 官方做法 | 本项目 | 判断 | 建议 |
|---|---|---|---|
| 先简单，单 Agent 优先 | 单 Agent，每回合一次调用，几个窄技能 | 一致 | 保留 |
| 状态放在上下文外，harness 可以随时重启 | TaskStore 存检查点和可重放事件；10-30 强杀验证过 | 一致（存的是快照，不是只追加的日志） | 保留；可选：追加每回合的原始记录，供 R6 回放 |
| 每一步从环境拿真实结果 | 程序判题、学生作答 | 一致 | 保留 |
| harness 的部件都是假设，要逐个拆掉验证 | 规则大多来自合成反例，没有逐条删减做过对照；11-02 的规则没过真实模型就合入 | **差距大** | R6 |
| 评测要有"该做"和"不该做"两类样本 | 10-30、11-02 的探针主要测"坏的要拦住"，没测"好的还能通过" | 差距 | R6 |
| 守卫：先用确定性规则，再量误拦和漏拦 | 只有确定性守卫，从没量过误拦率；历史上降级的主因就是误拦 | 差距 | R6（离线部分） |
| 规则明确，并说清哪条没过 | 被拒时有一句原因；但规则要用的状态没给模型（N4） | 部分 | R5 |
| 单独的评估者只在能力边缘才值得 | 10-16 为延迟取消了串行审核，数学正确性改靠生成规则 + 程序核验 | 方向一致 | 不恢复串行审核；R1 |
| 上下文少而精，高度合适，用典型示例 | 每轮重建、有上限；但 Schema 占 59%，诊断准入的细节写进了提示，没有完整的输出示例 | 部分 | R7 |
| 动作空间设计清楚 | 输出结构就是动作空间，字段说明当规则用 | 一致 | — |
| 评测：来自真实失败，20～50 个任务，pass^k，模拟用户，读记录 | 带练 8 个固定场景，每个只跑一次，没有模拟学生；答疑 20 × 2，有模拟学生和门槛；11-02 后都没跑过 | **差距大** | R6 |
| 生产执行全量追踪，有指标 | 追踪写在本机日志里；流式技能没有用量和首字时间 | 差距 | R4 |
| 改提示词要把关、灰度 | 改完直接上；只有 `PLAN_VERSION` 管备课缓存 | 差距 | R6 |
| 首字时间最重要；降推理强度要谨慎 | 首句 P50 5.5 秒 / P90 10.5 秒；GLM-5.3-Flash 关不掉思考 | 待评估 | R8 |
| 中途可以打断，打断后能恢复 | 停止、新输入、断线都会回滚，保留已送达的帮助 | 一致 | 保留 |
| 多 Agent 要赚得回协调成本 | 没有多 Agent | 一致 | 不加 |

## 8. 要不要用 Claude Agent SDK

**结论：网关的运行时不用 Agent SDK，也不用 Managed Agents。** 理由：

1. **运行形态不合**。Agent SDK 为每个会话起一个 `claude` 子进程，会话记录写在本地盘上，官方建议每个 Agent 起步 1 GiB 内存、1 个 CPU。本项目每一回合是一次无状态请求加 SQLite 检查点，一个进程同时服务很多会话。
2. **模型不合**。它是为 Claude 设计的：模型配置写的是 Claude 型号，`temperature` 这类参数也不暴露（`tutor.decide` 用的是 0.2）。文档写了可以用 `ANTHROPIC_BASE_URL` 走网关或代理。智谱的文档确实提供了一个给 Claude Code 用的 Anthropic 兼容端点（`open.bigmodel.cn/api/anthropic`，2026-11-05 只确认了文档里有，没有测）。但那是第三方兼容层，Claude Code 的系统提示、工具格式、思考和推理强度参数都是按 Claude 调的，出了问题两边都不兜底。
3. **最关键的能力它给不了**。本项目最依赖的是：结构化决策边生成边读，字段一到就做程序准入，讲解按句过守卫（`stream_object`）。SDK 的结构化输出要等到结束时由内置的 `StructuredOutput` 工具校验并重试，拿不到逐字段校验过的结果；要做到现在这样，得自己解析原始流，等于把已有的这一层重写一遍。
4. **它的强项这里用不上**：文件和命令工具、上下文压缩、子 Agent、长时间自主循环。按回合辅导是一回合一次调用，上下文每轮从检查点重建，从来不接近上限。
5. **官方自己的建议也是这样**：先直接用 API，框架会把提示和响应藏起来（2024-12-19）；最新的文章建议把系统收敛成简单的单循环，机械的事交给代码（2026-10-22）。
6. **Managed Agents** 托管在 Anthropic 的云上，只能用 Claude，面向长任务；学生内容出境和网络延迟都不合适。

**可以借鉴的概念**（借鉴，不换框架）：
- SDK 的 hooks（工具运行前拦截，结束时校验）对应本项目的底线准入和 `verify_transition`，已经有了。
- `max_budget_usd` 是按真实花费计的预算；本项目按预留 token 计，R4 之后可以改成按真实用量。
- Managed Agents 的只追加会话日志：可以把每回合的"输入摘要 + 模型原始输出 + 准入结果"追加存下来，用来做 R6 的回放评测。现在的决策记录只留部分字段，最多 32 条。

**什么时候再考虑**：
- 如果以后某一档换成 Claude，应该在现有的模型路由里加一个 Messages API 的适配器（用官方客户端 SDK），而不是用 Agent SDK。
- 只有离线、耗时长、需要用工具的批处理，比如备课质检、题库答案逐题核对，才适合用 Agent SDK 或 Claude Code 的 dynamic workflows。那属于开发工具，不在学生请求的路径上。

## 9. 建议（按优先级）

建议的执行顺序：R5、R4 是纯工程改动，不用等产品决定，可以先做；R6 的离线部分（不花钱）在动 R1–R3 之前做，用来量改动的效果；R1–R3 需要用户拍板。

### P0：要用户拍板的三件事（都是 10-30 / 11-02 修复的副作用）

**R1：统一"模型写的小题"的信任口径，恢复 Agent 现出小题**
- **做什么**：能机械核验的照旧算 verified（可作客观证据）；其余的允许下发，按 unverified 处理，不计入客观错题和学情、不能支撑确认诊断，和备课检查点一样。去掉指令里"只支持四则运算"那句。答疑的小题之后也按同一口径标记。
- **收益**：恢复 Agent 现出小题（改动后 0 个，之前 48 个）；去掉约四分之一的无效决策调用（7/29），每次省 6～10 秒等待；符合"规则误拦就收窄规则"。
- **代价**：`_new_resource` 少一条拒绝，补上 assessment；同步 tutor.md 和 learning-agent-runtime.md 5.5；改几条测试。
- **风险**：模型写的答案键可能是错的（答疑 1/60；带练手工验算 0/19），学生可能被误判。用 R2 的反馈口径加 R6 的抽检兜底。
- **验收**：存档里 7 个被拒的提议用新底线离线重放能通过；真实模型跑 3 个卡住场景各 3 次（要批准），看新小题占比和答案键错误率。
- **更正（实施时）**：7 个被拒的提议里有 2 个答案键是错的，都出自 356e06c7，Agent 跟着备课里那个错的答案键一起错了。放行之后它们只是未核验的参考：反馈不断言对错，也不计客观证据。

**R2：把"学生听到什么"和"算不算证据"分开**
- **做什么**：中间检查点按判定给对 / 错的语气和备课写好的反馈（有声音），内部照旧记为非客观证据。只有参考答案真的冲突（conflict）时，才用"尚待核验"的说法。
- **收益**：恢复 10-17 已经解决过的"答题有明确对错反馈"；简单的概念题不再出现让初中生困惑的"参考答案尚待核验"。
- **代价**：改 `_judged` 的一个分支和测试；模拟服务本来就是这样，不用改；改写 tutor.md 里对应的那句。
- **风险**：备课中间步骤的答案键从没被独立核验过，答案键错时学生会听到错误的"还差一点"，发生率未知。建议先用 R6 的离线部分抽检存档里的备课中间步骤，再定。
- **更正（实施时）**：抽检做了。115 个中间步骤里 3 个答案键明显错，另有约 5 个有歧义；被拦下的 7 道现场小题里也有 2 道错。所以没有按上面的做法恢复对错语气，只把"参考答案尚待核验"换成"和预想的答案一致 / 不一样"。根治办法是在备课时独立核验中间步骤的答案键，作为后续待定（implementation.md）。

**R3：诊断写回，二选一或组合**
- **做什么**：
  - (a) 让"疑似"诊断在会话结束时以"AI 猜测"的身份进结果（新字段，或者在 `diagnosis` 里标明是疑似），错题本照常带"AI 生成"标识，只用来展示和挑练习，不进掌握度。
  - (b) 先给题库里自带脚本的 3 道示例题配审定目标（需要教研审核），其余题保持现状。
- **收益**：(a) 恢复错题本诊断和"针对这个误解练一组"；(b) 守住"确认就要有教研依据"的口径。
- **代价**：(a) 协议语义变了，网关、远程实现、模拟服务三处同改，再加文档；(b) 教研的工作量。
- **风险**：(a) 把猜测展示给学生，靠"AI 生成"标识和"学生自选的错因优先"缓解；(b) 覆盖面极小。
- **更正（实施时）**：做的是 (a) 的收窄版。结果诊断不取模型的"疑似"，只取学生在原题上（答案已核验）的错答命中误解库最多的那条；未核验小问上的错答不算，因为那里的答案键可能是错的（356e06c7）。协议字段不变，客户端不用改。

### P1：工程改动，不需要产品决定

**R4：修流式技能的用量计量**
- **做什么**：`stream_object` 提前关流时也记一次用量。可以关之前把剩下的流读完拿到 usage（这时通常只剩 `reason` 的几十个 token），也可以按已读的字符估算并标注"估算"。
- **收益**：每日预算、`/v1/admin/usage`、成本估算和首字时间分析覆盖到最频繁的调用。
- **代价**：路由或运行时一处改动，加测试。
- **风险**：读完剩下的流会让连接多开一两秒；估算会有误差。

**R5：把规则需要的状态交给 Agent**
- **做什么**："帮助与卡点"一行加上"距上次询问又答错 N 次"，指令第 6 条写明"N ≥ 2 才能再选 check_in"；新小题额度为 0 时，提示里明确不要写 `question`。
- **收益**：少掉询问被拒造成的无效调用（存档里 3 次），学生少等一轮重新决定。
- **代价**：两三行提示，加测试。
- **风险**：几乎没有。

**R6：用真实失败建回归评测集，以后先评测再改**
- **离线部分（不花钱）**：从存档检查点重建所有被拒、降级、卡住、连续答错 3 次以上的回合输入（存档里有 12 次被拒、9 次降级、7 次询问），对底线和守卫跑一遍，量误拦率。把 R1–R3 写成正反两类样本：该出小题的和不该出的，该确认的和不该确认的。
- **真实模型部分（要用户批准）**：20～30 个任务，每个跑 3 次。看系统检查的 pass^3、新小题占比、无效调用率、首句延迟；教学质量先由人读执行记录，等人工评分攒够了再考虑用模型评分。token 粗算：30 个任务 × 3 次 × 约 6 回合 × 每回合约 6k token ≈ 3.2M token，按 GLM-5.3-Flash 的价格大约 3～4 元（估算）。
- **之后**：每改一次提示词、规则或守卫，先跑这个回归集；删规则时也跑，做逐条删减对照。
- **收益**：避免再出现 11-02 那种"合成反例全过了，真实体验却变差"的情况。
- **代价**：搭建 1～2 天；每次真实模型评测几块钱。
- **风险**：评测被优化过头；留一部分样本不在开发时看。

### P2

**R7：提示词瘦身**
- **做什么**：诊断准入的内部机制（反证的时间顺序、`reconsider_after_turn`）从提示和字段说明里拿掉，只留 Agent 要做的判断（"没有审定目标就写 suspected"）。给新小题一个更小的 Schema；加 1～2 个完整的输出示例。每删一段跑一次 R6。
- **收益**：输入 token 少了，规则之间少打架；官方的经验是模型越新，需要的规则越少（Claude Code 针对新模型的系统提示删掉了八成以上）。
- **代价**：要靠评测把关。
- **风险**：删错规则会掉质量，所以只在 R6 有了之后做。

**R8：降延迟**
- **做什么**：真实使用中首句 P50 5.5 秒、P90 10.5 秒。可选方案是决策改用 FlashX（10-16 测过首字 2.7 → 1.4 秒，单价约 2.5 倍）。
- **收益**：每回合快 1～3 秒。
- **代价**：费用更高。
- **风险**：质量可能下降。官方 04-23 的复盘里，"为降延迟调低推理强度"正是让 Claude Code 变笨的原因之一，所以必须先过 R6。

### P3：小修

**R9**：
- 客户端活动标签换成现在的技能名（N6）。
- 补齐文档：learning-agent-runtime.md 5.5 的表，ai-gateway.md 4.3 和第 9 节。
- 板书加上第一拍的计时。

### 不建议

- 引入 Agent SDK 或 Managed Agents（第 8 节）。
- 拆成多 Agent。
- 恢复串行的模型审核：每回合多 10～20 秒，而官方说评估者只在任务处于能力边缘时才值得。
- 为 R1 写"检测到 X 就走 Y"的程序分支。

## 10. 边界

- 所有会话都来自开发者测试，不是学生。改动后的样本只有 9 个任务、29 次决策调用。
- 没有跑真实模型。R1 恢复后答案键的错误率、R2 改口径后学生被误导的比例都没有量过。
- 教学质量（诊断准不准、讲得好不好）没有人工标注的数据。
- 耗时来自本机网关的日志，含局域网延迟，没有服务商那边的排队数据。
- 官方资料是 2026-11-05 抓取的页面；文档页没有标更新日期。智谱的 Anthropic 兼容端点只确认了文档里有。

## 附：证据和复现

都在 [evidence/](evidence/)：脚本都是只读的（SQLite 用 `mode=ro` 打开），输出是 2026-11-05 跑出来的结果。

```bash
cd services/ai-gateway
python3 -I ../../docs/reviews/2026-11-05-agent-harness-official/evidence/db_tutor.py data/harness.sqlite3
python3 -I ../../docs/reviews/2026-11-05-agent-harness-official/evidence/db_recent.py data/harness.sqlite3 2026-10-30
python3 -I ../../docs/reviews/2026-11-05-agent-harness-official/evidence/db_runs.py data/harness.sqlite3 523f190e
python3 -I ../../docs/reviews/2026-11-05-agent-harness-official/evidence/traces.py ~/Library/Logs/AIClass/gateway.log
cd data/usage && python3 -I ../../../../docs/reviews/2026-11-05-agent-harness-official/evidence/usage_stats.py 2026-10-25
```

| 文件 | 内容 |
|---|---|
| [archive-tutor-summary.txt](evidence/archive-tutor-summary.txt) | 78 个讲题任务的决策去向、被拒和降级的原因、诊断准入、提示和收尾的来源 |
| [archive-recent-sessions.txt](evidence/archive-recent-sessions.txt) | 10-30 以后每个会话的逐条决策和证据 |
| [session-523f190e-visible-blocks.txt](evidence/session-523f190e-visible-blocks.txt) | 一个会话里学生实际看到的每个块 |
| [trace-latency.txt](evidence/trace-latency.txt) | 各技能的耗时分位数（来自网关追踪） |
| [usage-by-skill.txt](evidence/usage-by-skill.txt)、[usage-streamed-skill-count.txt](evidence/usage-streamed-skill-count.txt) | 用量日志按技能的统计；流式技能的记录条数（都是 0） |
