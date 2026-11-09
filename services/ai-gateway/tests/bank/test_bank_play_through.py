"""用题库里真实导入的题（含配图题）走一遍完整的讲题流程。

验证"题库题 → 讲题"这条路径上，题型和输入方式对得上：
- 选择题：AI 等的是选项，选项就是题目的选项（同样的 key 和文字），点错有反馈、点对能走完
- 填空 / 解答题（答案是一个数）：AI 等的是数字，答错有反馈、答对能走完
- 带配图的题：配图交给模型（备课、独立求解）；客户端没带图时也以题库的为准

模型用脚本假模型：备课和核验输出都按题库答案注入，只验证协议/状态，不证明题库数学正确。
最终核对由程序生成（选择题就是题目的选项）。
没有轻档模型：讲题走降级路线，流程确定。
用的是仓库里真实的题库文件，不拷贝题目内容；题库文件不在（比如只拉了代码）就跳过。
"""

import json
import re
from pathlib import Path

import pytest

from aigateway.bank import BankEntry, load_bank_dir
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.main import create_app

from ..api.helpers import blocks, client_for, completed, parse_sse

BANK_DIR = Path(__file__).parents[2] / "content" / "bank"


def sample() -> list[BankEntry]:
    """各种题型各取几道（固定取法，每次一样）。"""
    entries = load_bank_dir(BANK_DIR)
    if not entries:
        pytest.skip("题库文件不在")

    def pick(predicate, n):
        return [e for e in entries if predicate(e)][:n]

    return [
        *pick(lambda e: e.problem.type == "choice" and not e.problem.figures, 5),
        *pick(lambda e: e.problem.type == "choice" and e.problem.figures, 5),
        *pick(
            lambda e: (
                e.problem.type == "choice" and any(len(o.text) > 40 for o in e.problem.options)
            ),
            3,
        ),
        *pick(lambda e: e.reference.kind == "number" and not e.problem.figures, 4),
        *pick(lambda e: e.reference.kind == "number" and e.problem.figures, 4),
        # 答案是根号、π、分数、科学计数法：学生用符号键输入，要判得对
        *pick(lambda e: e.reference.kind == "number" and "sqrt" in e.reference.value, 4),
        *pick(lambda e: e.reference.kind == "number" and "pi" in e.reference.value, 3),
        *pick(lambda e: e.reference.kind == "number" and "/" in e.reference.value, 3),
        *pick(lambda e: e.reference.kind == "number" and "times" in e.reference.value, 2),
        *pick(lambda e: e.reference.kind == "expression", 2),
    ]


def plan_for(entry: BankEntry) -> dict:
    """按标准答案拼出的教研分析：一个教学检查点，答案就是标准答案（最终核对由程序生成）。"""
    ref = entry.reference
    return {
        "final_answer": f"答案是 {ref.value}",
        "answers": [{"kind": ref.kind, "value": ref.value}],
        "misconceptions": [],
        "steps": [
            {
                "phase": "strategy",
                "question": "先想清楚：这道题要求的是什么？",
                "answer": {
                    "kind": "choice",
                    "value": "a",
                    "choices": [
                        {"key": "a", "text": "题目问的那个量"},
                        {"key": "b", "text": "别的"},
                    ],
                },
                "hints": ["先看清已知条件。", "找到题目问的量。"],
                "on_correct": "对。",
            }
        ],
        "final_hints": ["先看清已知条件。", "把条件代入公式。"],
        "summary_title": "小结",
        "method_points": ["看清条件，再动手"],
    }


def app_for(settings, entry: BankEntry):
    reasoning = ScriptedModel(
        {
            "教研分析": [json.dumps(plan_for(entry), ensure_ascii=False)],
            "独立解出": [
                json.dumps({"final_answer": "fixture", "final_value": entry.reference.value})
            ],
        },
        name="test:reasoning",
    )
    config = settings.model_copy(update={"bank_dir": BANK_DIR, "plan_verify_bank": True})
    app = create_app(config, router=ModelRouter({Tier.reasoning: [reasoning]}))
    return app, reasoning


def start_body(entry: BankEntry) -> dict:
    # 客户端交来的题：识题响应里的样子（题号、题干、选项、配图地址）
    problem = entry.problem.to_wire()
    return {
        "sessionId": "s1",
        "problem": problem,
        "context": {"grade": "grade8", "textbook": "pep", "hintStrictness": "standard"},
    }


async def turn(client, payload):
    response = await client.post("/v1/tutor/sessions/s1/turns", json={"input": payload})
    assert response.status_code == 200
    return parse_sse(response.text)


def as_typed(value: str) -> str:
    """学生用输入区的符号键会怎么写这个答案：4\\sqrt{6} → 4√6，\\frac{3}{4} → 3/4，\\pi → π。"""
    typed = re.sub(r"\\sqrt\{([^{}]*)\}", r"√\1", value)
    typed = re.sub(r"\\frac\{([^{}]*)\}\{([^{}]*)\}", r"\1/\2", typed)
    return typed.replace("\\pi", "π").replace("\\times", "×").replace("{", "").replace("}", "")


def wrong_value(value: str) -> str:
    return "987654" if value != "987654" else "123456"


@pytest.mark.parametrize("entry", sample(), ids=lambda e: e.problem.id)
async def test_real_problem_plays_through_by_its_structure(settings, entry):
    app, model = app_for(settings, entry)
    problem, ref = entry.problem, entry.reference
    async with client_for(app) as client:
        opening = parse_sse((await client.post("/v1/tutor/sessions", json=start_body(entry))).text)
        assert completed(opening)["awaiting"]["kind"] == "choice"  # 教学检查点
        events = await turn(client, {"type": "command", "command": "i_solved_it"})
        awaiting = completed(events)["awaiting"]

        kind = awaiting["kind"]
        if ref.kind == "choice":
            # 选择题：等的是选项，就是题目的选项
            assert kind == "choice"
            assert [(c["key"], c["text"]) for c in awaiting["choices"]] == [
                (o.key, o.text) for o in problem.options
            ]
            other = next(o.key for o in problem.options if o.key != ref.value)
            wrong_input = {"type": "choice", "key": other}
            right_input = {"type": "choice", "key": ref.value}
        elif kind == "number":
            wrong_input = {"type": "number", "value": wrong_value(ref.value)}
            right_input = {"type": "number", "value": as_typed(ref.value)}
        else:
            # 答案是式子：等的是一句话（式子）
            assert ref.kind == "expression" and kind == "text"
            wrong_input = {"type": "text", "text": wrong_value(ref.value)}
            right_input = {"type": "text", "text": as_typed(ref.value)}
        if ref.kind == "number":
            assert kind == "number"  # 答案是一个数：数字输入框，不是文字
        wrong = await turn(client, wrong_input)
        wrong_awaiting = kind

        # 答错：对错标在作答上（珊瑚橙），再有一段针对性的话（老师的话），不揭晓答案，还在等同样的输入
        shown = blocks(wrong)
        assert shown and shown[0]["type"] == "verdict" and shown[0]["verdict"] == "incorrect"
        assert any(b["type"] == "text" for b in shown[1:])
        assert all(b["type"] != "feedback" for b in shown)
        assert completed(wrong)["awaiting"]["kind"] == wrong_awaiting
        assert completed(wrong).get("outcome") is None

        # 答对：走完，结果里 solved
        done = await turn(client, right_input)
        outcome = completed(done)["outcome"]
        assert outcome["solved"] is True

    # 带配图的题：备课时模型收到的是带图的消息
    plan_request = next(r for r in model.requests if "教研分析" in r.messages[0].content)
    assert any(m.has_images for m in plan_request.messages) == bool(problem.figures)
