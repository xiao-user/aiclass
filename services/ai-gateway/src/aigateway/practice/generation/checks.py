"""把模板出的一道题排成填空或选择题，再过程序那几层核验（docs/tech/ai-item-generation.md 3.2）。

程序层（不调模型）：
- structure：字段齐全、答题位置在、$ 成对、选项 3～4 个且不重复、题干没有写出答案
- program：用同一个种子重出一遍（模板是确定的），答案读得回来、等于模板算的值；选择题每个选项都验：恰好一个对
- faithful：措辞改写以后，公式段一字不差、公式外面的数一个不多一个不少，答题位置还在
- dedupe：和题库（识题检索同一套规则）、题池、这一批里已经收的题都不重复
- safety：审核词表；应用题的情境在模板的白名单里

每层返回没过的原因（空 = 过了）。模型那一层（独立求解）在 pipeline.py。
"""

from __future__ import annotations

import json
import random
from dataclasses import dataclass

import sympy

from ...bank import Reference
from ...bank.search import LocalQuestionBank
from ...education.guards import GuardContext, KeywordModeration
from ...harness.tools.mathtools import MathError, to_expr
from ..judge import judge
from ..skill_tags import chapter_of
from .models import (
    BLANK,
    CHOICE_BLANK,
    FILL_BLANK,
    OPTION_KEYS,
    Draft,
    ItemModel,
    Kind,
    math_segments,
    numbers_in,
)

_MODERATION = KeywordModeration()


@dataclass(frozen=True)
class Candidate:
    """一道排好的题（还没核验完）。"""

    model: ItemModel
    seed: int
    kind: Kind
    draft: Draft
    template_stem: str  # 模板原句（答题位置已经换好）
    stem: str  # 最终题干：改写过的，或者模板原句
    options: tuple[tuple[str, str], ...]  # (key, 文字)
    answer_kind: str  # choice | number | expression
    answer_value: str
    analysis: str

    @property
    def key(self) -> str:
        """同一个模板、同一组参数、同一种题型是同一道题（换了措辞也算）。"""
        params = json.dumps(self.draft.params, ensure_ascii=False, sort_keys=True, default=str)
        return f"{self.model.id}|{params}|{self.kind}"

    def with_stem(self, stem: str) -> Candidate:
        return Candidate(
            self.model,
            self.seed,
            self.kind,
            self.draft,
            self.template_stem,
            stem,
            self.options,
            self.answer_kind,
            self.answer_value,
            self.analysis,
        )


def _same_value(a: sympy.Expr, b: sympy.Expr) -> bool:
    return sympy.simplify(a - b) == 0


def render(model: ItemModel, seed: int, kind: Kind) -> Candidate | None:
    """按种子出题，排成填空或选择。排不成（选项类出填空、值类凑不够 3 个干扰项）返回 None。"""
    draft = model.draft(seed)
    if kind == "fill":
        stem = draft.stem.replace(BLANK, FILL_BLANK)
    else:  # 选择题的答题括号前后不留空格："共有（　　）条"
        stem = draft.stem.replace(f" {BLANK} ", BLANK).replace(f" {BLANK}", BLANK)
        stem = stem.replace(BLANK, CHOICE_BLANK)
    analysis = "；".join(draft.solution) + "。"
    if draft.options:
        if kind != "choice":
            return None
        options = list(draft.options)
        random.Random(f"{model.id}:{seed}:options").shuffle(options)
        keyed = tuple(zip(OPTION_KEYS, (o.text for o in options), strict=False))
        answer = next(OPTION_KEYS[i] for i, o in enumerate(options) if o.correct)
        return Candidate(model, seed, kind, draft, stem, stem, keyed, "choice", answer, analysis)
    if draft.answer is None:
        return None
    if kind == "fill":
        value = draft.show(draft.answer)
        return Candidate(
            model, seed, kind, draft, stem, stem, (), draft.answer_kind, value, analysis
        )
    # 值类出选择题：答案 + 前 3 个和答案、彼此都不相等的干扰项（模板按易错的重要程度排序）
    picked: list[sympy.Expr] = []
    for wrong in draft.distractors.values():
        shown = draft.show(wrong)
        if _same_value(wrong, draft.answer) or shown == draft.show(draft.answer):
            continue
        if any(_same_value(wrong, p) or shown == draft.show(p) for p in picked):
            continue
        picked.append(wrong)
        if len(picked) == 3:
            break
    if len(picked) < 3:
        return None
    values = [draft.answer, *picked]
    random.Random(f"{model.id}:{seed}:options").shuffle(values)
    keyed = tuple((OPTION_KEYS[i], f"${draft.show(v)}$") for i, v in enumerate(values))
    answer = next(OPTION_KEYS[i] for i, v in enumerate(values) if v is draft.answer)
    return Candidate(model, seed, kind, draft, stem, stem, keyed, "choice", answer, analysis)


# ---------------------------------------------------------------- 程序层


def _bare(text: str) -> str:
    return text.replace("$", "").replace(" ", "")


def check_structure(c: Candidate) -> list[str]:
    problems: list[str] = []
    blank = FILL_BLANK if c.kind == "fill" else CHOICE_BLANK
    if not c.stem.strip() or c.stem.count(blank) != 1:
        problems.append("答题位置不对")
    for name, text in (
        ("题干", c.stem),
        ("解析", c.analysis),
        *((f"选项{k}", t) for k, t in c.options),
    ):
        if text.count("$") % 2:
            problems.append(f"{name}的 $ 不成对")
    if c.kind == "fill":
        if c.options or c.answer_kind not in ("number", "expression"):
            problems.append("填空题不该有选项")
        answer = _bare(c.answer_value)
        stem = _bare(c.stem)
        explicit = f"={answer}" in stem
        if explicit or (len(answer) >= 3 and not answer.lstrip("-").isdigit() and answer in stem):
            problems.append("题干里写出了答案")
    else:
        texts = [t for _, t in c.options]
        if not 3 <= len(texts) <= 4 or len(set(texts)) != len(texts):
            problems.append("选项要 3～4 个、不重复")
        if c.answer_kind != "choice" or c.answer_value not in {k for k, _ in c.options}:
            problems.append("答案不在选项里")
        correct = dict(c.options).get(c.answer_value, "")
        if len(_bare(correct)) >= 3 and _bare(correct) in _bare(c.stem):
            problems.append("题干里写出了正确选项")
    return problems


def check_program(c: Candidate) -> list[str]:
    problems: list[str] = []
    again = c.model.draft(c.seed)
    if again.stem != c.draft.stem or dict(again.params) != dict(c.draft.params):
        problems.append("同一个种子出的题不一样（模板不是确定的）")
    if c.kind == "fill":
        assert c.draft.answer is not None
        # 存下来的答案写法要读得回来，而且等于模板算的值：用判学生的同一个判分函数
        if not judge(Reference(c.answer_kind, c.answer_value), sympy.sstr(c.draft.answer)):  # type: ignore[arg-type]
            problems.append(f"答案写法 {c.answer_value} 读回来不等于 {c.draft.answer}")
        return problems
    if c.draft.options:
        flags = {o.text: o.correct for o in c.draft.options}
        if sum(flags.values()) != 1:
            problems.append("选项类的题要恰好一个正确选项")
        if c.model.check is not None:
            for text, correct in flags.items():
                if c.model.check(c.draft.params, text) != correct:
                    problems.append(f"程序判选项「{text}」和模板标的不一致")
        return problems
    # 值类选择题：每个选项都读回来算一遍，恰好一个等于答案、彼此不相等
    assert c.draft.answer is not None
    values: list[sympy.Expr] = []
    for _, text in c.options:
        try:
            values.append(to_expr(text))
        except MathError:
            problems.append(f"选项 {text} 读不回来")
            return problems
    hits = [i for i, v in enumerate(values) if _same_value(v, c.draft.answer)]
    if len(hits) != 1 or c.options[hits[0]][0] != c.answer_value:
        problems.append("选项里等于答案的不是恰好一个，或者不是答案键那一个")
    for i in range(len(values)):
        for j in range(i + 1, len(values)):
            if _same_value(values[i], values[j]):
                problems.append(f"选项 {c.options[i][0]} 和 {c.options[j][0]} 相等")
    return problems


def check_faithful(template_stem: str, stem: str, blank: str) -> list[str]:
    """措辞改写不能改题意：公式段一字不差、公式外的数不多不少、答题位置还在、只有一处。"""
    problems: list[str] = []
    if math_segments(stem) != math_segments(template_stem):
        problems.append("公式改了")
    outside = [s for s in (stem, template_stem)]
    plain = [
        "".join(part for i, part in enumerate(text.split("$")) if i % 2 == 0) for text in outside
    ]
    if numbers_in(plain[0]) != numbers_in(plain[1]):
        problems.append("公式外的数改了")
    if stem.count(blank) != 1:
        problems.append("答题位置不对")
    return problems


def check_dedupe(
    c: Candidate, bank: LocalQuestionBank | None, ids: set[str], keys: set[str], candidate_id: str
) -> list[str]:
    problems: list[str] = []
    if candidate_id in ids or c.key in keys:
        problems.append("和题池里的题重复")
    if bank is not None and bank.search(c.stem, [t for _, t in c.options]) is not None:
        problems.append("和题库里的题重复")
    return problems


def check_safety(c: Candidate) -> list[str]:
    problems: list[str] = []
    context = GuardContext()
    for text in (c.stem, c.analysis, *(t for _, t in c.options)):
        if _MODERATION.check(text, context).action != "allow":
            problems.append("没过审核")
            break
    if c.model.contexts and c.draft.context not in c.model.contexts:
        problems.append("应用题的情境不在白名单里")
    if not c.model.contexts and c.draft.context is not None:
        problems.append("模板没有情境白名单，却写了情境")
    return problems


def kps_of(model: ItemModel) -> list[str]:
    """题目算哪几章：主要考的细则所在的章，后面跟用到的细则所在的其他章。"""
    return list(dict.fromkeys([chapter_of(model.skill), *(chapter_of(u) for u in model.uses)]))
