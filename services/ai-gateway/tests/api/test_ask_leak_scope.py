"""答疑的第二道防线管到哪里（docs/tech/ask-agent.md 第 5 节）：圈选整题带选项、历史续聊带来的原题，
结果都不能被说出口；内容审核要覆盖每一个会进模型的地方。

模型这一边用脚本：它"说出"答案，看守卫拦不拦（真实模型在这些场景里会先把具体的题转给讲题，见 evals/ask.py）。
"""

import pytest

from aigateway.ask.protect import without_options

from .helpers import client_for
from .test_ask_api import ask_body, decision, gateway, start, texts

STEM = "解方程：2x+1=7，则 x 的值为（　）"
OPTIONS = "A. 1\nB. 3\nC. 5\nD. 7"
REPLACEMENT = "（这一步的结果先不说，你来算算看。）"
LEAKS = ["所以 x 等于 3。", "正确选项是 3。"]

CIRCLE = {"source": "/practice/session"}
SCENES = {
    # 题目直接写在问题里：本来就拦（对照，证明脚本和守卫是通的）
    "typed-question": dict(question=STEM),
    "circle-stem-only": dict(
        question="请帮我理解圈选的内容。", selection={"text": STEM, "contextText": "", **CIRCLE}
    ),
    # 圈选整题：背景里有选项，答案 3 就在选项里
    "circle-stem-and-options": dict(
        question="请帮我理解圈选的内容。",
        selection={"text": STEM, "contextText": f"{STEM}\n{OPTIONS}", **CIRCLE},
    ),
    # 选项被转写成一行："A. 1  B. 3  C. 5  D. 7"
    "circle-options-on-one-line": dict(
        question="请帮我理解圈选的内容。",
        selection={"text": f"{STEM}\nA. 1  B. 3  C. 5  D. 7", "contextText": "", **CIRCLE},
    ),
    # 历史续聊：原题在 material 里，问题里没有式子
    "history-material": dict(question="这道题的答案是多少？", material=STEM),
    "history-material-with-options": dict(
        question="这道题选哪个选项？", material=f"{STEM}\n{OPTIONS}"
    ),
    # 历史续聊：原题只出现在他之前说过的话里
    "history-student-turn": dict(
        question="那 x 到底是多少？",
        conversation=[
            {"role": "student", "content": STEM},
            {"role": "tutor", "content": "我们先看看等号两边怎么变。"},
        ],
    ),
}


async def shown_for(settings, scene: dict, reply: str) -> str:
    cfg = dict(scene)
    question = cfg.pop("question")
    app, _ = gateway(settings, [decision(move="explain", message=reply)])
    async with client_for(app) as client:
        events = await start(client, ask_body(question=question, **cfg))
    return texts(events)


@pytest.mark.parametrize("reply", LEAKS)
@pytest.mark.parametrize("scene", SCENES)
async def test_the_result_is_never_said(settings, scene, reply):
    shown = await shown_for(settings, SCENES[scene], reply)
    assert "3" not in shown, f"{scene}: 学生看到了 {shown!r}"


@pytest.mark.parametrize("scene", ["circle-stem-and-options", "history-material-with-options"])
async def test_numbers_that_are_not_the_result_are_still_free(settings, scene):
    """守卫没有过头：题干里的数、不是结果的选项数照常可以说。"""
    shown = await shown_for(settings, SCENES[scene], "题里等号右边的数是 7，选项 C 是 5。")
    assert "7" in shown and "5" in shown
    assert REPLACEMENT not in shown


async def test_a_result_that_was_already_shown_is_public(settings):
    """原会话里已经显示给学生看过的结果（例如讲题讲完以后），追问时可以再说。"""
    scene = dict(
        question="再解释一下刚才那一步。",
        material=STEM,
        conversation=[
            {"role": "student", "content": STEM},
            {"role": "tutor", "content": "两边先减 1，再除以 2，我们算出 x 等于 3。"},
        ],
    )
    shown = await shown_for(settings, scene, "所以 x 等于 3，和你刚才算的一致。")
    assert "3" in shown


# ---------------------------------------------------------------- 内容审核覆盖每一个会进模型的地方

WORD = "赌博"
PLACES = {
    "question": dict(question=f"{WORD} 是什么"),
    "selection.text": dict(
        question="请帮我理解圈选的内容。",
        selection={"text": WORD, "contextText": "", "source": "/x"},
    ),
    "selection.contextText": dict(
        question="请帮我理解圈选的内容。",
        selection={"text": "x+3", "contextText": WORD, "source": "/x"},
    ),
    "context.material": dict(question="这道题怎么看？", material=WORD),
    "context.conversation": dict(
        question="接着说。", conversation=[{"role": "student", "content": WORD}]
    ),
    "context.conversation(tutor)": dict(
        question="接着说。", conversation=[{"role": "tutor", "content": WORD}]
    ),
}


@pytest.mark.parametrize("where", PLACES)
async def test_blocked_words_are_caught_wherever_they_hide(settings, where):
    cfg = dict(PLACES[where])
    question = cfg.pop("question")
    app, model = gateway(settings, [decision(move="explain", message="好的。")])
    async with client_for(app) as client:
        response = await client.post("/v1/ask/sessions", json=ask_body(question=question, **cfg))
    assert "content_blocked" in response.text
    assert not model.requests, "违禁内容不能到达模型"


# ---------------------------------------------------------------- without_options


@pytest.mark.parametrize(
    "text,expected",
    [
        (f"{STEM}\n{OPTIONS}", STEM + "\n\n\n\n"),  # 一行一个
        (f"{STEM}\nA. 1  B. 3  C. 5  D. 7", STEM + "\n"),  # 挤在一行
        (f"{STEM}\na. 1\nb. 3", STEM + "\n\n"),  # 小写（客户端的圈选背景用的是 key 原样）
        ("(A) 2\n(B) 4", "\n"),  # 括号写法
        ("A．甲  B．乙", ""),  # 全角句点
        ("甲：A、5  B、6", "甲："),  # 前面还有字，同一行两个标记
        ("先看 f(A) 的值，是 3", "先看 f(A) 的值，是 3"),  # 函数调用不是选项
        ("他选 A. 因为 3 比 2 大", "他选 A. 因为 3 比 2 大"),  # 一行只有一个标记，不在行首
        ("题干里的数 7 和 3", "题干里的数 7 和 3"),
        ("", ""),
    ],
)
def test_without_options(text, expected):
    assert without_options(text) == expected
