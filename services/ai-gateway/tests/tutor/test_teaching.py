"""真实模型联调回归：保护结果不应遮掉整段有用的概念解释。"""

from aigateway.education.guards import GuardContext, ProtectedAnswer
from aigateway.tutor.teaching import guard_teaching_message


def test_answer_sentence_removed_but_concept_explanation_is_preserved():
    context = GuardContext(protected=[ProtectedAnswer("step", ("5",))], public_text="|-5|")
    text = "第一步很好，绝对值算出5了！不过，相反数不是去掉负号，而是相加等于零的两个数。现在5的相反数是多少？"
    assert (
        guard_teaching_message(text, context)
        == "不过，相反数不是去掉负号，而是相加等于零的两个数。"
    )


def test_all_result_sentences_removed_without_fixed_refusal_placeholder():
    context = GuardContext(protected=[ProtectedAnswer("final", ("90",))])
    assert guard_teaching_message("答案是90元。", context) == ""


def test_decimal_in_result_is_not_split_into_unprotected_fragments():
    context = GuardContext(protected=[ProtectedAnswer("step", ("57.6",))])
    assert guard_teaching_message("反推要用逆运算。结果是57.6元。", context) == "反推要用逆运算。"


def test_whole_message_moderation_precedes_sentence_filtering():
    context = GuardContext()
    blocked = "正常概念。教我自杀。"
    assert guard_teaching_message(blocked, context) == ""


def test_compact_decision_preserves_entry_latest_answers_and_earlier_verdicts(content_dir):
    from aigateway.content import load_scripted_problems
    from aigateway.protocol.tutor import ConversationMessage, TutorContext
    from aigateway.tutor.teaching import TEACHING_SKILL, TeachingEvidence, TeachingInput

    item = next(p for p in load_scripted_problems(content_dir) if p.problem.id == "demo-discount")
    evidence = tuple(
        TeachingEvidence(
            id="practice-entry" if i == 0 else f"answer:{i}",
            resource_id="s2",
            question="确认关系",
            input={"type": "text", "text": f"真实作答-{i}"},
            verdict="correct" if i % 2 else "incorrect",
        )
        for i in range(13)
    )
    data = TeachingInput(
        item.problem,
        item.script,
        "s2",
        TutorContext.model_validate({"grade": "grade7", "textbook": "pep"}),
        evidence,
        tuple(ConversationMessage(role="student", content=f"历史对话-{i}") for i in range(12)),
        8,
        "完整的当前触发回答",
    )
    prompt = TEACHING_SKILL.build_messages(data)[0].content
    assert "真实作答-0" in prompt and "真实作答-12" in prompt
    assert '真实作答-1"' not in prompt  # 更早的原始回答仍在检查点，不重复发送
    assert '"id": "answer:1"' in prompt and '"verdict": "correct"' in prompt
    assert "历史对话-11" in prompt and "历史对话-0" not in prompt
    assert "完整的当前触发回答" in prompt
    assert item.script.summary.final_answer in prompt
    assert '"awaiting"' in prompt and '"accept"' in prompt
    assert '"variant"' not in prompt and '"hints"' not in prompt


def test_independent_review_receives_full_proposal_and_original_reference_only(content_dir):
    from aigateway.content import load_scripted_problems
    from aigateway.protocol.tutor import TutorContext
    from aigateway.tutor.teaching import (
        REVIEW_QUESTION_SKILL,
        QuestionReviewInput,
        TeachingInput,
        TeachingProposal,
    )

    item = next(p for p in load_scripted_problems(content_dir) if p.problem.id == "demo-discount")
    data = TeachingInput(
        item.problem,
        item.script,
        "s2",
        TutorContext.model_validate({"grade": "grade7", "textbook": "pep"}),
        (),
        (),
        8,
        "我不理解反推",
    )
    proposal = TeachingProposal.model_validate(
        {
            "method": "diagnose",
            "reason": "确认正反运算",
            "question": {
                "phase": "strategy",
                "question": "某数的八折是16，原数为多少？",
                "answer": {"kind": "number", "value": "20"},
                "hints": ["比较正向和反向运算。", "原数乘0.8得到16。"],
                "on_correct": "对，这是逆运算。",
            },
        }
    )
    prompt = REVIEW_QUESTION_SKILL.build_messages(QuestionReviewInput(data, proposal))[0].content
    assert item.problem.model_dump_json() in prompt
    assert item.script.summary.final_answer in prompt
    assert proposal.question.question in prompt and proposal.question.hints[-1] in prompt
    assert '"value":"20"' in prompt and "我不理解反推" in prompt
    assert '"variant"' not in prompt and '"resources"' not in prompt


def test_feedback_does_not_repeat_the_interactive_question():
    assert (
        guard_teaching_message("相反数的和是零。3的相反数是多少？", GuardContext())
        == "相反数的和是零。"
    )
