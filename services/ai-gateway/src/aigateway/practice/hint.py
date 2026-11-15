"""练习里的提示：「给我一个提示」（docs/tech/ai-protocol.md 4.11）。

提示只依赖题目本身，所以同一道题同一级的提示缓存起来，谁来要都一样，不需要讲题会话。
生成时参考题库的标准答案和解析（让提示是对的），响应里不带它们；生成之后程序再查一遍有没有漏出答案，
漏了就让模型重写一次。没配置模型、模型超时或出错、提示没过检查、这个客户端今天生成的次数用完了，
都给一条通用提示，不报错：学生照常能用，只是没那么贴题。
"""

from __future__ import annotations

import asyncio
import logging
import re
from collections import Counter, OrderedDict
from collections.abc import Callable, Iterable
from dataclasses import dataclass, replace
from datetime import date

from pydantic import BaseModel, Field

from ..bank import BankEntry
from ..content import KnowledgePoint
from ..education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from ..education.policy import LEARNING_RULES
from ..harness import Harness, Skill, SkillError
from ..harness.models.base import ChatMessage, ModelUnavailableError, Tier
from ..protocol.base import Subject
from ..protocol.practice import HintResponse
from ..tutor.prompts import SUBJECT_NAMES
from .service import PracticeService, UnknownProblem

log = logging.getLogger(__name__)

LEVELS = {
    1: "L1 方向：只告诉学生这道题往哪个方向想（用到哪个知识点、哪个关系、哪种方法），"
    "一到两句话，不超过 50 个字，不写任何计算过程和数值结果。",
    2: "L2 关键一步：点出解这道题最关键的一步（先求什么、设什么、连哪条线），"
    "可以写出式子的样子，但不写这一步算出来的结果，更不写最终答案，不超过 90 个字。",
}

INSTRUCTIONS = """\
你是初中数学老师。学生在做练习时点了「给我一个提示」，请写一条提示，让他自己继续想下去。
你会看到题目，以及只给你看的参考答案和解析（让你的提示是对的）。
要求：
1. 只引导，不代做：绝对不能写出最终答案，也不能写出选择题的正确选项（不写"选 B"、"答案是"、"应选"），不写关键步骤算出来的结果。
2. 提示要贴这道题：点到这道题的具体条件或关系，不要写放之四海皆准的套话。
3. 字数按要求，亲切、简短，像老师在旁边点拨一句；数学式子写成 LaTeX 放在 $...$ 中。
4. 只输出 JSON：{"hint": "提示的文字"}。"""


class HintResult(BaseModel):
    hint: str = Field(min_length=2, max_length=200)


@dataclass(frozen=True)
class HintInput:
    stem: str
    options: tuple[tuple[str, str], ...]
    answer_label: str
    analysis: str | None
    level: int
    # 上一条漏了答案、要重写时，把原因告诉模型
    note: str = ""


def _messages(data: HintInput) -> list[ChatMessage]:
    parts = [f"题目：\n{data.stem}"]
    if data.options:
        parts.append("选项：\n" + "\n".join(f"{k.upper()}. {t}" for k, t in data.options))
    parts.append(f"参考答案（只给你看，提示里不能出现）：{data.answer_label}")
    if data.analysis:
        parts.append(f"参考解析（只给你看，提示里不能出现结果）：\n{data.analysis}")
    parts.append(f"这次要写的：{LEVELS[data.level]}")
    if data.note:
        parts.append(data.note)
    return [ChatMessage.user("\n\n".join(parts))]


HINT_SKILL = Skill[HintInput, HintResult](
    policies=(LEARNING_RULES,),
    name="practice.hint",
    tier=Tier.light,
    instructions=INSTRUCTIONS,
    build_messages=_messages,
    output=HintResult,
    temperature=0.4,
    max_tokens=800,
    max_steps=2,  # 第一次输出不合格式时，再改一次
)

# 别的科目的题（按需出的选择题）：同一个技能，只把"数学老师"换成这一科的老师；数学的提示和以前一字不差
_SUBJECT_HINT_SKILLS = {
    subject: replace(
        HINT_SKILL, instructions=INSTRUCTIONS.replace("初中数学老师", f"初中{name}老师")
    )
    for subject, name in SUBJECT_NAMES.items()
    if subject is not Subject.math
}


def hint_skill(subject: Subject) -> Skill[HintInput, HintResult]:
    return _SUBJECT_HINT_SKILLS.get(subject, HINT_SKILL)


# "选 B"、"答案是 C"、"应选 A" 这类把选项说破的写法
_LETTER_ANSWER = re.compile(
    r"(?:应该选|应选|选择|选|答案|正确选项|正确答案|正确的是)\s*[是为:：]?\s*[A-Da-d](?![A-Za-z])"
)
_CLAIMS_ANSWER = ("答案是", "答案为", "正确答案", "正确选项", "应选", "应该选")
_LEAK_GUARD = AnswerLeakGuard()
_COMPACT = re.compile(r"[\s$]+")


def leaks_answer(hint: str, entry: BankEntry) -> bool:
    """提示里有没有漏出标准答案（宁可错杀，漏出去的话学生这一题就废了）。"""
    reference = entry.reference
    if reference is None:
        return False
    if any(word in hint for word in _CLAIMS_ANSWER) or _LETTER_ANSWER.search(hint):
        return True
    if reference.kind == "choice":
        # 选择题：把正确选项的内容原样写出来也算漏（数字选项在题目里本来就有，不查）
        key = reference.value.strip().lower()
        text = next((o.text for o in entry.problem.options if o.key.lower() == key), "")
        compact = _COMPACT.sub("", text)
        return len(compact) >= 4 and compact in _COMPACT.sub("", hint)
    stem = entry.problem.stem
    ctx = GuardContext(
        protected=[ProtectedAnswer("final", (reference.value,))],
        # 题干里的数不算漏；"x-10" 里的 10 要当成 10，不是 -10，所以把减号去掉的写法也放进去
        public_text=f"{stem} {stem.replace('-', ' ')}",
    )
    return _LEAK_GUARD.check(hint, ctx).action != "allow"


def fallback_hint(level: int, names: list[str], subject: Subject = Subject.math) -> str:
    """通用提示：不依赖模型，也不可能漏答案。别的科目的题都是选择题，和客户端模拟服务的两句一样。"""
    if subject is not Subject.math:
        if level == 1:
            return "先读懂题目问的是什么，再把每个选项和课本里学过的内容对一对。"
        return "先把明显说错的选项排除掉，再在剩下的选项里比较。"
    topic = "、".join(f"「{n}」" for n in names[:2])
    if level == 1:
        if topic:
            return f"想想这道题考的是{topic}：先回忆它的定义和常用方法，再看题目给了哪些条件。"
        return "先把题目里的已知条件和要求的量分别圈出来，再想想它们之间有什么关系。"
    if topic:
        return f"把已知条件一条一条写出来，看看哪一条能直接用上{topic}里学过的结论；先求出一个中间量，再往下走。"
    return "把已知条件一条一条写出来，先求出一个中间量，再往下走，别一步想到答案。"


class HintService:
    def __init__(
        self,
        practice: PracticeService,
        harness: Harness,
        points: Iterable[KnowledgePoint],
        *,
        daily_cap: int = 0,
        timeout_s: float = 8.0,
        cache_size: int = 2000,
        today: Callable[[], date] = date.today,
    ) -> None:
        self._practice = practice
        self._harness = harness
        self._names = {p.id: p.name for p in points}
        self._daily_cap = daily_cap
        self._timeout_s = timeout_s
        self._cache_size = cache_size
        self._today = today
        self._cache: OrderedDict[tuple[str, int], str] = OrderedDict()
        self._inflight: dict[tuple[str, int], asyncio.Task[str | None]] = {}
        self._used: Counter[tuple[str, date]] = Counter()
        self._stats: Counter[str] = Counter()

    def stats(self) -> dict[str, int]:
        """运营用的计数（/v1/admin/status）：生成了几条、缓存命中、给了通用提示、拦下几条漏答案的。"""
        return {
            key: self._stats[key]
            for key in ("generated", "cache_hits", "fallback", "leaks_blocked", "errors")
        }

    async def hint(self, problem_id: str, level: int, *, client: str = "") -> HintResponse:
        entry = self._practice.entry(problem_id)
        if entry is None:
            raise UnknownProblem(problem_id)
        key = (problem_id, level)
        cached = self._cache.get(key)
        if cached is not None:
            self._cache.move_to_end(key)
            self._stats["cache_hits"] += 1
            return HintResponse(level=level, hint=cached, ai=True)

        text = await self._generate_once(entry, key, client)
        if text is None:
            self._stats["fallback"] += 1
            names = [self._names[k] for k in entry.problem.knowledge_point_ids if k in self._names]
            return HintResponse(
                level=level, hint=fallback_hint(level, names, entry.problem.subject), ai=False
            )
        return HintResponse(level=level, hint=text, ai=True)

    async def _generate_once(
        self, entry: BankEntry, key: tuple[str, int], client: str
    ) -> str | None:
        """同一道题同一级同时来了几个请求，只调一次模型；这个调用不会因为某个学生断开而取消。"""
        task = self._inflight.get(key)
        if task is None:
            if not self._harness.available(Tier.light) or self._over_cap(client):
                return None
            task = asyncio.ensure_future(self._generate(entry, key[1]))
            self._inflight[key] = task
            task.add_done_callback(lambda _: self._inflight.pop(key, None))
        text = await asyncio.shield(task)
        if text is not None:
            self._remember(key, text)
        return text

    def _over_cap(self, client: str) -> bool:
        if self._daily_cap <= 0:
            return False
        today = self._today()
        for old in [k for k in self._used if k[1] != today]:
            del self._used[old]  # 只留今天的计数，别让字典一直长
        if self._used[(client, today)] >= self._daily_cap:
            return True
        self._used[(client, today)] += 1
        return False

    def _remember(self, key: tuple[str, int], text: str) -> None:
        self._cache[key] = text
        self._cache.move_to_end(key)
        while len(self._cache) > self._cache_size:
            self._cache.popitem(last=False)

    async def _generate(self, entry: BankEntry, level: int) -> str | None:
        reference = entry.reference
        if reference is None:
            return None
        data = HintInput(
            stem=entry.problem.stem,
            options=tuple((o.key, o.text) for o in entry.problem.options),
            answer_label=_label(entry),
            analysis=reference.analysis,
            level=level,
        )
        try:
            async with asyncio.timeout(self._timeout_s):
                skill = hint_skill(entry.problem.subject)
                for attempt in range(2):
                    result = await self._harness.run(skill, data)
                    hint = result.hint.strip()
                    if not leaks_answer(hint, entry):
                        self._stats["generated"] += 1
                        return hint
                    self._stats["leaks_blocked"] += 1
                    log.info(
                        "hint leaked the answer for %s (attempt %d)", entry.problem.id, attempt
                    )
                    data = replace(
                        data,
                        note="注意：上一条提示里写出了答案或结果。这次只指方向，不要写任何结果。",
                    )
        except (TimeoutError, SkillError, ModelUnavailableError) as error:
            self._stats["errors"] += 1
            log.info("hint for %s fell back: %r", entry.problem.id, error)
        except Exception:  # 提示出什么岔子都不能让学生看到报错：给通用提示
            self._stats["errors"] += 1
            log.exception("hint for %s failed", entry.problem.id)
        return None


def _label(entry: BankEntry) -> str:
    """给模型看的标准答案：选择题是"B. 选项内容"，其他是式子。"""
    reference = entry.reference
    assert reference is not None
    if reference.kind == "choice":
        key = reference.value.strip().lower()
        text = next((o.text for o in entry.problem.options if o.key.lower() == key), "")
        return f"{key.upper()}. {text}".strip()
    return reference.value
