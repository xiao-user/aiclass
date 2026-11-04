# Agent / Harness 两处缺口修复（2026-11-02）

本轮只修复 [独立验证](../2026-11-02-agent-harness-independent-validation/README.md) 已复现的诊断时序与提交校验问题。保留单个 Tutor Agent，不增加模型调用、依赖、Agent 或客户端字段。未提交、推送、部署或安装设备。

## 改动及依据

| 已复现问题 | 根因 | 本轮改变 | 验收 |
|---|---|---|---|
| 遗漏先前反证，或复用修复前错答，仍能确认误解 | 准入只看本次提议及最新状态，历史反证和时序没有约束力 | Tutor 诊断准入 v3，逐假设保留 `counterevidence_ids` 和 `reconsider_after_turn`；新确认必须有晚于历史反证及修复/排除回合的新审定客观错误 | 省略反证、修复/排除后重用旧错答、中间改为怀疑、裁剪历史、证据丢失、真正复发、旧版本恢复 |
| 输出没有输入框却仍提交等待状态；首次完成没有结果仍能提交完成 | 仅核对 completed 布尔值；没有执行起点，无法区分首次完成与完成后追加输入 | Tutor 回复与验证共用阶段/等待投影，核对提示和进度；Runner 可选调用领域转移校验，传入运行开始时的检查点 | 篡改 phase / awaiting / choices / hint / progress 被拒；首次无结果回滚内存及 SQLite；相同事件可重试；完成后追加输入与重放合法 |

真实 Runner 的诊断反例使用明确标注的测试专用审定映射、独立算对的 `2+3=5`、`4+3=7`、ScriptedModel 和临时 SQLite。它证明该路径存在并已阻断，不代表真实学生会话发生过。完成结果缺失与等待字段不一致用故障注入验证。

## 边界与兼容

```mermaid
flowchart LR
  A[运行起点检查点] --> R[Runner]
  R --> E[Tutor execute]
  E --> V[Reserve: 更新失败回滚点]
  E --> F[Finish: 结果与新检查点]
  A --> T[Tutor verify_transition]
  F --> T
  T --> P[共用领域投影及原有结果资格校验]
  P --> C[原子提交后发送完成事件]
  P -->|拒绝| B[回滚教学状态与结果]
  V --> B
```

- `verify_transition(before, result, after, completed)` 为可选扩展。其他 Agent 继续使用原有 `verify`；Harness 不导入 Tutor 或解释教学规则。`before` 不随 `Reserve` 推进；回滚点按原规则推进。
- 回复生成时冻结服务端 `reply_at`，提示倒计时用同一时间重新计算，避免跨秒或跨 60 秒边界误拒。旧检查点无此字段可恢复，新回复重新取时间。
- 诊断 v2 及更早的强结论恢复时降为待验证，但旧修复/排除依据与时序继续保留；旧已提交事件重放不重算。证据缺失时保守降级。
- 确认的新错答必须针对同一教研审定目标。当前生成备课仍无这种审定映射，保持为怀疑；本轮不把数学核验冒充概念诊断证明。
- 已准备交付的帮助与编号仍按原 `Reserve` 规则保留；教学判断及学习结果在拒绝后回滚。

## 验证结果

- Ruff 检查与格式校验通过。
- 全部 1,500 项后端 pytest 通过；14 个互不重叠分组完整覆盖收集列表，每组真实退出码为 0。其中通用 Harness 332 项通过。
- 原独立反例 16 项全部通过；修复前其中 5 项失败。结果见 `probes.log` / `probes.xml`，逐条合成原始材料见 `probe-evidence/`。
- 相对于本轮起点仅修改 5 个生产代码文件、4 个测试文件与 3 份领域/协议文档；增量补丁反向校验通过，未更改其他已有修改。

## 独立复核

在仓库根目录：

```sh
services/ai-gateway/.venv/bin/python docs/reviews/2026-11-02-agent-harness-fixes/verify_gateway.py
```

在 `services/ai-gateway`：

```sh
PYTHONPATH=src:. .venv/bin/python -m pytest ../../docs/reviews/2026-11-02-agent-harness-fixes/probes.py -q --tb=short
.venv/bin/python -m pytest tests/tutor/test_diagnosis.py tests/api/test_tutor_diagnosis.py tests/api/test_tutor_integrity.py tests/harness/test_runner.py -q --tb=short
```

`verification.json` 记录每个真实子进程的退出码；`checks/collection.log` 与验证器保证所有收集到的测试恰好归入一个分组。`probe-evidence/`、`evidence/` 保留本轮合成请求、SSE、准入记录及持久检查点。原独立审查的失败轨迹未覆盖。

首轮扩展回归曾有一个测试断言错误：把首次流中的临时增量也要求出现在重放中。已按原契约改为比较持久内容块与完成结果；原运行记录保留为 `regression.log`，最终结果见 `verification.json` 与 `probes.log`。

`implementation.patch` 仅包含本轮相对于起始未提交工作区的改动；`baseline.json` 记录起点哈希，`baseline.tar.gz` 保存该起点源码、原测试和相关文档。它们不代表相对于 Git HEAD 的全部修改。应用或回退前须检查后续改动是否冲突。

这些验证支持工程状态、诊断证据时序与提交保障的结论；不证明教学策略优于此前，也不证明长期学习效果改善。

## 后续部署（2026-11-02）

编码阶段之后的后端启动、客户端验收、构建及 iPad 安装状态见 [部署记录](deployment.md) 与 [机器可读状态](deployment-state.json)。当前后端已启动；iPad 构建 3 已通过 Wi-Fi 覆盖安装并核对版本，启动被设备签名/信任检查拒绝，待设备端信任或验证后重试。此前实施验证记录保持原样。
