"""别的科目没题时按需出题（docs/tech/multi-subject.md 6.3；ai-protocol.md 4.11「别的科目：没题时 AI 出题」）。

一道题这样来：模型写（技能 `practice.item_write`，reasoning 档，一次写几道）→ 程序查结构、审核词表、去重 →
另一个更强的模型独立做 3 遍（`practice.item_answer`，solve 档，只看题干和选项）都和答案对上 → 再去一次重 →
收进题池（DATA_DIR/practice/generated.jsonl），马上能推。学生拿到的只有全部通过的题。整个网关同时最多
SOLVE_CALLS 个求解调用；做题的模型不可用（限流、超时）先退避重试，还不行记 error、这个细则停下，不算题没过。

排队：`status` 看一章（或一个细则）没做过的题够不够；每个能出题的细则不到 TARGET 道就排进队列（排过的不重复排），
同时最多 CONCURRENCY 个细则在出，一个细则一次最多写 ATTEMPTS 道。

跟着薄弱点出（6.5，2026-11-16）：请求带着学生最近做错的题（`wrong`），这一章里错题所在的细则先排、补到
WEAK_TARGET 道，出题时把这些错题（每个细则最多 MAX_EXAMPLES 道）给模型照着考点出新题；带了这一章的掌握度
就按目标难度定一批的难度。每天最多收 daily 道、写 2 × daily 道
（按服务器本地时间的自然日；重启后从题池文件和出题记录重新数）。每次调模型都有用量记录；收下和丢掉的题
各记一行 `practice_generate` 日志和出题记录（科目、章、细则、结果、原因），不记学生信息。
"""

from __future__ import annotations

import asyncio
import json
import logging
import random
import re
from collections.abc import Awaitable, Callable, Sequence
from dataclasses import dataclass
from datetime import date, datetime, timedelta
from pathlib import Path

from pydantic import BaseModel, Field

from ..bank.entries import RecordAnswer, RecordOption, RecordSource
from ..content import KnowledgePoint, SubjectCatalog, SubjectSkill
from ..education.guards import GuardContext, KeywordModeration
from ..education.policy import LEARNING_RULES
from ..harness import Harness, Skill, SkillError
from ..harness.models.base import ChatMessage, ModelUnavailableError, Tier
from ..harness.tracing import Trace
from ..protocol.base import Grade, ProblemType, Subject
from ..protocol.practice import GenerateBlocker, GenerateRequest, GenerateResponse
from ..tutor.prompts import SUBJECT_NAMES
from .policy import ideal_difficulty
from .pool import (
    MODEL_LAYERS,
    MODEL_TEMPLATE,
    POOL_DATASET,
    GeneratedRecord,
    Verification,
    append_pool,
    pool_id,
)
from .service import PracticeService

log = logging.getLogger(__name__)

NEED = 3  # 开始一组至少要几道没做过的题（客户端的 minGeneratedSet）
TARGET = 6  # 每个细则补到几道没做过的题
WEAK_TARGET = 9  # 学生在这个细则上有错题：补到几道（docs/tech/multi-subject.md 6.5）
MAX_EXAMPLES = 3  # 一个细则出题时最多带几道错题给模型
MAX_FOCUS = 3  # 响应里最多列几道照着出的错题
CONCURRENCY = 3  # 同时最多几个细则在出
ATTEMPTS = 12  # 一个细则一次最多写几道
BATCH = 3  # 一次出题写几道
SOLVER_RUNS = 3  # 独立做几遍：都要和答案一样
# 整个网关同时最多几个求解调用：一道题的 3 遍一起做，别的题排队。2026-11-15 一批 3 道的 9 个求解同时发出，
# 被智谱拒过几次（429 / 1302「已达到速率限制」）；求解只回一个字母（P50 1.2 秒），排队只多几秒
SOLVE_CALLS = 3
RETRY_DELAYS = (2.0, 5.0)  # 求解时模型不可用：隔这么久各重试一次（等的时候不占名额）
COOLDOWN = timedelta(minutes=30)  # 一个细则一道也没出成：歇这么久再排
GENERATE_LOG_FILE = Path("practice") / "generate_log.jsonl"  # 出题记录，相对于 settings.data_dir

OPTION_KEYS = ("a", "b", "c", "d")
LETTERS = "ABCD"
_GRADE_NAMES = {"grade7": "七年级", "grade8": "八年级", "grade9": "九年级"}
_MODERATION = KeywordModeration()
# 题目要自足：要看图、表、听录音的题出不了（客户端没有配图，模型也给不了真的图）
_NEEDS_MEDIA = (
    "如图",
    "下图",
    "上图",
    "图中",
    "见图",
    "右图",
    "左图",
    "下表",
    "上表",
    "表中",
    "听录音",
    "听力",
)
# 这类选项让"恰好一个正确"说不清
_CATCH_ALL = (
    "以上都",
    "以上均",
    "以上说法都",
    "都正确",
    "都不正确",
    "都对",
    "都不对",
    "all of the above",
    "none of the above",
)
_PUNCTUATION = re.compile(r"[\s\W_]+")
_DIGITS = re.compile(r"\d+")


# ---------------------------------------------------------------- 出题


class WrittenItem(BaseModel):
    point: str = Field(
        description="考点（先写，用中文）：这道题考这一课的哪个考点、学生常在哪里混淆，一句话"
    )
    difficulty: int = Field(description="难度：1 基础、2 中等、3 较难（按要求写）")
    stem: str = Field(description="题干：完整、自足，要用到的原文句子或材料直接写进题干；不带选项")
    options: list[str] = Field(description="四个选项的文字，按 A、B、C、D 的顺序，不带字母")
    solution: str = Field(
        description="解析：正确选项为什么对、别的选项错在哪；提到选项时写选项的内容"
    )
    answer: str = Field(description="正确选项的字母（A、B、C、D 之一），最后写")


class WriteResult(BaseModel):
    items: list[WrittenItem] = Field(description="按要求的道数和顺序")


@dataclass(frozen=True)
class Mistake:
    """学生做错过的一道题（题池里的题）：照着它的考点出新题。"""

    id: str
    skill: str
    point: str  # 考点；旧题没有是空的
    stem: str
    options: tuple[str, ...]
    answer: str  # 正确选项的字母


@dataclass(frozen=True)
class WriteInput:
    subject: str  # 「语文」
    edition: str  # 「统编版」
    book: str  # 「初中语文统编版七年级上册」
    chapter: str  # 「七上 第一单元 春、济南的冬天等」
    skill: str  # 「春」
    group: str | None  # 语文的栏目（阅读、课外古诗词诵读……）
    plan: tuple[tuple[int, str], ...]  # 每道题的（难度，正确答案的字母）
    existing: tuple[str, ...]  # 这个细则已有的题干：别重复
    mistakes: tuple[Mistake, ...] = ()  # 学生在这个细则上做错过的题：照着考点出（6.5）


WRITE_INSTRUCTIONS = """\
你是初中老师，给学生出练习用的单项选择题；科目、教材、章节和要出几道在用户消息里。
要求：
1. 先定考点再出题：每道题先想清楚考这一课的哪个考点——考试里真会考、学生常在这里失分或混淆的理解、辨析和运用——写进 point。题干和选项都为这个考点服务，三个错误选项各是学生在这个考点上的一种真实混淆，不凑数。不为出题而出题：不出只考记忆碎片、换个说法就是常识、一眼看得出答案的题。几道题的考点尽量不同，覆盖这一课的主要考点。
2. 只出单项选择题：四个选项，恰好一个正确，另外三个确定错误。不写"以上都对""以上都不对"这类选项，选项之间不重复、不互相包含。
3. 紧扣给定教材里的这一课 / 这一节，考初中生应该掌握的理解和运用；不考冷门细节、页码、插图，不超出初中范围。
4. 事实必须确定无误：拿不准的人名、年代、数据、原文就不要写进题里。题干要自足：要用到的原文句子、材料直接写进题干，不依赖图片、表格和录音。
5. 题干里不能出现答案；解析说明正确选项为什么对、别的选项错在哪，提到选项时写选项的内容，不要只写字母。
6. 按要求的难度和正确答案的字母出题；考法和题干都不要和"已有的题"重复，这几道之间也不要重复。
7. 用户消息里有"学生答错过的题"时，跟着学生的薄弱点出：每道题的考点围绕这些错题的考点（可以是同一个考点的不同侧面），换材料、换问法、换角度，不照抄原题的题干和选项；三个错误选项写学生在这个考点上真会有的混淆。这时不必覆盖这一课的其他考点。
8. 英语题的题干和选项用英文，考点和解析用中文。
9. 每道题按 考点 → 题干 → 选项 → 解析 → 答案 的顺序写，答案最后写。只输出 JSON。"""


def _write_messages(data: WriteInput) -> list[ChatMessage]:
    lines = [
        f"科目：{data.subject}（{data.edition}）" if data.edition else f"科目：{data.subject}",
        f"教材：{data.book}" if data.book else "",
        f"章：{data.chapter}",
        f"这一课 / 这一节：{data.skill}" + (f"（栏目：{data.group}）" if data.group else ""),
        f"要出 {len(data.plan)} 道，按这个顺序：",
        *(
            f"第 {i} 道：难度 {difficulty}，正确答案是 {letter}"
            for i, (difficulty, letter) in enumerate(data.plan, start=1)
        ),
    ]
    if data.existing:
        lines.append("已有的题（考法和题干都不要重复）：")
        lines.extend(f"- {stem}" for stem in data.existing)
    if data.mistakes:
        lines.append("学生答错过的题（围绕它们的考点出新题，不照抄）：")
        for i, mistake in enumerate(data.mistakes, start=1):
            options = "；".join(f"{LETTERS[k]}. {text}" for k, text in enumerate(mistake.options))
            lines.extend(
                (
                    f"错题 {i}：" + (f"考点：{mistake.point}" if mistake.point else ""),
                    f"题干：{mistake.stem}",
                    f"选项：{options}",
                    f"正确答案：{mistake.answer}",
                )
            )
    return [ChatMessage.user("\n".join(line for line in lines if line))]


WRITE_SKILL = Skill[WriteInput, WriteResult](
    name="practice.item_write",
    tier=Tier.reasoning,
    instructions=WRITE_INSTRUCTIONS,
    policies=(LEARNING_RULES,),
    build_messages=_write_messages,
    output=WriteResult,
    temperature=0.7,
    max_tokens=8000,
    max_steps=2,
)


# ---------------------------------------------------------------- 独立求解


class AnswerResult(BaseModel):
    answer: str = Field(
        description="正确选项的字母：A、B、C 或 D；没有正确选项或不止一个正确时写 X"
    )


@dataclass(frozen=True)
class AnswerInput:
    subject: str
    grade: str  # 「七年级」
    stem: str
    options: tuple[str, ...]


ANSWER_INSTRUCTIONS = """\
你是认真的初中老师。独立做用户消息里的这道单项选择题：只看题目本身，按初中课本的知识判断哪一个选项正确。
只输出 JSON：{"answer": "正确选项的字母"}；如果没有正确选项，或者不止一个选项正确，answer 写 "X"。"""


def _answer_messages(data: AnswerInput) -> list[ChatMessage]:
    options = "\n".join(f"{LETTERS[i]}. {text}" for i, text in enumerate(data.options))
    grade = f"\n年级：{data.grade}" if data.grade else ""
    return [ChatMessage.user(f"科目：{data.subject}{grade}\n题目：{data.stem}\n选项：\n{options}")]


ANSWER_SKILL = Skill[AnswerInput, AnswerResult](
    name="practice.item_answer",
    tier=Tier.solve,
    instructions=ANSWER_INSTRUCTIONS,
    policies=(LEARNING_RULES,),
    build_messages=_answer_messages,
    output=AnswerResult,
    # 同一个模型温度 0 做 3 遍几乎一样，等于只做了一遍（ai-item-generation.md 3.2 L5）
    temperature=0.7,
    max_tokens=4000,
    max_steps=2,
)


# ---------------------------------------------------------------- 程序检查


@dataclass(frozen=True)
class Draft:
    """模型写的一道题，整理过：去了首尾空白，答案换成小写的选项 key（认不出是 None）。"""

    stem: str
    options: tuple[str, ...]
    solution: str
    key: str | None
    difficulty: int
    point: str = ""  # 考点：记进出题记录和题池记录（照着错题出题时用），不给学生


def answer_key(answer: str) -> str | None:
    """「B」「b」「B.」「（B）」都是 b；「X」、空的、认不出的是 None。"""
    text = answer.strip().strip("（()）[]【】 ").upper()
    if text[:1] and text[0] in LETTERS and (len(text) == 1 or not text[1].isalpha()):
        return OPTION_KEYS[LETTERS.index(text[0])]
    return None


def _unavailable(error: BaseException) -> bool:
    """模型不可用（限流、超时、出不来第一个字；技能会把它包成 SkillError）：等一等可能就好，不是题的问题。"""
    cause: BaseException | None = error
    while cause is not None:
        if isinstance(cause, ModelUnavailableError | TimeoutError):
            return True
        cause = cause.__cause__
    return False


def _about(draft: Draft) -> dict[str, str]:
    """出题记录里写这道题的哪些字：考点、题干前 80 字。"""
    return {"point": draft.point[:80], "stem": draft.stem[:80]}


def _compact(text: str) -> str:
    return _PUNCTUATION.sub("", text).lower()


def check_structure(draft: Draft) -> list[str]:
    problems: list[str] = []
    if len(_compact(draft.stem)) < 4 or len(draft.stem) > 600:
        problems.append("题干太短或太长")
    if any(word in draft.stem for word in _NEEDS_MEDIA):
        problems.append("题干要用到图、表或录音")
    texts = [_compact(o) for o in draft.options]
    if len(texts) != len(OPTION_KEYS) or not all(texts) or len(set(texts)) != len(texts):
        problems.append("要四个不重复的选项")
    if any(len(o) > 120 for o in draft.options):
        problems.append("选项太长")
    if any(word in o.lower() for o in draft.options for word in _CATCH_ALL):
        problems.append("有「以上都对」这类选项")
    if draft.key is None:
        problems.append("答案不是 A～D 之一")
    if len(_compact(draft.solution)) < 4 or len(draft.solution) > 800:
        problems.append("解析太短或太长")
    if draft.key is not None and len(texts) == len(OPTION_KEYS):
        correct = texts[OPTION_KEYS.index(draft.key)]
        if len(correct) >= 3 and correct in _compact(draft.stem):
            problems.append("题干里写出了答案")
    return problems


def check_safety(draft: Draft) -> list[str]:
    """和数学 AI 补题同一张审核词表。"""
    context = GuardContext()
    for text in (draft.stem, draft.solution, *draft.options):
        if _MODERATION.check(text, context).action != "allow":
            return ["没过审核"]
    return []


def dedupe_key(stem: str, options: Sequence[str]) -> str:
    """去重键：题干和选项去掉空白、标点和数字（"只差数字"的算同一道），选项不看顺序。"""

    def norm(text: str) -> str:
        return _DIGITS.sub("", _compact(text))

    return norm(stem) + "|" + "|".join(sorted(norm(o) for o in options))


def _chapter_label(point: KnowledgePoint) -> str:
    """「七上 第一单元」后面接上单元名；「八上 第一章 机械运动」本来就带着名字。"""
    chapter = point.chapter or ""
    return chapter if point.name in chapter else f"{chapter} {point.name}".strip()


# ---------------------------------------------------------------- 排队、出题、收题


@dataclass
class _Job:
    subject: Subject
    kp: str
    skill: str
    want: int  # 还想收几道
    examples: tuple[Mistake, ...] = ()  # 照着出的错题（6.5）
    level: int | None = None  # 学生在这一章的目标难度；None 是没有作答证据


class ItemGenerator:
    """别的科目的按需出题：排队、出题、核验、收进题池（docs/tech/multi-subject.md 6.3）。

    都在事件循环里跑：`status` 由接口调用，排进来的细则各是一个后台任务；收题时同步写文件、交给
    PracticeService，中间没有 await，不会和推题同时改同一份数据。"""

    def __init__(
        self,
        harness: Harness,
        practice: PracticeService,
        catalogs: Sequence[SubjectCatalog],
        *,
        pool_path: Path,
        log_path: Path,
        records: Sequence[GeneratedRecord] = (),
        daily: int = 200,
        now: Callable[[], datetime] = datetime.now,
        rng: random.Random | None = None,
        sleep: Callable[[float], Awaitable[object]] = asyncio.sleep,
    ) -> None:
        self._harness = harness
        self._practice = practice
        self._pool_path = pool_path
        self._log_path = log_path
        self._daily = max(0, daily)
        self._now = now
        self._rng = rng or random.Random()
        self._sleep = sleep
        self._catalogs: dict[Subject, SubjectCatalog] = {}
        self._points: dict[str, tuple[Subject, KnowledgePoint]] = {}
        self._skills: dict[str, SubjectSkill] = {}
        self._practicable: dict[str, list[SubjectSkill]] = {}  # 章 → 能出题的细则（目录顺序）
        for catalog in catalogs:
            try:
                subject = Subject(catalog.subject)
            except ValueError:
                continue
            if subject is Subject.math:
                continue
            self._catalogs[subject] = catalog
            for point in catalog.points:
                self._points[point.id] = (subject, point)
            for skill in catalog.skills:
                self._skills[skill.id] = skill
                if skill.practice:
                    self._practicable.setdefault(skill.kp, []).append(skill)
        self._ids: set[str] = set()
        self._mistakes: dict[str, Mistake] = {}  # 题号 → 学生做错时照着出题要用的内容
        self._stems: dict[str, list[str]] = {}  # 细则 → 已有的题干（出题时给模型看）
        self._keys: dict[str, set[str]] = {}  # 细则 → 去重键
        for record in records:
            self._remember(record)
        self._pending: dict[str, _Job] = {}  # 细则 → 排着或正在出
        self._cooldown: dict[str, datetime] = {}
        self._tasks: set[asyncio.Task[None]] = set()
        self._semaphore = asyncio.Semaphore(CONCURRENCY)
        self._solving = asyncio.Semaphore(SOLVE_CALLS)
        self._day = self._now().date()
        self._accepted = sum(
            1
            for r in records
            if r.template == MODEL_TEMPLATE and r.verification.at.startswith(self._day.isoformat())
        )
        self._attempts = self._attempts_logged(self._day)

    # ---- 对外

    @property
    def enabled(self) -> bool:
        """按需出题开着：每天的上限不是 0，并且配了出题的模型（求解没单独配就用 verify / reasoning 档）。"""
        return (
            self._daily > 0
            and self._harness.available(Tier.reasoning)
            and self._harness.available(Tier.solve)
        )

    def stats(self) -> dict[str, int]:
        """运营用的计数：今天收了几道、写了几道、几个细则排着。"""
        self._roll()
        return {
            "accepted_today": self._accepted,
            "attempts_today": self._attempts,
            "pending": len(self._pending),
        }

    def status(self, request: GenerateRequest) -> GenerateResponse:
        """这一章（或细则）没做过的题够不够；每个能出题、不到 TARGET 道的细则排进出题队列。
        要在事件循环里调（排队是起后台任务）。不返回题目内容。"""
        located = self._points.get(request.kp)
        if located is None or located[0] is not request.subject:
            # 数学（不按需出题）、不认识的科目或知识点、科目和知识点对不上
            return GenerateResponse(state="unavailable", need=NEED, reason="unknown")
        subject = located[0]
        if request.skill is not None:
            skill = self._skills.get(request.skill)
            if skill is None or skill.kp != request.kp:
                return GenerateResponse(state="unavailable", need=NEED, reason="unknown")
            skills = [skill] if skill.practice else []
        else:
            skills = self._practicable.get(request.kp, [])
        seen = frozenset(request.seen)
        ready = self._practice.unseen(subject, request.kp, request.skill, seen)
        missed = self._missed(request.kp, request.skill, request.wrong)
        skills = sorted(skills, key=lambda s: -len(missed.get(s.id, ())))  # 错题多的细则先出
        blocker = self._blocker()
        if blocker is None:
            self._enqueue(subject, request.kp, skills, seen, missed, self._level(request))
        focus = self._focus(skills, request.wrong) or None
        if ready >= NEED:
            return GenerateResponse(state="ready", ready=ready, need=NEED, focus=focus)
        reason: GenerateBlocker | None = None
        if not skills:
            reason = "none"  # 只有写作、综合性学习这类不出题的栏目
        elif blocker is not None:
            reason = blocker
        elif not any(s.id in self._pending for s in skills):
            reason = "model"  # 这几个细则刚出过、一道也没成：先歇一会儿
        if reason is not None:
            return GenerateResponse(
                state="unavailable", ready=ready, need=NEED, reason=reason, focus=focus
            )
        return GenerateResponse(state="generating", ready=ready, need=NEED, focus=focus)

    async def drain(self) -> None:
        """等排着的都出完（测试用）。"""
        while self._tasks:
            await asyncio.gather(*list(self._tasks), return_exceptions=True)

    # ---- 排队

    def _blocker(self) -> GenerateBlocker | None:
        if not self.enabled:
            return "model"
        self._roll()
        return "cap" if self._capped() else None

    def _roll(self) -> None:
        today = self._now().date()
        if today != self._day:
            self._day, self._accepted, self._attempts = today, 0, 0

    def _capped(self) -> bool:
        return self._accepted >= self._daily or self._attempts >= 2 * self._daily

    # ---- 跟着薄弱点出（docs/tech/multi-subject.md 6.5）

    def _missed(self, kp: str, skill: str | None, wrong: Sequence[str]) -> dict[str, list[Mistake]]:
        """学生在这一章（给了细则只看这个细则）做错过的题，按细则分，每个细则里最新的在前。
        不认识的题号、别的章的、已下架的不算。"""
        found: dict[str, list[Mistake]] = {}
        for problem_id in dict.fromkeys(wrong):
            mistake = self._mistakes.get(problem_id)
            if mistake is None or self._practice.is_suspended(problem_id):
                continue
            if self._skills[mistake.skill].kp != kp or skill not in (None, mistake.skill):
                continue
            found.setdefault(mistake.skill, []).append(mistake)
        return found

    @staticmethod
    def _level(request: GenerateRequest) -> int | None:
        """学生在这一章的目标难度（预计答对约 70% 的那一档）；没有作答证据是 None。"""
        for item in request.mastery:
            if item.kp == request.kp and item.n > 0:
                return ideal_difficulty(item.theta)
        return None

    def _focus(self, skills: Sequence[SubjectSkill], wrong: Sequence[str]) -> list[str]:
        """这次照着出的错题：这几个细则正在出的任务带着的、在这个学生的错题里的，最多 MAX_FOCUS 道。"""
        mine = set(wrong)
        focus = [
            mistake.id
            for skill in skills
            if (job := self._pending.get(skill.id)) is not None
            for mistake in job.examples
            if mistake.id in mine
        ]
        return focus[:MAX_FOCUS]

    def _enqueue(
        self,
        subject: Subject,
        kp: str,
        skills: Sequence[SubjectSkill],
        seen: frozenset[str],
        missed: dict[str, list[Mistake]],
        level: int | None,
    ) -> None:
        now = self._now()
        for skill in skills:
            if skill.id in self._pending or self._cooldown.get(skill.id, now) > now:
                continue
            examples = tuple(missed.get(skill.id, ())[:MAX_EXAMPLES])
            target = WEAK_TARGET if examples else TARGET
            want = target - self._practice.unseen(subject, kp, skill.id, seen)
            if want <= 0:
                continue
            job = _Job(subject, kp, skill.id, want, examples, level)
            self._pending[skill.id] = job
            task = asyncio.create_task(self._run(job), name=f"generate:{skill.id}")
            self._tasks.add(task)
            task.add_done_callback(self._tasks.discard)

    async def _run(self, job: _Job) -> None:
        accepted = tried = 0
        try:
            async with self._semaphore:
                while accepted < job.want and tried < ATTEMPTS:
                    self._roll()
                    if self._capped():
                        break
                    # 不多写超过今天还能写的、还能收的道数
                    count = min(
                        BATCH,
                        job.want - accepted,
                        ATTEMPTS - tried,
                        2 * self._daily - self._attempts,
                        self._daily - self._accepted,
                    )
                    tried += count
                    self._attempts += count
                    got, stop = await self._batch(job, count)
                    accepted += got
                    if stop:  # 出题或做题的模型不可用：这次别再试了
                        break
        except Exception:  # 后台任务出什么岔子都不能拖垮网关
            log.exception("generating for %s failed", job.skill)
        finally:
            self._pending.pop(job.skill, None)
            if accepted == 0 and tried > 0:
                self._cooldown[job.skill] = self._now() + COOLDOWN

    # ---- 出一批、查一道

    async def _batch(self, job: _Job, count: int) -> tuple[int, bool]:
        """写 count 道、逐道核验；返回收了几道、要不要停下（出题或做题的模型不可用）。"""
        subject, point = self._points[job.kp]
        catalog = self._catalogs[subject]
        skill = self._skills[job.skill]
        difficulties = self._difficulties(job.level)
        plan = tuple(
            (difficulties[i % len(difficulties)], self._rng.choice(LETTERS)) for i in range(count)
        )
        book = catalog.book_of(point)
        data = WriteInput(
            subject=SUBJECT_NAMES.get(subject, subject.value),
            edition=catalog.edition,
            book=book.title if book is not None else "",
            chapter=_chapter_label(point),
            skill=skill.name,
            group=skill.group,
            plan=plan,
            existing=tuple(stem[:80] for stem in self._stems.get(job.skill, [])[-12:]),
            mistakes=job.examples,
        )
        try:
            written = await self._harness.run(WRITE_SKILL, data)
        except (SkillError, ModelUnavailableError, TimeoutError) as error:
            self._record(job, "error", count=count, reasons=[str(error)[:160]])
            return 0, _unavailable(error)
        items = written.items[:count]
        if len(items) < count:
            self._record(
                job, "rejected", count=count - len(items), layer="structure", reasons=["少写了"]
            )
        results = await asyncio.gather(
            *(self._check(job, point, item, plan[i][0]) for i, item in enumerate(items))
        )
        return sum(r for r in results if r), None in results

    def _difficulties(self, level: int | None) -> list[int]:
        """一批的难度：没有作答证据时 1、2、3 打乱；有就两道在目标那一档、一道在相邻一档（6.5）。"""
        if level is None:
            difficulties = [1, 2, 3]
            self._rng.shuffle(difficulties)
            return difficulties
        return [level, level, self._rng.choice((1, 3)) if level == 2 else 2]

    async def _check(
        self, job: _Job, point: KnowledgePoint, item: WrittenItem, planned: int
    ) -> int | None:
        """查一道：收下是 1，丢掉是 0，做题的模型不可用（没查完）是 None。"""
        draft = Draft(
            stem=item.stem.strip(),
            options=tuple(o.strip() for o in item.options),
            solution=item.solution.strip(),
            key=answer_key(item.answer),
            difficulty=item.difficulty if 1 <= item.difficulty <= 3 else planned,
            point=item.point.strip(),
        )
        for layer, check in (
            ("structure", check_structure),
            ("safety", check_safety),
            ("dedupe", lambda d: self._duplicate(job.skill, d)),
        ):
            problems = check(draft)
            if problems:
                self._record(job, "rejected", layer=layer, reasons=problems, **_about(draft))
                return 0
        solved = await self._solve(job, point, draft)
        if solved is None:  # 不是题的问题：记出错，不算丢掉
            self._record(
                job, "error", layer="solver", reasons=["做题的模型暂时不可用"], **_about(draft)
            )
            return None
        answers, models = solved
        agree = sum(1 for a in answers if a == draft.key)
        if agree != SOLVER_RUNS:
            self._record(
                job,
                "rejected",
                layer="solver",
                reasons=[f"{agree}/{SOLVER_RUNS} 次和答案一样"],
                answers=answers,
                **_about(draft),
            )
            return 0
        # 做题的这段时间里，同一批的另一道可能已经收了一样的；几个细则同时在出，今天也可能已经收满了
        problems = self._duplicate(job.skill, draft)
        if problems:
            self._record(job, "rejected", layer="dedupe", reasons=problems, **_about(draft))
            return 0
        self._roll()
        if self._accepted >= self._daily:
            self._record(job, "rejected", layer="cap", reasons=["今天收满了"], **_about(draft))
            return 0
        self._accept(job, point, draft, models)
        return 1

    async def _solve(
        self, job: _Job, point: KnowledgePoint, draft: Draft
    ) -> tuple[list[str | None], list[str]] | None:
        """独立做 SOLVER_RUNS 遍，只给题干和选项。返回每遍的答案（没选出字母、输出不合格是 None）和用到的
        模型；有一遍重试过了模型还是不可用，返回 None。"""
        subject = self._points[job.kp][0]
        data = AnswerInput(
            subject=SUBJECT_NAMES.get(subject, subject.value),
            grade=_GRADE_NAMES.get(point.grade or "", ""),
            stem=draft.stem,
            options=draft.options,
        )

        async def once() -> tuple[str | None, list[str]] | None:
            delays = iter(RETRY_DELAYS)
            while True:
                trace = Trace(ANSWER_SKILL.name)
                try:
                    async with self._solving:
                        result = await self._harness.run(ANSWER_SKILL, data, trace=trace)
                except (SkillError, ModelUnavailableError, TimeoutError) as error:
                    if not _unavailable(error):
                        return None, []  # 输出不合格这类：算这一遍没做出来
                    delay = next(delays, None)
                    if delay is None:
                        return None
                    await self._sleep(delay)
                    continue
                return answer_key(result.answer), [s.name for s in trace.spans if s.kind == "model"]

        results = await asyncio.gather(*(once() for _ in range(SOLVER_RUNS)))
        done = [r for r in results if r is not None]
        if len(done) < len(results):
            return None
        models = sorted({name for _, names in done for name in names})
        return [answer for answer, _ in done], models

    def _duplicate(self, skill: str, draft: Draft) -> list[str]:
        if dedupe_key(draft.stem, draft.options) in self._keys.get(skill, set()):
            return ["和这个细则已有的题重复"]
        if draft.key is not None and self._id(draft) in self._ids:
            return ["和题池里的题重复"]
        return []

    @staticmethod
    def _id(draft: Draft) -> str:
        assert draft.key is not None
        return pool_id(
            draft.stem, list(zip(OPTION_KEYS, draft.options, strict=False)), "choice", draft.key
        )

    def _accept(self, job: _Job, point: KnowledgePoint, draft: Draft, models: list[str]) -> None:
        assert draft.key is not None and point.grade is not None
        record = GeneratedRecord(
            id=self._id(draft),
            grade=Grade(point.grade),
            type=ProblemType.choice,
            stem=draft.stem,
            options=[
                RecordOption(key=k, text=t) for k, t in zip(OPTION_KEYS, draft.options, strict=True)
            ],
            answer=RecordAnswer(kind="choice", value=draft.key),
            analysis=draft.solution,
            kp=[job.kp],
            difficulty=draft.difficulty,
            source=RecordSource(dataset=POOL_DATASET, license="internal", id=job.skill),
            template=MODEL_TEMPLATE,
            skill=job.skill,
            verification=Verification(
                layers=list(MODEL_LAYERS),
                solver_models=models,
                solver_agree=SOLVER_RUNS,
                solver_runs=SOLVER_RUNS,
                run=f"ondemand-{self._day.isoformat()}",
                at=self._now().isoformat(timespec="seconds"),
            ),
            subject=job.subject,
            point=draft.point,
            targets=[mistake.id for mistake in job.examples],
        )
        append_pool(record, self._pool_path)
        self._practice.add_generated(record)
        self._remember(record)
        self._accepted += 1
        extra = {"targets": record.targets} if record.targets else {}
        self._record(
            job,
            "accepted",
            id=record.id,
            difficulty=record.difficulty,
            point=draft.point[:80],
            **extra,
        )

    # ---- 记录

    def _remember(self, record: GeneratedRecord) -> None:
        self._ids.add(record.id)
        if record.skill in self._skills and record.answer.value in OPTION_KEYS:
            self._mistakes[record.id] = Mistake(
                id=record.id,
                skill=record.skill,
                point=record.point,
                stem=record.stem,
                options=tuple(o.text for o in record.options),
                answer=LETTERS[OPTION_KEYS.index(record.answer.value)],
            )
        self._stems.setdefault(record.skill, []).append(record.stem)
        self._keys.setdefault(record.skill, set()).add(
            dedupe_key(record.stem, [o.text for o in record.options])
        )

    def _record(self, job: _Job, result: str, **extra: object) -> None:
        """一行出题记录：日志里一行 `practice_generate`，也追加到出题记录文件（重启后数今天写了几道）。"""
        row = {
            "t": self._now().isoformat(timespec="seconds"),
            "subject": job.subject.value,
            "kp": job.kp,
            "skill": job.skill,
            "result": result,
            **extra,
        }
        line = json.dumps(row, ensure_ascii=False, separators=(",", ":"))
        log.info("practice_generate %s", line)
        try:
            self._log_path.parent.mkdir(parents=True, exist_ok=True)
            with self._log_path.open("a", encoding="utf-8") as out:
                out.write(line + "\n")
        except OSError as error:
            log.warning("could not write %s: %s", self._log_path, error)

    def _attempts_logged(self, day: date) -> int:
        """出题记录里这一天写了几道（收下、丢掉的各一道；出题失败的一行记着那一批的道数）。"""
        if not self._log_path.is_file():
            return 0
        prefix = day.isoformat()
        total = 0
        for line in self._log_path.read_text("utf-8").splitlines():
            try:
                row = json.loads(line)
                if isinstance(row, dict) and str(row.get("t", "")).startswith(prefix):
                    total += int(row.get("count", 1))
            except (ValueError, TypeError):
                continue
        return total
