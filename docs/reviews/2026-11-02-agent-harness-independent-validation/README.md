# 当前 Agent / Harness 独立验证（2026-11-02）

结论：当前单一 TutorAgent 与通用 Harness 的分工适合继续保留；执行、取消、预算、幂等与恢复在本次确定性验证范围内通过。诊断历史状态迁移和 Tutor 领域提交契约仍有缺口，不能据既有全绿测试宣布“诊断闭环已完整”。本轮只增加验证脚本、轨迹和报告，没有修改生产源码、原有测试或部署。

## 依据与方法

产品依据来自 `docs/product/features/tutor.md`：学生证据决定帮助；解出必须由最终答案核验；诊断是有来源的假设；帮助暴露影响独立性；完成时产出可信的学习结果。文档用于确定需要验证的性质，实际结论来自当前未提交源码、ScriptedModel 请求/输出、SSE 和隔离 SQLite 检查点。

原始代码范围：`harness/agent.py`、`execution.py`、`runtime.py`、`tools/base.py`、`tasks.py`、`manager.py`；`tutor/agent.py`、`turn.py`、`diagnosis.py`、`assessment.py`、`ledger.py`、`planning.py`、`service.py`。`baseline.json` 保存开始时 190 个生产源码及原有测试文件的哈希；结束时逐一核对未变。

方法：重新执行全量回归；对独立产品性质构造反例；用精确算术作为小问评分依据；在真实 AgentRunner 处做结构化结果故障注入；以明确 asyncio.Event 同步取消时点；新建服务实例恢复同一隔离数据库；比较模型请求次数、原始 SSE、内存与持久检查点。不读真实学生数据、不调用真实模型。测试复用既有网关启动和 SSE 解析辅助件，但新增的状态序列和断言不来自旧通过标准。

## 已执行结果

| 验证 | 结果 | 原始记录 |
|---|---|---|
| Ruff 代码与格式检查 | 通过 | `checks/lint.log` |
| 全量既有 pytest | 收集 1,479 项，14 个互不重叠分组全部退出 0；1,479 passed，无跳过；含 Harness 330 项 | `verification.json`、`checks/` |
| 新增独立探针 | 16 项：11 passed，5 failed，退出 1；失败保留为真实失败，未改为 xfail | `probes.py`、`probes.log`、`probes.xml` |
| 验证前后源码与原有测试一致性 | 190 个文件哈希一致 | `summary.json` |

最初探针脚本在仓库外收集时缺少显式 asyncio 标记，产生过测试装配错误；已修正装配与一个 ledger 属性读取错误，最终上表仅统计能够实际执行的探针。`probes-setup.log` 保留早期记录，不作为产品缺陷依据。

## 实际职责与四类循环

```mermaid
flowchart TD
    Student[学生输入] --> Service[TutorService / TaskManager 锁与身份]
    Service --> Begin[AgentRunner / 输入幂等与运行登记]
    Begin --> Tutor[TutorAgent 读取证据与判题]
    Tutor --> Skill[Harness 执行声明的 Skill]
    Skill --> Model[模型 / 声明的工具 / 结构校验]
    Model --> Proposal[教学动作与诊断提议]
    Proposal --> Domain[Tutor 领域准入与状态更新]
    Domain --> Verify[TutorAgent.verify]
    Verify --> Commit[TaskStore 原子提交检查点与重放事件]
    Commit --> Waiting[等待学生或结束]
    Waiting --> Student
    Proposal -->|提议拒绝且尚可修正| Skill
    Begin -->|同一输入已提交| Replay[重放已提交事件]
    Verify -->|拒绝 / 异常 / 取消| Rollback[回滚至原检查点或 Reserve]
    Rollback --> Begin
```

- 学生多轮循环：每次输入触发一次运行，由证据和账本决定下一问，等待学生后再进入下一轮。不是模型在后台无限自转。
- 单技能循环：`Harness.run` 处理有界模型—工具调用与结构修复；教学决策主要走 `stream_object`，该接口不自行重试，由领域决定降级。
- 提议修正循环：`TutorAgent._decide` 最多两次决策；只有满足尚未生效、时间窗口等条件才重试，否则卡点询问或降级。
- 执行/恢复循环：Runner 负责输入幂等、期限、Reserve、提交和回滚。已提交输入重放；未提交输入可重试；预算不因取消、失败或恢复退回。

共享备课在 `planning.py:375` 明确使用 `execution_scope(None)`，其调用不计入私有会话的执行预算。它是另一条共享生命周期边界，不能将本轮任务预算测试解释为整个产品的全局成本上限。此次没有验证生产限流、付费消耗或多进程部署。

## 可推翻的假设与结果

| 假设 | 结果与证据 |
|---|---|
| 有界算术核验不会把错误参考或超范围题意当成已核验 | 6 个独立算术/范围例通过；0.1+0.2=0.3、(2+3)/4=1.25；2+3=6 为 conflict；除零、应用题与幂运算不获准入 |
| 只有数学核验、没有审定目标时不能确认概念误解 | 通过；`unreviewed-probe.json` |
| 下一次提议省略历史反证也不能升级诊断 | **被反例推翻**；`omitted-existing-counterevidence.json` |
| 修复后没有新相关错答，不能仅靠旧错答恢复为 confirmed | **被反例推翻**；纯领域与真实 Runner 都复现；`stale-reconfirmation*.json` |
| 等待状态的输出必须与检查点的输入方式一致 | **被故障注入推翻**；合法 number 等待改为 none，verify 仍返回 true；`waiting-without-input.json` |
| 首次完成必须包含 outcome | **被故障注入推翻**；Runner 实际提交 phase=completed / outcome=null；`first-completion-missing-outcome.json` 保存完整注入前后结果 |
| 已提交输入在新服务中重放，不重新调模型或判题 | 通过；新模型请求 0，证据只有 1 条，同事件不同输入被拒；`restart-idempotency.json` |
| 取消回滚业务值，Reserve 和已消耗预算跨恢复保留 | 通过；value 回到 0，保留 exposures=1；恢复重试受已花费的一次模型调用限制；`cancel-restart-budget.json` |
| 吞掉未声明 Skill 的拒绝异常仍不能提交 | 通过；模型请求为 0，执行范围保留致命失败 |
| 被接管的旧运行、其他 owner 不能提交/读取任务 | 通过；旧 RunToken 提交报 TaskConflict，其他 owner 查询无结果 |

所有轨迹位于 `probe-evidence/`；全量回归另外导出的合成会话位于 `evidence/`。

## 发现 A：诊断检查只约束本次提议，历史反证和时序可被遗漏

**位置：** `services/ai-gateway/src/aigateway/tutor/diagnosis.py:98-136`。`counters` 来自本次 `update.contradict_ids`；虽然载入 prior，却未合并/处置历史反证。确认分支只核对支持项的错答和误解编号，没有要求支持项晚于上一轮 repaired / ruled_out。

**最小序列：**

1. 服务端测试夹具审定 p1、p2 对应 m1，数学独立核对：2+3=5；4+3=7。
2. p1 学生答 -1；Agent 引用 answer:1 确认 m1。
3. p2 学生无帮助答 7；Agent 引用 answer:2，m1 变为 repaired。
4. 学生在原题最终答案处答 100，该新作答没有命中 m1。
5. Agent 仅重新引用 answer:1 提议 confirmed，省略 answer:2。
6. 实际结果为 confirmed → repaired → confirmed；三次准入全部 accepted，最后一次也被 Runner 提交到 SQLite。

另一反例：suspected 已记录 later-correct 为反证，下一提议删除 contradict_ids、重用 old-error，也被确认。

**影响边界：**这是真实领域与真实 Runner 路径的确定性复现，审定目标由测试夹具配置；当前自动备课没有审定目标，因此不能宣称实际学生会话正在触发强状态反复。该问题需要在启用审定探针前处理。它也纠正上轮报告的一个过宽表述：目前只证明“本次提议携带反证会拒绝”，尚不能保证“历史未解决反证始终阻止强诊断”。

**建议：**保留 `diagnosis.admit` 边界，用已持有的 history/evidence 建立同一假设的证据时序约束。repaired/ruled_out 后重新确认须有更晚、相关且有核验依据的新错答；历史反证不能仅靠省略字段消失。确有新证据支持再次出现误解时应允许更新，不把状态做成永久单向锁。支持、反证与解决依据保持可追溯。

**验收：**上述两条旧证据路径必须拒绝或维持待验证；补充“修复后确有新相关错答”的正例，防止一刀切禁止再次确认。旧确认→有效修复的正例和恢复/重放仍须通过。无需增加 Agent、模型调用或迁移框架。

## 发现 B：Tutor 的提交前核验对非 outcome 结果不完整

**位置：** `services/ai-gateway/src/aigateway/tutor/agent.py:318-331`。phase 只检查是否 completed；`outcome is None` 直接返回 true。该分支没有核对 waiting 的 awaiting/hint/progress，也无法区分首次完成缺 outcome 与已完成后的普通回复。

**反例 1：**取得真实 p1 等待结果，保持检查点不变，把 awaiting 从 number 改成 none；`verify` 返回 true。该反例直接调用真实领域 verifier，证明其漏拦；没有声称正常模型输出已经导致客户端卡住。

**反例 2：**正常最终答案 160 得到有效 Finish 后，只在信号边界移除 outcome，保持 completed 检查点。经过真实 Runner 和 API，SSE 输出 `phase=completed, outcome=null`，数据库 stage=done。原始有效 outcome 也保存于轨迹，故障变量只有这一个字段。

**影响边界：**这是故障注入的防御性契约缺口；当前正常发射路径会带结果，未观察到无注入的首次完成漏结果。若未来输出组装/恢复路径出错，学生端交互与服务器进度可能不一致，或缺少学情结果。

**建议：**由可信检查点统一投影期望 phase / awaiting / hint / progress，并逐项比较，复用已有投影逻辑以免形成第二套规则。首次完成必须带结果、完成后普通输入可以不带结果，需要给领域验证提供运行前状态（或同样可靠的领域提交标记），而不能只看运行后的 completed。

**接口草案：**`verify_transition(before, result, after, completed) -> bool`；Runner 已有 before 检查点，可优先加入兼容 hook，旧 Agent 继续走现有 verify，再迁移 Tutor。此草案未实施，不必为此重写通用提交引擎。兼容测试必须覆盖首次完成、完成后输入、已提交重放、旧检查点、取消恢复与变式完成。

## 取舍与优先顺序

1. 先补 A 的历史反证和新旧证据约束；审定探针启用前必须满足。与现状相比，这能阻止已复现的错误状态回退；风险是误拒真实新证据，须用再次出现误解的正例约束。
2. 补 B 的状态—输出一致性与首次完成约束；代价是增加少量投影/前后状态接口及兼容处理，风险是拦住合法的完成后回复。行为保持测试应先写明确。
3. 保留单 Agent、现有账本、TaskStore 事务、白名单与预算机制。已有证据不足以支持迁移框架或增加 Agent。
4. 当前自动备课仍只有疑似诊断资格，这是产品能力边界。为少量题建立独立教研审定的区分性探针后，才可检验现实诊断效果。

## 可独立运行的复现

仓库根目录全量回归：

```bash
services/ai-gateway/.venv/bin/python docs/reviews/2026-11-02-agent-harness-independent-validation/verify_gateway.py
```

新增独立反例（从网关目录执行）；当前预期真实退出 1，5 failed / 11 passed：

```bash
cd services/ai-gateway
PYTHONPATH=src:. .venv/bin/python -m pytest ../../docs/reviews/2026-11-02-agent-harness-independent-validation/probes.py -q --tb=short
```

单独复现真实提交的诊断回退：

```bash
PYTHONPATH=src:. .venv/bin/python -m pytest ../../docs/reviews/2026-11-02-agent-harness-independent-validation/probes.py -k stale_reconfirmation_is_blocked -q --tb=short
```

本轮未将这些失败探针加入原有回归目录，避免在验证请求中悄悄更改项目的生产验收集。修复时可将其整理为正式回归，保留原始失败日志用于前后对照。

## 证明范围

- **已验证：**上述具体算术、拒绝、幂等、恢复、取消、预算和隔离行为，以及两类缺口的可复现性。
- **结构判断：**保留单 Agent 和通用 Harness 是与现有证据一致的选择；不能据此证明所有实现路径正确。
- **未验证：**真实模型在现实学生表达上的诊断准确率、提示质量、泄题率、真实延迟/成本、iPad 渲染与网络链路、产品完成率、变式独立正确率与长期学习效果。ScriptedModel 的正确行为不能代替这些结果。
- **教研独立验收：**先解原题与探针；确认每个错答能支持和不能支持的解释；加入无关正确作答、相关反证、提示后作答与真实新错答；盲评逐条轨迹。工程验收和教研验收分别出结论。
