"""带练测试的共用件：题目、教研分析（备课结果）、Agent 决定、带脚本假模型的网关。

脚本假模型按系统指令里的关键词分流，各技能各拿各的回复：
备课 PLAN_KEY、独立解题 SOLVE_KEY、回合决策 DECIDE_KEY、提示 HINT_KEY、收尾 WRAPUP_KEY、文字核对 CHECK_KEY、板书讲解 EXPLAIN_KEY。
"""

from __future__ import annotations

import copy
import json
from typing import Any

from aigateway.harness.models import ModelRouter, ScriptedModel, ScriptedReply, Tier
from aigateway.main import create_app

PLAN_KEY = "教研分析"
SOLVE_KEY = "独立解出"
DECIDE_KEY = "一对一带一个学生"
HINT_KEY = "点了「给我提示」"
WRAPUP_KEY = "为这次讲题收尾"
CHECK_KEY = "核对学生对这一问的回答"
EXPLAIN_KEY = "在黑板前"

DISCOUNT = {
    "id": "demo-discount",
    "stem": "某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\\%$。求该商品的标价是多少元？",
}

SHIRT = {
    "id": "prb_shirt",
    "type": "solve",
    "grade": "grade7",
    "stem": "一件衬衫按标价打八折后卖 128 元，这件衬衫的标价是多少元？",
}

ABS = {
    "id": "prb_abs",
    "type": "choice",
    "grade": "grade7",
    "stem": "下列各数中，绝对值最小的数是（　　）",
    "options": [
        {"key": "a", "text": "-5"},
        {"key": "b", "text": "$\\frac{1}{2}$"},
        {"key": "c", "text": "-1"},
        {"key": "d", "text": "$\\sqrt{2}$"},
    ],
}

SHIRT_PLAN: dict[str, Any] = {
    "final_answer": "标价是 160 元",
    "answers": [{"kind": "number", "value": "160", "unit": "元"}],
    "figure_facts": "",
    "misconceptions": [
        {
            "id": "m1",
            "description": "把八折用在了售价上，用 128×0.8 去算标价",
            "cause": "method",
            "signals": ["102.4"],
            "feedback": "128 已经是打完八折的价格，不能再乘 0.8。",
            "repair": "先问清 128 是谁的八折",
        },
        {
            "id": "m2",
            "description": "以为八折是便宜了 80%",
            "cause": "concept",
            "signals": ["640"],
            "feedback": "八折是按标价的 80% 卖，不是便宜 80%。",
            "repair": "用 100 元打八折的例子对比",
        },
    ],
    "steps": [
        {
            "phase": "strategy",
            "question": "打八折是按标价的多少来卖？",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [
                    {"key": "a", "text": "标价的 80%"},
                    {"key": "b", "text": "标价的 20%"},
                    {"key": "c", "text": "售价的 80%"},
                ],
            },
            "hints": ["想想“八折”的意思", "八折就是十分之八"],
            "mistakes": [
                {"answer": "b", "feedback": "便宜了 20%，卖的是 80%。", "misconception": "m2"}
            ],
            "on_correct": "对，八折就是按标价的 80% 卖。",
        },
        {
            "phase": "solve",
            "question": "设标价为 $x$ 元，八折后的售价用 $x$ 怎么表示？写出 $x$ 前面的系数。",
            "answer": {"kind": "number", "value": "0.8"},
            "hints": ["售价 = 标价 × 折扣", "八折就是 ×0.8"],
            "mistakes": [],
            "on_correct": "对，售价是 $0.8x$ 元。",
        },
    ],
    "final_hints": [
        "售价和标价是什么关系？",
        "列出方程 $0.8x=128$",
        "解方程求 $x$",
        "标价是 160 元",
    ],
    "summary_title": "已知折后价求标价",
    "method_points": ["折后价 = 标价 × 折扣", "已知折后价，用除法或列方程求标价"],
    "knowledge_point_ids": ["m7a-linear-eq-app"],
    "variant": {
        "answer": {"kind": "number", "value": "200", "unit": "元"},
        "options": [],
        "stem": "一双鞋按标价打九折后卖 180 元，这双鞋的标价是多少元？",
        "question": "这双鞋的标价是多少元？",
        "solution_steps": ["设标价为 $x$ 元", "$0.9x=180$", "$x=200$"],
    },
}

ABS_PLAN: dict[str, Any] = {
    "final_answer": "选 B，绝对值最小的数是 $\\frac{1}{2}$",
    "answers": [{"kind": "choice", "value": "b"}],
    "figure_facts": "",
    "misconceptions": [
        {
            "id": "m1",
            "description": "把“绝对值最小”当成“数最小”",
            "cause": "concept",
            "signals": ["a"],
            "feedback": "-5 是四个数里最小的数，但题目比的是绝对值，也就是离原点的距离。",
            "repair": "先让他算 |-5|，再和别的数的绝对值比",
        },
        {
            "id": "m2",
            "description": "以为负数的绝对值还是负数",
            "cause": "concept",
            "signals": ["c"],
            "feedback": "绝对值是距离，不会是负的。",
            "repair": "在数轴上量距离",
        },
    ],
    "steps": [
        {
            "phase": "strategy",
            "question": "绝对值表示数轴上的点到哪里的距离？",
            "answer": {
                "kind": "choice",
                "value": "a",
                "choices": [
                    {"key": "a", "text": "原点"},
                    {"key": "b", "text": "-1"},
                    {"key": "c", "text": "最小的那个数"},
                ],
            },
            "hints": ["想想绝对值的定义", "是到 0 的距离"],
            "mistakes": [],
            "on_correct": "对，绝对值是到原点的距离。",
        },
        {
            "phase": "solve",
            "question": "$|-5|$ 等于多少？",
            "answer": {"kind": "number", "value": "5"},
            "hints": ["-5 到 0 有几个单位", "距离是正的"],
            "mistakes": [{"answer": "-5", "feedback": "距离不会是负的。", "misconception": "m2"}],
            "on_correct": "对，|-5|=5，反而是四个里最大的。",
        },
    ],
    "final_hints": [
        "先把每个数的绝对值算出来",
        "再比较这些绝对值的大小",
        "离原点最近的数绝对值最小",
    ],
    "summary_title": "比较绝对值的大小",
    "method_points": ["绝对值是到原点的距离", "先算出绝对值再比较"],
    "knowledge_point_ids": [],
    "variant": {
        "answer": {"kind": "choice", "value": "a"},
        "options": ["$-\\frac{1}{3}$", "-2", "3", "-4"],
        "stem": "下列各数中，绝对值最小的数是（　　）",
        "question": "先算出各选项的绝对值，再找出最小的。",
        "solution_steps": ["$|-\\frac{1}{3}|=\\frac{1}{3}$", "其余的绝对值都比 $\\frac{1}{3}$ 大"],
    },
}


def plan(base: dict[str, Any] | None = None, **changes: Any) -> dict[str, Any]:
    result = copy.deepcopy(base or SHIRT_PLAN)
    result.update(changes)
    return result


def decision(
    resource: str | None = None,
    *,
    move: str = "diagnose",
    question: dict | None = None,
    message: str = "",
    read: dict | None = None,
    ack: str = "",
    diagnosis: dict | None = None,
    reason: str = "依据作答",
) -> str:
    return json.dumps(
        {
            "read": read,
            "ack": ack,
            "diagnosis": diagnosis,
            "move": move,
            "resource_id": None if question else resource,
            "question": question,
            "message": message,
            "reason": reason,
        },
        ensure_ascii=False,
    )


def body(
    session_id: str = "s1",
    problem: dict | None = None,
    *,
    attempt: dict | None = None,
    strictness: str = "standard",
    **context: Any,
) -> dict[str, Any]:
    return {
        "sessionId": session_id,
        "problem": problem or DISCOUNT,
        "context": {
            "grade": "grade7",
            "textbook": "pep",
            "hintStrictness": strictness,
            "teachingPolicyVersion": 1,
            **({"initialAttempt": attempt} if attempt else {}),
            **context,
        },
    }


def _replies(items, wrap) -> list[ScriptedReply | str]:
    return [item if isinstance(item, ScriptedReply) else wrap(item) for item in items]


def gateway(
    settings,
    *,
    decide=(),
    hints=(),
    wrapups=(),
    checks=(),
    explains=(),
    plans=(),
    solve: str | None = None,
    light: bool = True,
):
    """带脚本假模型的网关。plans 有内容才配 reasoning 档（现场备课）；light=False 时没有轻档模型。"""
    routes: dict = {}
    light_model = ScriptedModel(
        {
            DECIDE_KEY: _replies(decide, lambda d: d if isinstance(d, str) else json.dumps(d)),
            HINT_KEY: _replies(hints, lambda h: json.dumps({"hint": h}, ensure_ascii=False)),
            WRAPUP_KEY: _replies(wrapups, lambda w: json.dumps(w, ensure_ascii=False)),
            CHECK_KEY: _replies(checks, lambda c: json.dumps(c, ensure_ascii=False)),
            EXPLAIN_KEY: _replies(
                explains, lambda e: e if isinstance(e, str) else json.dumps(e, ensure_ascii=False)
            ),
        },
        name="test:light",
    )
    if light:
        routes[Tier.light] = [light_model]
    reasoning = None
    if plans:
        solved = solve if solve is not None else None
        reasoning = ScriptedModel(
            {
                PLAN_KEY: _replies(plans, lambda p: json.dumps(p, ensure_ascii=False)),
                SOLVE_KEY: (
                    [
                        json.dumps(
                            {"final_answer": "答案", "final_value": solved}, ensure_ascii=False
                        )
                    ]
                    if solved is not None
                    else []
                ),
            },
            name="test:reasoning",
        )
        routes[Tier.reasoning] = [reasoning]
    app = create_app(settings, router=ModelRouter(routes))
    return app, light_model, reasoning
