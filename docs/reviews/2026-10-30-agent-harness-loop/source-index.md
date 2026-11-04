# 生产源码位置索引

对应本审查冻结的工作区。没有把注释或文档当作行为证明；可复现实验见报告。

| 依据 | 文件位置 | 实际行首 |
|---|---|---|
| 产品依据 | [docs/product/01-overview.md:49](/Users/liuxiao/Desktop/vibe-coding/aiclass/docs/product/01-overview.md:49) | `## 指标` |
| F1：帮助标签 | [services/ai-gateway/src/aigateway/tutor/turn.py:616](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:616) | `move = self.fields.get("move")` |
| F1：取消回滚 | [services/ai-gateway/src/aigateway/harness/agent.py:195](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/agent.py:195) | `if not committed:` |
| F1：客户端保留中断内容 | [apps/pad/lib/features/tutor/domain/turn_assembler.dart:100](/Users/liuxiao/Desktop/vibe-coding/aiclass/apps/pad/lib/features/tutor/domain/turn_assembler.dart:100) | `static TutorSession markInterrupted(TutorSession session) {` |
| F1：中断内容仍被渲染 | [apps/pad/lib/features/tutor/presentation/widgets/dialogue_view.dart:263](/Users/liuxiao/Desktop/vibe-coding/aiclass/apps/pad/lib/features/tutor/presentation/widgets/dialogue_view.dart:263) | `for (final block in turn.blocks)` |
| F1：学情写入 | [apps/pad/lib/features/tutor/presentation/tutor_controller.dart:469](/Users/liuxiao/Desktop/vibe-coding/aiclass/apps/pad/lib/features/tutor/presentation/tutor_controller.dart:469) | `Future<bool> _recordEvidence(` |
| F1：独立性映射 | [apps/pad/lib/features/learning/domain/mastery_model.dart:28](/Users/liuxiao/Desktop/vibe-coding/aiclass/apps/pad/lib/features/learning/domain/mastery_model.dart:28) | `factory PracticeOutcome.fromTutor({` |
| F2：缺失核验 | [services/ai-gateway/src/aigateway/tutor/planning.py:277](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/planning.py:277) | `def solutions_disagree(` |
| F2：迟到核验 | [services/ai-gateway/src/aigateway/tutor/planning.py:604](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/planning.py:604) | `def _late_second_opinion(` |
| F2：证据资格 | [services/ai-gateway/src/aigateway/tutor/ledger.py:242](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/ledger.py:242) | `def counts_as_evidence(self, uncertain: bool) -> bool:` |
| F3：历史诊断选择 | [services/ai-gateway/src/aigateway/tutor/agent.py:423](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:423) | `def misconception_found(self) -> str \| None:` |
| F3：准入前应用诊断 | [services/ai-gateway/src/aigateway/tutor/turn.py:455](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:455) | `def _diagnose(self, value: Any) -> None:` |
| F3：Ask 的延后应用对照 | [services/ai-gateway/src/aigateway/ask/turn.py:554](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/ask/turn.py:554) | `def _start(self) -> list[TutorEvent]:` |
| F4：现场小题准入 | [services/ai-gateway/src/aigateway/tutor/turn.py:533](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/turn.py:533) | `def _new_resource(self, question: Any) -> ScriptStep:` |
| F4：可判定结构 | [services/ai-gateway/src/aigateway/tutor/authoring.py:80](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/authoring.py:80) | `def _judgeable(self) -> PlannedAnswer:` |
| F5：已通过检查点选择 | [services/ai-gateway/src/aigateway/tutor/agent.py:377](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:377) | `def selectable(self, step_id: str) -> ScriptStep \| None:` |
| F6：字面守卫 | [services/ai-gateway/src/aigateway/education/guards.py:60](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/education/guards.py:60) | `class AnswerLeakGuard:` |
| F6：保护集合 | [services/ai-gateway/src/aigateway/tutor/agent.py:393](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/agent.py:393) | `def protected_answers(self, extra: ScriptStep \| None = None) -> list[ProtectedAnswer]:` |
| 运行时提交 | [services/ai-gateway/src/aigateway/harness/agent.py:179](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/agent.py:179) | `elif isinstance(signal, Finish):` |
| 原子事务 | [services/ai-gateway/src/aigateway/harness/tasks.py:178](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/tasks.py:178) | `def commit(` |
| 预算 | [services/ai-gateway/src/aigateway/harness/tasks.py:216](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/tasks.py:216) | `def charge(` |
| 共享备课范围 | [services/ai-gateway/src/aigateway/tutor/planning.py:350](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/tutor/planning.py:350) | `with execution_scope(None), observe_progress(journal.publish):` |
| 工具与修复 loop | [services/ai-gateway/src/aigateway/harness/runtime.py:61](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/runtime.py:61) | `async def run(self, skill: Skill[In, Out], data: In, *, trace: Trace \| None = None) -> Out:` |
| 流式输出 | [services/ai-gateway/src/aigateway/harness/runtime.py:126](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/harness/runtime.py:126) | `async def stream_object(` |
| 当前评测通过定义 | [services/ai-gateway/src/aigateway/evals/tutor.py:353](/Users/liuxiao/Desktop/vibe-coding/aiclass/services/ai-gateway/src/aigateway/evals/tutor.py:353) | `"system_passes": sum(not r["failures"] for r in rows),` |
