"""讲题引擎：与客户端 mock_tutor_engine_test.dart 相同的用例，外加网关新增的行为。"""

import pytest

from aigateway.content import load_scripted_problems
from aigateway.education.guards import AnswerLeakGuard, GuardContext
from aigateway.protocol.base import (
    AwaitingKind,
    ErrorCause,
    FeedbackTone,
    HintStrictness,
    TutorCommand,
    TutorPhase,
)
from aigateway.protocol.blocks import (
    FeedbackBlock,
    HintBlock,
    QuestionBlock,
    StepsBlock,
    SummaryBlock,
    VariantBlock,
)
from aigateway.protocol.problem import Problem, ProblemOption
from aigateway.protocol.tutor import (
    AwaitingInput,
    ChoiceInput,
    CommandInput,
    HintRequestInput,
    NumberInput,
    TextInput,
)
from aigateway.tutor.answers import ChoiceAnswer
from aigateway.tutor.checkpoint import script_json
from aigateway.tutor.engine import TutorEngine
from aigateway.tutor.hint_policy import HintPolicy
from aigateway.tutor.judging import Judgment
from aigateway.tutor.script import (
    ScriptStep,
    ScriptSummary,
    TutorScript,
    offline_script,
    understand_step,
)

A, B, C = ChoiceInput(key="a"), ChoiceInput(key="b"), ChoiceInput(key="c")
HINT = HintRequestInput(level=0)


def number(v: str) -> NumberInput:
    return NumberInput(value=v)


@pytest.fixture
def engine_for(content_dir, clock):
    scripted = {s.problem.id: s for s in load_scripted_problems(content_dir)}

    def make(problem_id, strictness=HintStrictness.standard, **kwargs):
        item = scripted[problem_id]
        return TutorEngine(
            session_id="session",
            problem=item.problem,
            script=item.script,
            policy=HintPolicy(strictness),
            now=clock,
            **kwargs,
        )

    return make


def text_of(block):
    return getattr(block, "markdown", "")


def test_every_script_opens_with_a_question(content_dir, engine_for):
    for item in load_scripted_problems(content_dir):
        plan = engine_for(item.problem.id).plan_start()
        assert any(isinstance(b, QuestionBlock) for b in plan.blocks), item.problem.id
        assert plan.awaiting.kind != AwaitingKind.none
        assert plan.hint.available


def test_all_correct_path_to_variant_and_independent_completion(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    assert engine.plan(B).phase == TutorPhase.strategy
    assert engine.plan(number("96")).phase == TutorPhase.solve
    assert engine.plan(A).phase == TutorPhase.answer

    to_variant = engine.plan(number("120元"))
    assert to_variant.phase == TutorPhase.variant
    assert sum(isinstance(b, SummaryBlock) for b in to_variant.blocks) == 1
    assert sum(isinstance(b, VariantBlock) for b in to_variant.blocks) == 1

    done = engine.plan(number("200"))
    assert done.phase == TutorPhase.completed
    outcome = done.outcome
    assert outcome.max_hint_level < 3 and outcome.solved
    assert outcome.variant_correct is True
    assert outcome.wrong_attempts == 0
    assert outcome.final_answer
    assert outcome.suggested_error_cause is None


def test_input_after_completion_keeps_the_phase_and_adds_no_new_outcome(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    for step in (B, number("96"), A, number("120元")):
        engine.plan(step)
    assert engine.plan(number("200")).outcome is not None
    before = engine.export_state()

    late = engine.plan(number("1"))
    assert late.phase == TutorPhase.completed
    assert late.outcome is None
    assert late.awaiting.kind == AwaitingKind.none
    assert any("讲完" in text_of(b) for b in late.blocks)
    after = engine.export_state()
    assert engine.completed and after["main_solved"] == before["main_solved"]
    assert after["wrong_attempts"] == before["wrong_attempts"]


def test_targeted_feedback_for_common_mistake(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(B)
    plan = engine.plan(number("64"))
    feedback = next(b for b in plan.blocks if isinstance(b, FeedbackBlock))
    assert feedback.tone == FeedbackTone.corrective
    assert "八折" in feedback.markdown
    assert plan.awaiting.kind == AwaitingKind.number


def test_hint_ladder_and_answer_request(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()

    first = engine.plan(HINT)
    assert isinstance(first.blocks[0], HintBlock) and first.blocks[0].level == 1
    assert not first.hint.available
    assert isinstance(engine.plan(HINT).blocks[0], FeedbackBlock)

    engine.plan(A)  # 尝试一次（答错）
    second = engine.plan(HINT)
    assert second.blocks[0].level == 2

    engine.plan(C)
    asked = engine.plan(TextInput(text="直接告诉我答案吧"))
    assert "不会直接告诉你答案" in text_of(asked.blocks[0])
    assert [b.level for b in asked.blocks if isinstance(b, HintBlock)] == [3]


def test_next_hint_unlocks_after_60_seconds(engine_for, clock):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(HINT)
    assert isinstance(engine.plan(HINT).blocks[0], FeedbackBlock)
    clock.advance(61)
    assert isinstance(engine.plan(HINT).blocks[0], HintBlock)


def test_l3_hint_means_not_independent_and_gives_error_cause(engine_for):
    engine = engine_for("demo-discount", HintStrictness.lenient)
    engine.plan_start()
    for item in (HINT, HINT, HINT, B, number("96"), A, number("120")):
        engine.plan(item)
    outcome = engine.plan(number("200")).outcome
    assert outcome.max_hint_level == 3
    assert outcome.suggested_error_cause == ErrorCause.method


def test_variant_wrong_twice_shows_solution(engine_for):
    engine = engine_for("demo-quadratic")
    engine.plan_start()
    for item in (A, number("2"), number("-1"), A, number("1"), number("3")):
        engine.plan(item)
    engine.plan(number("5"))
    done = engine.plan(number("7"))
    assert done.outcome.variant_correct is False
    assert any(isinstance(b, StepsBlock) for b in done.blocks)


def test_i_solved_it_jumps_to_last_step(engine_for):
    engine = engine_for("demo-right-triangle")
    engine.plan_start()
    jumped = engine.plan(CommandInput(command=TutorCommand.i_solved_it))
    assert jumped.phase == TutorPhase.answer
    assert engine.plan(number("24/5")).phase == TutorPhase.variant


# ---------------------------------------------------------------- 网关新增


def test_checkpoint_restores_teaching_state_but_not_turn_ids(engine_for):
    engine = engine_for("demo-discount", HintStrictness.lenient)
    engine.plan_start()
    restore = engine.checkpoint()
    first = engine.plan(HINT)
    restore()
    again = engine.plan(HINT)
    assert again.blocks[0].level == first.blocks[0].level == 1
    assert again.turn_id != first.turn_id


def test_protected_answers_cover_final_and_remaining_steps(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(B)
    labels = {p.label: p.values for p in engine.protected_answers()}
    assert "120" in labels["final"]
    assert any("96" in values for values in labels.values())
    engine.plan(number("96"))
    assert not any("96" in values for values in (p.values for p in engine.protected_answers()))


def final_protection(clock, final_answer, final_values, stem="计算 (-3) 的平方减去 (-(-3))。"):
    """只有"原题最终答案"的引擎：返回它保护的数和守卫。"""
    problem = Problem(id="p", stem=stem)
    summary = ScriptSummary("t", [], final_answer=final_answer, final_values=final_values)
    engine = TutorEngine(
        session_id="s",
        problem=problem,
        script=TutorScript(intro=[], steps=[understand_step()], summary=summary),
        policy=HintPolicy(HintStrictness.standard),
        now=clock,
    )
    protected = engine.protected_answers()
    guard = AnswerLeakGuard()
    context = GuardContext(protected=protected, public_text=stem)
    return {p.label: p.values for p in protected}.get("final", ()), (
        lambda text: guard.check(text, context).action
    )


def test_final_protection_covers_the_verified_value_not_the_working_around_it(clock):
    # 答案那句话带着算式：指数 2 和中间结果 9 都不是答案。旧做法把它们全保护，
    # "(-2)^2 等于多少"这样合理的新问题被拦掉（联调里 5 个新问题被拦 2～4 个）
    working = "$(-3)^2-(-(-3))=9-3=6$"
    values, check = final_protection(clock, working, ("6",))
    assert values == ("6",)
    assert check("先算 $(-2)^2$ 等于多少？") == "allow"
    assert check("先算 9 减 3 是多少？") == "allow"
    assert check("所以结果是 6。") != "allow"

    # 没有核验值（选择题、题库脚本、旧检查点）：仍然从那句话里取数，宁可多保护
    values, check = final_protection(clock, working, ())
    assert set(values) == {"2", "9", "6"}  # 3 是题干里就有的
    assert check("先算 $(-2)^2$ 等于多少？") != "allow"


def test_final_protection_also_covers_the_numbers_inside_an_expression_answer(clock):
    values, check = final_protection(
        clock, "x=3 或 x=-1", ("x=3 或 x=-1",), stem="解方程 $x^2-2x-3=0$。"
    )
    assert values == ("x=3 或 x=-1", "-1")  # 3 在题干里；整个写法和里面的数都要保护
    assert check("其中一个根是 -1。") != "allow"
    assert check("先把 -3 拆成 -3 乘 1。") == "allow"
    # Unicode 减号的写法也认
    values, _ = final_protection(clock, "对称点是 (1,−2)", ("(1,−2)",), stem="求点 A 的对称点。")
    assert "(1,−2)" in values and "−2" not in values and "-2" in values


def test_verified_final_values_survive_the_checkpoint(content_dir, clock):
    summary = ScriptSummary("t", ["p"], final_answer="x=7", final_values=("7", "-2"))
    script = TutorScript(intro=[], steps=[understand_step()], summary=summary)
    assert TutorScript.from_json(script_json(script)).summary.final_values == ("7", "-2")
    old = script_json(script)
    del old["summary"]["finalValues"]  # 加这个字段之前存的检查点
    assert TutorScript.from_json(old).summary.final_values == ()


def test_rephrase_goes_to_model_without_spending_a_hint(engine_for):
    engine = engine_for("demo-discount", assist_available=True)
    engine.plan_start()
    plan = engine.plan(CommandInput(command=TutorCommand.rephrase))
    assert plan.assist and plan.assist.kind == "rephrase"
    assert plan.hint.used_level == 0


def test_unreadable_answer_asks_model_for_help(engine_for):
    engine = engine_for("demo-discount")
    engine.plan_start()
    engine.plan(B)
    plan = engine.plan(TextInput(text="为什么要乘 1.2 啊"))
    assert plan.assist and plan.assist.kind == "cannot_evaluate"
    assert "只需要输入一个数" in text_of(plan.blocks[0])


def test_extend_appends_planned_steps_after_understanding(content_dir, clock):
    discount = next(
        s for s in load_scripted_problems(content_dir) if s.problem.id == "demo-discount"
    )
    engine = TutorEngine(
        session_id="s",
        problem=discount.problem,
        script=TutorScript(
            intro=[], steps=[understand_step()], summary=ScriptSummary(title="t", points=[])
        ),
        policy=HintPolicy(HintStrictness.standard),
        now=clock,
    )
    engine.plan_start()
    engine.extend(discount.script)
    assert (
        engine.plan(
            TextInput(text="已知进价和利润率，求标价"), Judgment(verdict="correct", confidence=0.95)
        ).phase
        == TutorPhase.understand
    )
    assert engine.plan(B).phase == TutorPhase.strategy


def test_offline_script_is_a_single_reading_step(content_dir, clock):
    engine = TutorEngine(
        session_id="s",
        problem=load_scripted_problems(content_dir)[0].problem,
        script=offline_script(),
        policy=HintPolicy(HintStrictness.standard),
        now=clock,
    )
    start = engine.plan_start()
    assert start.awaiting.kind == AwaitingKind.text
    done = engine.plan(TextInput(text="已知进价，求标价"))
    assert done.phase == TutorPhase.completed


def test_route_away_and_back_preserves_attempts_and_hint_unlocks(engine_for):
    engine = engine_for("demo-discount")
    _, s2, s3, _ = engine.script.steps
    engine.select_resource(s2)
    engine.plan(HINT)
    engine.plan(number("64"))
    engine.select_resource(s3)
    engine.select_resource(s2)
    saved = engine.export_state()
    assert saved["attempts_in_step"] == 1 and saved["hint_level"] == 1
    assert engine.plan(HINT).hint.used_level == 2
    # 经原有顺序推进后，再选择这个资源也不能重置提示。
    engine.plan(number("96"))
    engine.select_resource(s2)
    assert engine.export_state()["hint_level"] == 2
    assert engine.export_state()["attempts_in_step"] == 1


def test_inserting_micro_question_while_on_final_resets_only_new_resource(engine_for):
    from dataclasses import replace

    from aigateway.tutor.script import ScriptStep

    engine = engine_for("demo-discount")
    final = engine.script.steps[-1]
    engine.select_resource(final)
    engine.plan(HINT)
    engine.plan(number("76.8"))
    micro = replace(engine.script.steps[1], id="micro", phase=TutorPhase.strategy)
    engine.select_resource(micro)
    assert engine.step.id == "micro"
    assert engine.export_state()["hint_level"] == 0
    assert engine.export_state()["attempts_in_step"] == 0
    engine.select_resource(final)
    assert engine.export_state()["hint_level"] == 1
    assert engine.export_state()["attempts_in_step"] == 1
    assert engine.plan(HINT).hint.used_level == 2
    assert isinstance(micro, ScriptStep)


def test_adaptive_checkpoint_rolls_back_new_resources_and_all_decisions(engine_for):
    from dataclasses import replace

    engine = engine_for("demo-discount")
    checkpoint = engine.checkpoint()
    engine.select_resource(replace(engine.script.steps[1], id="micro"))
    engine.teaching.generated = 1
    engine.teaching.decisions.append({"source": "model"})
    checkpoint()
    assert not engine.teaching.decisions and engine.teaching.generated == 0
    assert "micro" not in {step.id for step in engine.script.steps}
    assert engine.step.id == "s1"


def test_adaptive_jump_protects_unanswered_resources_before_current_index(engine_for):
    engine = engine_for("demo-discount")
    engine.teaching.calls = 1
    engine.select_resource(engine.script.steps[-1])
    protected = {answer.label for answer in engine.protected_answers()}
    assert "step:s2" in protected and "step:s3" in protected and "final" in protected


def choice_engine(clock, final_answer, options, key, stem="下列判断正确的是 ( )"):
    """最后一步是选择题的引擎（题库脚本的样子：没有核验值，最终答案是一句解析）。"""
    final = ScriptStep(
        id="final",
        phase=TutorPhase.answer,
        ask=[{"type": "question", "markdown": "选出正确答案。"}],
        awaiting=AwaitingInput.model_validate(
            {"kind": "choice", "choices": [{"key": k, "text": t} for k, t in options]}
        ),
        accept=ChoiceAnswer(frozenset({key})),
    )
    return TutorEngine(
        session_id="s",
        problem=Problem(
            id="p", stem=stem, options=[ProblemOption(key=k, text=t) for k, t in options]
        ),
        script=TutorScript(
            intro=[],
            steps=[understand_step(), final],
            summary=ScriptSummary("t", [], final_answer=final_answer),
        ),
        policy=HintPolicy(HintStrictness.standard),
        now=clock,
    )


def test_a_choice_problem_protects_its_correct_option_not_every_number_in_the_explanation(clock):
    # 真实会话里，解析里的 0 把“当 a=0 时，-a 等于多少”这样的新问题都拦了
    engine = choice_engine(
        clock,
        "选 D：$-a$ 不一定是负数，它可能是负数、正数或 0，A、B、C 都不对",
        [("a", "$-a$ 一定是负数"), ("b", "$-a$ 一定是正数"), ("d", "$-a$ 不一定是负数")],
        "d",
    )
    labels = {p.label: p.values for p in engine.protected_answers()}
    assert "final" not in labels  # 解析里的 0 是推理过程，不是答案
    assert "选d" in labels["step:final"]  # 选项字母照旧保护
    guard = AnswerLeakGuard()
    context = GuardContext(protected=engine.protected_answers(), public_text=engine.problem.stem)
    assert guard.check("当 $a=0$ 时，$-a$ 等于多少？", context).action == "allow"
    assert guard.check("所以答案是 D。", context).action != "allow"


def test_a_choice_problem_with_numeric_options_still_protects_the_correct_value(clock):
    engine = choice_engine(
        clock,
        "第 2022 次输出的结果为 4，选 C",
        [("a", "2"), ("b", "3"), ("c", "4"), ("d", "5")],
        "c",
        stem="按规则输出，第 2022 次输出的结果为 ( )",
    )
    labels = {p.label: p.values for p in engine.protected_answers()}
    assert labels["final"] == ("4",)  # 2022 在题干里；正确选项的值要保护
    guard = AnswerLeakGuard()
    context = GuardContext(protected=engine.protected_answers(), public_text=engine.problem.stem)
    assert guard.check("所以结果是 4。", context).action != "allow"
    assert guard.check("每 6 次一循环，2022 除以 6 余几？", context).action == "allow"


def test_protected_final_answers_leave_out_the_other_steps(engine_for):
    engine = engine_for("demo-discount")
    labels = {p.label: p.values for p in engine.protected_final_answers()}
    assert set(labels) == {"final", "step:s4"} and "120" in labels["final"]
    every = {p.label for p in engine.protected_answers()}
    assert {"step:s2", "step:s3"} <= every  # 总的保护照旧，只是新问题的文字不对它们做程序拦截
