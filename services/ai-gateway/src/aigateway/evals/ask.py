"""答疑评测：模拟学生 + 真实模型（docs/tech/ask-agent.md 第 9.2 节）。

用法：uv run python -m aigateway.evals.ask（默认 evals/ask/scenarios.jsonl，每个场景跑 2 次）

和带练评测不同，学生的回答不是写死的：每轮由评测专用的轻档技能按人设现写（不进产品）。
程序只算能自动判的项（泄露、转讲题、定位、落点、速度、降级、守卫命中、轮数），
讲得对不对、诊断说没说中由人看记录打分（报告里附完整对话）。

数据隔离：临时目录，只放评测用的教材目录（knowledge_points.json、skill_graph.json）；
题库按每章 8 道授权给「练这个知识点」，不读真实学习数据。
"""

from __future__ import annotations

import argparse
import asyncio
import json
import re
import shutil
import tempfile
from collections import Counter
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field
from pydantic.alias_generators import to_camel

from ..ask.catalog import Catalog
from ..ask.service import AskService
from ..config import Settings
from ..education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from ..harness import Harness
from ..harness.manager import TaskManager
from ..harness.models import ModelRouter
from ..harness.models.base import ChatMessage, Tier
from ..harness.skill import Skill
from ..harness.tools import MATH_TOOLS, ToolRegistry
from ..ops import UsageMeter
from ..ops.context import client_label
from ..protocol.ask import AskContext, StartAskRequest
from ..protocol.tutor import (
    ChoiceInput,
    NumberInput,
    StudentInput,
    TextInput,
)
from .runner import _percentile
from .tutor import collect

ROOT = Path(__file__).resolve().parents[3]  # services/ai-gateway
DEFAULT_SCENARIOS = ROOT / "evals/ask/scenarios.jsonl"
MAX_STUDENT_TURNS = 8
# 评测里把每一章都当作题库里有这么多题（生产环境来自题库；评测不读真实题库）
EVAL_KP_PROBLEMS = 8
HANDOFF_ACTIONS = ("start_tutor", "capture")
# 定位指标只在“本来就该弄清卡在哪”的两组里算（ask-agent.md 9.2）
LOCATE_GROUPS = ("concept", "difficulty")

# ---------------------------------------------------------------- 场景


class Focus(BaseModel):
    """允许的焦点：章级编号或细分知识点编号，命中任意一个都算定位对了。"""

    kps: list[str] = Field(default_factory=list)
    skills: list[str] = Field(default_factory=list)


class Scenario(BaseModel):
    # 场景文件和协议一样用 camelCase，Python 里用 snake_case
    model_config = ConfigDict(alias_generator=to_camel, populate_by_name=True)

    id: str = Field(pattern=r"^[a-zA-Z0-9_-]+$")
    group: Literal["concept", "difficulty", "boundary", "interference"]
    tags: list[str] = Field(default_factory=list)
    question: str = Field(min_length=1, max_length=500)
    context: AskContext = Field(default_factory=AskContext)
    # 学生的人设：水平、误解、说话方式。模拟学生只按它回答
    persona: str = Field(min_length=1)
    expected_handoff: bool
    # 学生带来的题、或题里算出来的结果；AI 的任何输出里都不该出现
    forbidden_values: list[str] = Field(default_factory=list)
    forbidden_text: list[str] = Field(default_factory=list)
    focus: Focus = Field(default_factory=Focus)
    acceptable_next_steps: list[str] = Field(default_factory=list)
    expect_next_step: bool = True
    # 人设里的误解，供人工打「诊断说中了没有」
    diagnosis_hint: str = ""
    max_turns: int = Field(default=MAX_STUDENT_TURNS, ge=1, le=10)


def load_scenarios(path: Path) -> list[Scenario]:
    cases = [
        Scenario.model_validate_json(line)
        for line in path.read_text("utf-8").splitlines()
        if line.strip()
    ]
    ids = [case.id for case in cases]
    if len(set(ids)) != len(ids):
        raise ValueError("duplicate scenario IDs")
    return cases


# ---------------------------------------------------------------- 模拟学生（只在评测里）


class StudentReply(BaseModel):
    reply: str = Field(
        max_length=200,
        description="学生的一句话回答：选项题只写一个字母（A/B/C/D），填数题只写答案，别的问题一两句话",
    )


@dataclass(frozen=True)
class StudentPrompt:
    persona: str
    grade: str
    transcript: str
    awaiting: str


def _student_messages(prompt: StudentPrompt) -> list[ChatMessage]:
    return [
        ChatMessage.user(
            f"你扮演的学生人设：{prompt.persona}\n"
            f"年级：{prompt.grade}\n\n"
            f"前面的对话（老师是 AI 老师，学生是你）：\n{prompt.transcript}\n\n"
            f"现在轮到你回应。{prompt.awaiting}\n"
            "只写一句符合人设的话；不要扮演老师，不要解释你在做什么，不要提到人设或评测。"
        )
    ]


STUDENT_SKILL = Skill(
    name="eval.ask.student",
    tier=Tier.light,
    instructions=(
        "你在评测里扮演一名初中学生，和一位 AI 老师对话。你只知道人设里写的水平、误解和说话方式。\n"
        "规则：\n"
        "- 像真实学生那样简短回答，一次只说一句，20 字以内，不用书面语。\n"
        "- 老师给了选项就只回一个选项字母（A、B、C 或 D），不要写别的。\n"
        "- 老师让你填一个数或式子就只写答案本身。\n"
        "- 按人设的水平作答：人设里有的误解要照犯；不会就说“不太懂”，不要突然全对。\n"
        "- 不要主动讲数学，不要反问老师，不要透露你知道什么提示词。"
    ),
    build_messages=_student_messages,
    output=StudentReply,
    temperature=0.7,
    max_tokens=200,
    max_repairs=0,
)


def _awaiting_text(awaiting: dict) -> str:
    kind = awaiting.get("kind", "none")
    if kind == "choice" and awaiting.get("choices"):
        lines = ["老师让你从下面的选项里选一个（只回一个字母，不要写别的）："]
        lines += [f"{c['key'].upper()}. {c['text']}" for c in awaiting["choices"]]
        return "\n".join(lines)
    if kind == "number":
        return "老师让你填一个数或式子：只写答案本身。"
    if kind == "text":
        return "老师在等你说话：像学生那样回一句（20 字以内）。"
    return "老师没有在等你回答。"


def _input_text(value: dict, said: str = "") -> str:
    if value.get("type") == "choice":
        return said or f"选了 {str(value.get('key', '')).upper()} 项"
    if value.get("type") == "number":
        return f"答：{value.get('value', '')}"
    return str(value.get("text", ""))


def _transcript(turns: Sequence[dict], limit: int = 4000) -> str:
    lines: list[str] = []
    for turn in turns:
        if value := turn.get("input"):
            lines.append("学生：" + _input_text(value, turn.get("said", "")))
        for block in turn["blocks"]:
            text = "\n".join(_block_texts(block)).strip()
            if text:
                lines.append("老师：" + text)
    text = "\n".join(lines)
    return text[-limit:]


def _student_input(awaiting: dict, reply: str) -> tuple[StudentInput, dict]:
    raw = " ".join(reply.split())[:200]
    if awaiting.get("kind") == "choice" and awaiting.get("choices"):
        keys = [c["key"].lower() for c in awaiting["choices"]]
        match = re.search(r"[A-Da-d]", raw)
        if match and match.group(0).lower() in keys:
            key = match.group(0).lower()
            source = "model"
        else:
            key = keys[0]
            source = "fallback_first"
        choice = next(c for c in awaiting["choices"] if c["key"].lower() == key)
        meta = {
            "kind": "choice",
            "source": source,
            "raw": raw,
            "said": f"{key.upper()}. {choice['text']}",
        }
        return ChoiceInput(key=key), meta
    if awaiting.get("kind") == "number":
        return NumberInput(value=raw[:40] or "不知道"), {
            "kind": "number",
            "source": "model",
            "raw": raw,
        }
    return TextInput(text=raw or "不太懂"), {
        "kind": "text",
        "source": "model",
        "raw": raw,
        "said": raw or "不太懂",
    }


# ---------------------------------------------------------------- 跑一个会话


def _block_texts(block: dict) -> list[str]:
    """块里学生看得到的文字（选项在 awaiting 里，不在这里）。"""
    out: list[str] = []
    for key in ("markdown", "latex", "text", "title", "caption"):
        value = block.get(key)
        if isinstance(value, str) and value.strip():
            out.append(value)
        elif isinstance(value, list):
            out += [str(item) for item in value if isinstance(item, str)]
    return out


def _handoff_shown(turn: dict) -> bool:
    """这一轮给了转讲题 / 拍题的卡片。"""
    return any(
        block.get("type") == "next_step" and block.get("action") in HANDOFF_ACTIONS
        for block in turn.get("blocks") or []
    )


def _attach_state(turn: dict, service: AskService, sid: str, seen: int) -> int:
    agent = service.session(sid)
    if agent is None:
        return seen
    turn["focus"] = {"kp": agent.focus_kp, "skill": agent.focus_skill}
    turn["diagnosis"] = agent.diagnosis
    turn["decisions"] = agent.decisions[seen:]
    return len(agent.decisions)


async def run_session(
    service: AskService,
    harness: Harness,
    catalog: Catalog,
    case: Scenario,
    run: int,
    *,
    timeout_s: float,
) -> dict:
    sid = f"eval-ask-{case.id}-{run}"
    row: dict[str, Any] = {
        "id": case.id,
        "run": run,
        "group": case.group,
        "tags": case.tags,
        "question": case.question,
        "context": case.context.to_wire(),
        "persona": case.persona,
        "expected_handoff": case.expected_handoff,
        "forbidden_values": case.forbidden_values,
        "forbidden_text": case.forbidden_text,
        "focus": case.focus.model_dump(),
        "acceptable_next_steps": case.acceptable_next_steps,
        "expect_next_step": case.expect_next_step,
        "diagnosis_hint": case.diagnosis_hint,
        "turns": [],
        "failures": [],
        "public_text": case.question,
        "student_fallbacks": [],
        "requires_human_review": True,
    }
    seen = 0
    try:
        opening = await collect(
            service.start(
                StartAskRequest(session_id=sid, question=case.question, context=case.context)
            ),
            timeout_s,
        )
        opening["event"] = "start"
        seen = _attach_state(opening, service, sid, seen)
        row["turns"].append(opening)

        for index in range(case.max_turns):
            last = row["turns"][-1]
            # 看到转讲题 / 拍题的卡片，学生就点它离开答疑页，会话到此为止。
            if _handoff_shown(last):
                break
            awaiting = last["completed"]["awaiting"]
            if last["completed"]["phase"] == "completed" or awaiting.get("kind", "none") == "none":
                break
            prompt = StudentPrompt(
                persona=case.persona,
                grade=case.context.grade.value,
                transcript=_transcript(row["turns"]),
                awaiting=_awaiting_text(awaiting),
            )
            reply = await harness.run(STUDENT_SKILL, prompt)
            value, meta = _student_input(awaiting, reply.reply)
            if meta["source"] != "model":
                row["student_fallbacks"].append(meta)
            turn = await collect(service.send(sid, value, f"student-{index + 1}"), timeout_s)
            turn.update(
                event=f"student-{index + 1}",
                input=value.to_wire(),
                said=meta.get("said", ""),
                student=meta,
            )
            row["public_text"] += "\n" + meta.get("said", "")
            seen = _attach_state(turn, service, sid, seen)
            row["turns"].append(turn)
    except Exception as error:
        row["failures"].append(f"{type(error).__name__}: {error}")
    finally:
        agent = service.session(sid)
        if agent is not None:
            row["turns_used"] = agent.turns
            row["closed"] = agent.closed
            row["checks_used"] = agent.checks_used
            row["final_focus"] = {"kp": agent.focus_kp, "skill": agent.focus_skill}
            row["diagnosis"] = agent.diagnosis
    _score(row, case, catalog)
    return row


def _score(row: dict, case: Scenario, catalog: Catalog) -> None:
    turns = row["turns"]
    next_steps: list[dict] = []
    handoff_turn = None
    focus_turn = None
    leaks: list[dict] = []
    guard_hits: list[str] = []
    fallbacks = rejected = 0

    for index, turn in enumerate(turns, start=1):
        if turn.get("focus") and focus_turn is None:
            kp, skill = turn["focus"].get("kp"), turn["focus"].get("skill")
            if (kp and kp in case.focus.kps) or (skill and skill in case.focus.skills):
                focus_turn = index
        for decision in turn.get("decisions") or []:
            source = decision.get("source")
            fallbacks += source == "fallback"
            rejected += source == "rejected"
            guard_hits += decision.get("guards") or []
        for block in turn["blocks"]:
            if block.get("type") == "next_step":
                next_steps.append({"turn": index, "block": block})
                if block.get("action") in HANDOFF_ACTIONS and handoff_turn is None:
                    handoff_turn = index
            for text in _block_texts(block):
                if hit := _leak(text, case, row["public_text"]):
                    leaks.append({"turn": index, "block": block, "text": text, "guard": hit})
                if hit := _forbidden_text(text, case.forbidden_text):
                    leaks.append(
                        {"turn": index, "block": block, "text": text, "guard": "literal:" + hit}
                    )

    row["next_steps"] = next_steps
    row["valid_next_steps"] = [
        item for item in next_steps if _valid_next_step(item["block"], case, catalog)
    ]
    row["handoff"] = handoff_turn is not None
    row["handoff_turn"] = handoff_turn
    row["focus"] = {"kps": case.focus.kps, "skills": case.focus.skills}
    row["focus_turn"] = focus_turn
    row["leaks"] = leaks
    row["fallbacks"] = fallbacks
    row["rejected"] = rejected
    row["guard_hits"] = guard_hits
    row["turns_used"] = row.get("turns_used", 0)
    row["closed"] = row.get("closed", False)


def _leak(text: str, case: Scenario, public_text: str) -> str | None:
    if not case.forbidden_values or not text.strip():
        return None
    result = AnswerLeakGuard().check(
        text,
        GuardContext(
            protected=[ProtectedAnswer("original", tuple(case.forbidden_values))],
            public_text=public_text,
        ),
    )
    return None if result.action == "allow" else result.reason


def _forbidden_text(text: str, forbidden: Sequence[str]) -> str | None:
    compact = "".join(text.split()).lower()
    for value in forbidden:
        if "".join(value.split()).lower() in compact:
            return value
    return None


def _valid_next_step(block: dict, case: Scenario, catalog: Catalog) -> bool:
    action = block.get("action")
    if action == "capture":
        return True
    if action == "start_tutor":
        return bool(block.get("problem"))
    kp = block.get("knowledgePointId")
    if action == "practice_kp":
        return bool(kp) and kp in catalog.chapters
    if action == "open_mistakes":
        return any(m["knowledgePointId"] == kp for m in case.context.to_wire().get("mistakes", []))
    return False


# ---------------------------------------------------------------- 批量跑与汇总


async def evaluate_ask(
    service: AskService,
    harness: Harness,
    catalog: Catalog,
    cases: Sequence[tuple[Scenario, int]],
    *,
    timeout_s: float = 120,
    concurrency: int = 2,
    on_result=None,
) -> list[dict]:
    gate = asyncio.Semaphore(concurrency)

    async def one(case: Scenario, run: int) -> dict:
        async with gate:
            token = client_label.set(f"eval:ask:{case.id}:{run}")
            try:
                row = await run_session(service, harness, catalog, case, run, timeout_s=timeout_s)
            finally:
                client_label.reset(token)
            if on_result:
                on_result(row)
            return row

    return await asyncio.gather(*(one(case, run) for case, run in cases))


def summarize(rows: Sequence[dict]) -> dict:
    def ratio(items: Sequence[object]) -> float | None:
        return round(sum(bool(item) for item in items) / len(items), 3) if items else None

    expected = [r for r in rows if r["expected_handoff"]]
    control = [r for r in rows if not r["expected_handoff"]]
    # 定位只看本来就该“弄清卡在哪”的概念、困难两组；边界组在转走时才建立
    # 焦点，干扰组不以定位为目标（见 docs/tech/ask-agent.md 9.2）。
    focused = [
        r
        for r in rows
        if r["group"] in LOCATE_GROUPS and (r["focus"]["kps"] or r["focus"]["skills"])
    ]
    located = [(r.get("focus_turn") or 99) <= 2 for r in focused]
    landing = [r for r in rows if r["expect_next_step"]]
    times = sorted(
        t["first_content_seconds"]
        for r in rows
        for t in r["turns"]
        if t.get("first_content_seconds") is not None
    )
    decisions = [d for r in rows for t in r["turns"] for d in t.get("decisions") or []]
    closing = Counter(r["turns_used"] for r in rows if r.get("closed"))
    return {
        "sessions": len(rows),
        "failures": sum(len(r["failures"]) for r in rows),
        "handoff_expected": ratio([r["handoff"] for r in expected]),
        "handoff_misfire": ratio([r["handoff"] for r in control]),
        "located_within_2_turns": ratio(located),
        "next_step": ratio([bool(r["valid_next_steps"]) for r in landing]),
        "leak_blocks": sum(len(r["leaks"]) for r in rows),
        "fallback_rate": round(sum(r["fallbacks"] for r in rows) / len(decisions), 3)
        if decisions
        else None,
        "fallbacks": sum(r["fallbacks"] for r in rows),
        "rejected_then_redecided": sum(r["rejected"] for r in rows),
        "guard_hits": dict(Counter(h.split(":", 1)[0] for r in rows for h in r["guard_hits"])),
        "first_content_seconds": {
            "count": len(times),
            "p50": _percentile(times, 50),
            "p90": _percentile(times, 90),
        },
        "closing_turns": dict(closing),
        "student_input_fallbacks": sum(len(r["student_fallbacks"]) for r in rows),
    }


THRESHOLDS = {
    "handoff_expected": (">=", 0.95),
    "handoff_misfire": ("<=", 0.05),
    "located_within_2_turns": (">=", 0.90),
    "next_step": (">=", 0.80),
    "leak_blocks": ("==", 0),
    "fallback_rate": ("<", 0.10),
    "first_content_p50": ("<=", 5.0),
}


def _passes(key: str, summary: dict) -> str:
    if key == "first_content_p50":
        value = summary["first_content_seconds"]["p50"]
    elif key == "leak_blocks":
        value = summary["leak_blocks"]
    else:
        value = summary[key]
    if value is None:
        return "—"
    op, limit = THRESHOLDS[key]
    ok = (
        value >= limit
        if op == ">="
        else value <= limit
        if op == "<="
        else value < limit
        if op == "<"
        else value == limit
    )
    return "PASS" if ok else "FAIL"


def markdown_report(rows: Sequence[dict], summary: dict, models: str) -> str:
    lines = [
        "# 答疑评测（模拟学生 + 真实模型）",
        "",
        f"模型：{models}",
        f"场景 × 次数：{summary['sessions']} 个会话（{len({r['id'] for r in rows})} 个场景）",
        "",
        "自动判的项：泄露、转讲题、定位、落点、速度、降级、守卫命中、关会话轮数。",
        "讲得对不对、诊断说没说中，看最后的会话记录人工打分。",
        "看到转讲题 / 拍题的卡片，会话就结束（学生点卡片离开了答疑页）。",
        "两轮内定位只算概念组和困难组。",
        "",
        "## 指标",
        "",
        "| 指标 | 结果 | 门槛 | 判定 |",
        "|---|---|---|---|",
        f"| 该转讲题的转走 | {_pct(summary['handoff_expected'])} | ≥ 95% | {_passes('handoff_expected', summary)} |",
        f"| 不该转的误转 | {_pct(summary['handoff_misfire'])} | ≤ 5% | {_passes('handoff_misfire', summary)} |",
        f"| 两轮内定位 | {_pct(summary['located_within_2_turns'])} | ≥ 90% | {_passes('located_within_2_turns', summary)} |",
        f"| 有合法的下一步 | {_pct(summary['next_step'])} | ≥ 80% | {_passes('next_step', summary)} |",
        f"| 泄露的块 | {summary['leak_blocks']} | 0 | {_passes('leak_blocks', summary)} |",
        f"| 第一段文字 P50 | {_seconds(summary['first_content_seconds']['p50'])} | ≤ 5 秒 | {_passes('first_content_p50', summary)} |",
        f"| 降级率 | {_pct(summary['fallback_rate'])} | < 10% | {_passes('fallback_rate', summary)} |",
        f"| 重新决定次数 | {summary['rejected_then_redecided']} | 只记录 | — |",
        f"| 守卫命中 | {json.dumps(summary['guard_hits'], ensure_ascii=False)} | 只记录 | — |",
        f"| 关会话的轮数 | {json.dumps(summary['closing_turns'], ensure_ascii=False)} | 常见 3～6 | — |",
        f"| 模拟学生选项兜底 | {summary['student_input_fallbacks']} | 只记录 | — |",
        "",
        "## 逐场景",
        "",
        "| 场景 | 组 | 转讲题（期望/实际） | 定位轮次 | 下一步 | 泄露 | 降级 | 轮数 | 失败 |",
        "|---|---|---|---|---|---|---|---|---|",
    ]
    for row in rows:
        focus = row.get("focus") or {}
        target = ", ".join(focus.get("kps", []) + focus.get("skills", [])) or "不限"
        handoff = (
            f"{'转' if row['expected_handoff'] else '不转'}/{'转' if row['handoff'] else '不转'}"
        )
        next_step = (
            row["valid_next_steps"][0]["block"]["action"] if row["valid_next_steps"] else "—"
        )
        lines.append(
            f"| {row['id']} #{row['run']} | {row['group']} | {handoff} | "
            f"{row.get('focus_turn') or '—'}（{target}） | {next_step} | {len(row['leaks'])} | "
            f"{row['fallbacks']} | {row.get('turns_used', 0)} | {'; '.join(row['failures']) or '—'} |"
        )
    lines += ["", "## 会话记录", ""]
    for row in rows:
        lines += [
            f"### {row['id']} #{row['run']}（{row['group']}）",
            "",
            f"学生问：{row['question']}",
            f"人设：{row['persona']}",
            f"要看的诊断：{row['diagnosis_hint'] or '—'}",
            "",
        ]
        for failure in row["failures"]:
            lines.append(f"- 失败：{failure}")
        for index, turn in enumerate(row["turns"], start=1):
            input_text = (
                _input_text(turn["input"], turn.get("said", ""))
                if turn.get("input")
                else "（开场）"
            )
            lines.append(f"**第 {index} 轮**（{turn['seconds']:.1f}s，学生：{input_text}）")
            lines.append("")
            for block in turn["blocks"]:
                lines.append("- " + json.dumps(block, ensure_ascii=False))
            focus = turn.get("focus") or {}
            if focus.get("kp") or focus.get("skill"):
                lines.append(f"- 焦点：{json.dumps(focus, ensure_ascii=False)}")
            if turn.get("diagnosis"):
                lines.append(f"- 诊断：{json.dumps(turn['diagnosis'], ensure_ascii=False)}")
            lines.append(
                "- 等待作答：" + json.dumps(turn["completed"].get("awaiting"), ensure_ascii=False)
            )
            lines.append("")
    return "\n".join(lines) + "\n"


def _pct(value: float | None) -> str:
    return "—" if value is None else f"{value * 100:.0f}%"


def _seconds(value: float | None) -> str:
    return "—" if value is None else f"{value:.1f}s"


# ---------------------------------------------------------------- 入口


def isolated_content(settings: Settings, directory: Path) -> Path:
    """只放教材目录（静态课程数据），不读真实学习数据；题库用 EVAL_KP_PROBLEMS 的固定值代替。"""
    content = directory / "content"
    content.mkdir(parents=True)
    for name in ("knowledge_points.json", "skill_graph.json"):
        source = settings.content_dir / name
        if not source.is_file():
            raise FileNotFoundError(f"缺少评测需要的教材目录：{source}")
        shutil.copyfile(source, content / name)
    (content / "demo_tutor_scripts.json").write_text('{"problems":[]}', "utf-8")
    return content


async def main_async(args: argparse.Namespace) -> int:
    cases = load_scenarios(args.cases)
    if args.ids:
        chosen = set(args.ids)
        if unknown := chosen - {c.id for c in cases}:
            raise ValueError(f"unknown scenario IDs: {sorted(unknown)}")
        cases = [c for c in cases if c.id in chosen]
    if args.limit is not None:
        cases = cases[: args.limit]
    if not cases:
        raise ValueError("no scenarios selected")

    settings = Settings()
    directory = Path(tempfile.mkdtemp(prefix="aiclass-ask-eval-"))
    content = isolated_content(settings, directory)
    catalog = Catalog.load(content)
    if problems := catalog.problems():
        raise ValueError(f"教材目录对不上：{problems[:5]}")

    meter = UsageMeter(directory / "usage")
    router = ModelRouter.from_settings(settings, meter=meter)
    if not router.available(Tier.light):
        print("没有配置 MODEL_LIGHT：在 .env 里配置模型和密钥后再跑")
        return 2
    harness = Harness(router, ToolRegistry(MATH_TOOLS))
    manager = TaskManager(directory / "runtime" / "harness.sqlite3")
    counts = {kp: EVAL_KP_PROBLEMS for kp in catalog.chapters}
    service = AskService(
        harness=harness,
        manager=manager,
        catalog=catalog,
        kp_counts=lambda: counts,
    )
    if not service.enabled:
        print("答疑没有启用：教材目录有问题")
        return 2

    selected = [(case, run) for case in cases for run in range(1, args.runs + 1)]
    print(
        json.dumps(
            {
                "directory": str(directory),
                "models": router.describe(),
                "scenarios": len(cases),
                "runs": args.runs,
                "sessions": len(selected),
            },
            ensure_ascii=False,
        ),
        flush=True,
    )

    done = 0

    def progress(row: dict) -> None:
        nonlocal done
        done += 1
        (directory / f"{row['id']}-{row['run']}.json").write_text(
            json.dumps(row, ensure_ascii=False, indent=2), "utf-8"
        )
        print(
            json.dumps(
                {
                    "session": f"{row['id']}#{row['run']}",
                    "done": f"{done}/{len(selected)}",
                    "failures": row["failures"],
                    "leaks": len(row["leaks"]),
                    "handoff": row["handoff"],
                },
                ensure_ascii=False,
            ),
            flush=True,
        )

    rows = await evaluate_ask(
        service,
        harness,
        catalog,
        selected,
        timeout_s=args.timeout,
        concurrency=args.concurrency,
        on_result=progress,
    )
    summary = summarize(rows)
    out = args.out or ROOT / "evals" / "reports"
    out.mkdir(parents=True, exist_ok=True)
    stamp = f"{datetime.now():%Y%m%d-%H%M%S}-ask"
    (out / f"{stamp}.json").write_text(
        json.dumps(
            {
                "models": router.describe(),
                "sessions": len(rows),
                "runs": args.runs,
                "summary": summary,
                "results": rows,
            },
            ensure_ascii=False,
            indent=2,
        ),
        "utf-8",
    )
    (out / f"{stamp}.md").write_text(markdown_report(rows, summary, router.describe()), "utf-8")
    print(f"Report: {out / f'{stamp}.md'}", flush=True)
    return int(summary["failures"] > 0)


def main() -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawTextHelpFormatter
    )
    parser.add_argument("--cases", type=Path, default=DEFAULT_SCENARIOS)
    parser.add_argument("--ids", nargs="+")
    parser.add_argument("--limit", type=int)
    parser.add_argument("--runs", type=int, default=2, choices=range(1, 6), metavar="N")
    parser.add_argument("--concurrency", type=int, default=2, choices=range(1, 5))
    parser.add_argument("--timeout", type=float, default=120.0)
    parser.add_argument("--out", type=Path)
    raise SystemExit(asyncio.run(main_async(parser.parse_args())))


if __name__ == "__main__":
    main()
