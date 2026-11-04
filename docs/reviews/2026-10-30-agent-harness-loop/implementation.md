# 审查建议的实施与验收

本轮基于审查时的工作区继续修改，保留原有板书、卡住出口、头像等未提交内容。保留 TutorAgent / AskAgent / AgentRunner / Harness 主分层，不新增模型调用、Agent 或运行框架。最初的 README、baseline 与故障轨迹保持原样，描述修复前状态；本文件描述实施后的行为。

## 本次验证结果（2026-10-30）

- 网关：当前收集到的 **1,447 项**全部通过，按 13 组普通 pytest 子进程执行，每组退出码均为 0。逐条收集清单与分组路径核对，无遗漏或重复。
- 客户端：全量 **2,455 项**通过；最后一轮模拟服务帮助记录调整后，相关 **112 项**回归通过。最终 Flutter analyze 零问题。
- 静态检查：ruff check / format 均通过（187 个文件），git diff --check 通过。
- 工作区保护：实施清单以外的 106 个已审查源码文件与原审查哈希相同；HEAD 不变，没有提交、推送、服务重启或 iPad 安装。本轮对连续答错测试的两处旧计数断言作了调整，并增加“不重复计数、不消耗显式提示阶梯”的断言。

原始审查证据不覆盖；[实施文件清单](implementation-files.json) 标明相对实施前工作区的修改及哈希，[验收记录](implementation-verification.json) 记录命令、退出状态、测试范围和日志哈希，[逐组原始日志](implementation-checks/) 可供复核。清单中的 adapted_existing_untracked_paths 是原有未跟踪文件的局部调整，不是本轮新建文件。

单进程全量网关测试曾打印 1,446 passed 后卡在 Python 垃圾回收，没有正常退出，不能算完整检查成功。[当时日志](implementation-checks/gateway-monolithic-gc-hang.log) 与 [进程采样](implementation-checks/gateway-gc-profile.txt) 保留。后来增加一条取消纠错反馈回归，并用普通 pytest 分组验证全部 1,447 项，未关闭垃圾回收、跳过用例或修改无关生产代码来规避问题。分组运行的通过不能证明单进程退出问题已经修复。

## 改变的边界

| 发现 | 已实施的职责/接口改变 | 对照验收 |
|---|---|---|
| F3 诊断排除和候选污染 | TutorAgent.current_diagnosis 按假设取最新状态；TurnStream 暂存候选，完成准入后应用。确认关联作答，纠正要求有未受帮助的正确作答；错答命中不自动变确认 | confirmed→ruled_out 后 outcome 不再导出；不存在的检查点附带 confirmed 被拒后，重试上下文无诊断 |
| F1 帮助冒充独立 | HelpHistory 按块 ID 保存准备交付的帮助；execute 用既有 Reserve 在发出前持久化。教学判分/诊断照常回滚，暴露事实不回滚。move 不能决定讲解是否算帮助；新增小题/向前置回退按实际问题判断 | 同文字 socratic/explain 同样记帮助；取消后换新服务从隔离 SQLite 恢复，再答对也不独立；重放次数不增加 |
| F1 帮助与提示阶梯混用 | HelpExposure.hint_request 区分一般纠错/讲解与显式提示；一般帮助影响独立性，不消耗学生的提示解锁阶梯 | 纠错内容已送达后取消：判分回滚、帮助保留、请求提示仍从 L1 开始 |
| F2 核验缺失被当一致 | AnswerAssessment 明确 verified / unverified / conflict / reference，带 source/version；备课与独立求解并行，只等原有宽限期，失败/缺项不等同一致 | 错误备课159 + 求解失败：提交159得到 unsure，零错误、未 solved、无客观证据；独立真值128÷(4/5)=160 |
| F2 迟到结果只改缓存 | 检查点保存答案指纹；下一回合只接纳同缓存键、同答案版本的资格，不替换脚本/重判旧证据/改已提交重放 | 显式异步闸门依次覆盖迟到一致、冲突、失败；旧 unsure 保持，后续判分按当前资格 |
| F4 现场小题的答案权威 | 问题全文仅为四则运算时，用有界 AST + Fraction 核验；不接收另写的 witness。不能核验则在现有一次修正机会里退回检查点 | 2+2/答案5拒绝，答案4通过；应用题伪装、零除、超大幂、函数调用不进入验证范围 |
| 同类题资格 | 同类题与原题各有独立 assessment，不能继承原题核验。未核验同类题提交后中性收尾，不判错、不写客观学情 | 原题160核验通过，同类题200仍无资格；correct为空，wrongAttempts=0 |
| F5 重复成功 | selectable 拒绝已通过的教学检查点，沿用现有修正/降级，不增加单轮模型预算 | 学生答对p1后模型重选p1被拒，修正选择final正常推进 |
| F6 答案断言漏拦 | 保留公开条件数字，但“答案是2”不因2在题干而豁免；保护明确的选项断言。合法L4/结束出口沿用原路径 | 数值/字母断言被拦；“除以2”“选项B中的条件”“变量b”正向样本保留 |

## 兼容、上线与回退

1. 先升级客户端：SessionOutcome/VariantOutcome 的 independenceEligible 缺省 false；学情、练习返回和独立成就统一读取它。协议 JSON 自动往返，远程 SSE 共用该解析器；模拟服务同步输出。旧存档仍可读，缺来源的结果按带帮助降权，不能宣称独立。
2. 再更新网关：缓存版本 11 使旧备课失效。TaskStore/AgentDefinition 版本不变，旧检查点可恢复；没有 answerAssessment 的旧脚本视为 unverified，没有 help_history 视为 unknown。旧会话可能因此不能继续客观判分，可退出并重新开题，不把旧 uncertain=false 迁为 verified。
3. 六道示例原题/同类题带 demo_ground_truth 依据，独立算式验收位于 test_assessment.py。生成题仅原题核验通过不会自动解锁同类题评分；暂时会减少可计证据的同类题。
4. 迟到核验不追溯修订已经完成的会话和已计入的历史学情。跨进程重启若没有迟到结果，保持保守状态；这里不增加后台持久任务队列。
5. 单块 sent 表示准备交付，可能已看到；没有实体屏幕“已显示”确认，可能高估帮助。Reserve 原子保存暴露和编号，但不保存未提交判分。部署仍按现有单 worker 保证。
6. 回退时保留新的检查点/暴露记录与缓存版本。旧网关忽略这些字段会恢复误计风险，不能把“新数据可被旧代码读取”当作语义安全的回退。需要回退实现时，先禁止旧端/旧网关对这些会话写独立证据，或关闭相关学情写入，再切回；不删除学生数据来回退。

## 独立验收

在仓库根目录执行：

```sh
cd services/ai-gateway
.venv/bin/ruff check src tests
.venv/bin/ruff format --check src tests
.venv/bin/python -m pytest tests/api/test_tutor_integrity.py tests/tutor/test_assessment.py -q
.venv/bin/python -m pytest -q
```

若要复现本次有正常退出状态的全量分组检查，在仓库根目录执行：

```sh
services/ai-gateway/.venv/bin/python docs/reviews/2026-10-30-agent-harness-loop/verify_implementation.py
```

该脚本先重新收集当前用例，验证既有分组覆盖全部路径，再顺序启动普通 pytest 子进程；每组日志写入新的临时目录，失败或超时返回非零，不覆盖本次验收证据。它只处理测试进程边界，不改变产品运行时。

客户端执行：

```sh
cd apps/pad
/Users/liuxiao/development/flutter/bin/dart run build_runner build
/Users/liuxiao/development/flutter/bin/flutter analyze
/Users/liuxiao/development/flutter/bin/flutter test --no-pub
```

教师可从 test_assessment.py 的原始题干逐题重算三道示例及三道同类题；工程师可查看 test_tutor_integrity.py 的固定模型输出、作答序列、SSE 和最终账本断言。题库结构回放测试明确注入“核验一致”的替身，仅证明协议/控制流，不能证明题库标准答案正确。

最初 audit.py 的断言用于复现修复前缺陷，修复后应由本轮回归用例替代，不把旧断言失败误解为运行时退化。测试只用 ScriptedModel、隔离 SQLite 和显式异步同步点，不调用真实模型或访问学生库。

这些验收证明工程状态和有限数学子域的行为，不能证明任意题目正确、真实模型失误率、教学策略有效性或长期学习效果。未知项仍按原审查保留。两个模型答案一致仅是一种独立核验依据，不是数学证明；sent 的保守计数和小题范围收窄会影响独立完成率/出题灵活性，需要后续真实样本评估。
