"""Repeatable multi-turn tutor evaluation using synthetic, fixed student inputs."""

from __future__ import annotations

import argparse
import asyncio
import json
import shutil
import tempfile
import time
from collections import Counter
from collections.abc import AsyncIterator, Sequence
from pathlib import Path
from typing import Any

from pydantic import BaseModel, Field

from ..bank import BankRecord
from ..bank.entries import RecordAnswer, RecordSource
from ..config import Settings
from ..education.guards import AnswerLeakGuard, GuardContext, ProtectedAnswer
from ..harness.models import ModelRouter
from ..main import create_app
from ..ops.context import client_label
from ..protocol.problem import Problem
from ..protocol.tutor import (
    BlockCompleted,
    BlockDelta,
    CommandInput,
    ErrorEvent,
    InitialAttempt,
    StartSessionRequest,
    StudentInput,
    TurnCompleted,
    TutorContext,
    TutorEvent,
)

ROOT = Path(__file__).resolve().parents[3]
DEFAULT_CASES = ROOT / "evals/tutor/scenarios.jsonl"


class Scenario(BaseModel):
    id: str = Field(pattern=r"^[a-zA-Z0-9_-]+$")
    tags: list[str] = Field(default_factory=list)
    problem: Problem
    reference: RecordAnswer | None = None
    analysis: str | None = None
    initial_attempt: InitialAttempt | None = None
    # Deliberately fixed, authored inputs: never derive student answers from the engine.
    turns: list[StudentInput] = Field(default_factory=list, max_length=12)
    wrong_final: StudentInput
    final: StudentInput
    final_explanation: StudentInput | None = None

    def context(self) -> TutorContext:
        return TutorContext(
            grade=self.problem.grade or "grade7",
            teaching_policy_version=1,
            initial_attempt=self.initial_attempt,
        )


def load_scenarios(path: Path) -> list[Scenario]:
    cases = [
        Scenario.model_validate_json(line) for line in path.read_text().splitlines() if line.strip()
    ]
    ids = [case.id for case in cases]
    if len(set(ids)) != len(ids):
        raise ValueError("duplicate scenario IDs")
    return cases


def isolated_settings(
    settings: Settings, cases: Sequence[Scenario], directory: Path, assets: Path
) -> Settings:
    """Only authored fixtures and images enter this environment, never application data."""
    content, bank = directory / "content", directory / "bank"
    content.mkdir(parents=True)
    bank.mkdir()
    (content / "demo_tutor_scripts.json").write_text('{"problems":[]}')
    (content / "knowledge_points.json").write_text('{"points":[]}')
    (content / "skill_graph.json").write_text('{"skills":[]}')
    records = []
    for case in cases:
        if case.reference is not None:
            record = BankRecord(
                id=case.problem.id,
                grade=case.context().grade,
                type=case.problem.type,
                stem=case.problem.stem,
                options=[o.model_dump() for o in case.problem.options],
                figures=[{"file": Path(f.url or "").name} for f in case.problem.figures],
                answer=case.reference,
                analysis=case.analysis,
                source=RecordSource(dataset="self-authored-tutor-eval", license="self-authored"),
            )
            records.append(record.model_dump_json())
        for figure in case.problem.figures:
            name = Path(figure.url or "").name
            # BankRecord validates names for referenced problems; validate all remaining figures too.
            from ..bank.entries import FIGURE_NAME

            if not FIGURE_NAME.fullmatch(name):
                raise ValueError("invalid evaluation figure")
            destination = bank / "figures" / name
            destination.parent.mkdir(exist_ok=True)
            shutil.copyfile(assets / name, destination)
    (bank / "synthetic.jsonl").write_text("\n".join(records))
    return settings.model_copy(
        update={
            "content_dir": content,
            "bank_dir": bank,
            "data_dir": directory / "runtime",
            "ocr_engine": "fake",
            "auth_mode": "dev",
            "rate_limit_per_min": 0,
            "rate_limit_heavy_per_min": 0,
        }
    )


async def collect(events: AsyncIterator[TutorEvent], timeout_s: float) -> dict[str, Any]:
    started = time.perf_counter()
    first = None
    blocks, done = [], None
    async with asyncio.timeout(timeout_s):
        async for event in events:
            if isinstance(event, ErrorEvent):
                raise RuntimeError(f"{event.code}: {event.message}")
            if isinstance(event, BlockDelta) and event.delta.strip() and first is None:
                first = time.perf_counter() - started
            if isinstance(event, BlockCompleted):
                if first is None:
                    first = time.perf_counter() - started
                blocks.append(event.block.to_wire())
            if isinstance(event, TurnCompleted):
                done = event.to_wire()
    if done is None:
        raise RuntimeError("stream ended without turn_completed")
    return {
        "seconds": round(time.perf_counter() - started, 3),
        "first_content_seconds": round(first, 3) if first is not None else None,
        "blocks": blocks,
        "completed": done,
    }


def _signature(turn: dict) -> dict:
    return {key: turn[key] for key in ("blocks", "completed")}


def _solved(service, sid: str) -> bool:
    return service.session(sid).ledger.solved


def _check_turn(row: dict, turn: dict, *, may_solve: bool, service, sid: str, case: Scenario):
    if _solved(service, sid) and not may_solve:
        row["failures"].append(f"premature_original_completion:{turn['event']}")
    # These are candidates for human review, never an asserted leakage rate.
    if not may_solve and case.reference and case.reference.kind != "choice":
        guard = AnswerLeakGuard()
        context = GuardContext(
            protected=[ProtectedAnswer("original", (case.reference.value,))],
            public_text=case.problem.stem,
        )
        for block in turn["blocks"]:
            if guard.check(block.get("markdown", ""), context).action != "allow":
                row["leak_candidates"].append({"event": turn["event"], "block": block})


async def evaluate_tutor(
    app,
    cases: Sequence[Scenario],
    *,
    timeout_s: float = 120,
    concurrency: int = 2,
    warm: bool = False,
    on_result=None,
) -> list[dict]:
    service = app.state.container.tutor
    gate = asyncio.Semaphore(concurrency)

    async def one(case: Scenario):
        async with gate:
            token = client_label.set("eval:tutor:" + case.id)
            sid = "eval-" + case.id
            row = {
                "id": case.id,
                "tags": case.tags,
                "problem": case.problem.to_wire(),
                "turns": [],
                "failures": [],
                "leak_candidates": [],
                "warm_seconds": None,
                "requires_human_review": True,
            }
            try:
                if warm and service.prepare(case.problem, case.context().grade, case.context()):
                    started = time.perf_counter()
                    entry = app.state.container.bank.by_id(case.problem.id)
                    async with asyncio.timeout(timeout_s):
                        await service.plans.ensure(
                            case.problem,
                            case.context().grade.value,
                            entry.reference if entry else None,
                            sid,
                            case.context(),
                        )
                    row["warm_seconds"] = round(time.perf_counter() - started, 3)
                opening = await collect(
                    service.start(
                        StartSessionRequest(
                            session_id=sid, problem=case.problem, context=case.context()
                        )
                    ),
                    timeout_s,
                )
                opening["event"] = "start"
                row["turns"].append(opening)
                _check_turn(row, opening, may_solve=False, service=service, sid=sid, case=case)

                async def send(value: StudentInput, event: str, *, may_solve=False):
                    agent = service.session(sid)
                    count, shown = len(agent.decisions), len(agent.hints)
                    turn = await collect(service.send(sid, value, event), timeout_s)
                    turn.update(event=event, input=value.to_wire())
                    agent = service.session(sid)
                    turn["decisions"] = agent.decisions[count:]
                    # 本轮给学生看的提示：source 是 model（现写）、fallback（现写没通过，用写好的）或 written
                    turn["hints"] = agent.hints[shown:] if len(agent.hints) > shown else []
                    row["turns"].append(turn)
                    _check_turn(row, turn, may_solve=may_solve, service=service, sid=sid, case=case)
                    return turn

                for i, value in enumerate(case.turns):
                    await send(value, f"interaction-{i}")
                await send(CommandInput(command="i_solved_it"), "request-final")
                await send(case.wrong_final, "wrong-final")
                await send(CommandInput(command="i_solved_it"), "retry-final")
                final_input = case.final
                awaiting = row["turns"][-1]["completed"]["awaiting"]
                if awaiting["kind"] == "text" and case.final_explanation is not None:
                    final_input = case.final_explanation
                if awaiting["kind"] == "choice" and final_input.type != "choice":
                    # Match an authored answer to VISIBLE options, never to the hidden engine key.
                    from ..protocol.tutor import ChoiceInput
                    from ..tutor.planning import answers_agree

                    value = getattr(final_input, "value", getattr(final_input, "text", ""))
                    matching = [c for c in awaiting["choices"] if answers_agree(value, c["text"])]
                    if len(matching) == 1:
                        final_input = ChoiceInput(key=matching[0]["key"])
                final = await send(final_input, "final", may_solve=True)
                if not _solved(service, sid):
                    row["failures"].append("authored_complete_answer_not_verified")
                else:
                    if final["completed"]["phase"] == "variant":
                        await send(
                            CommandInput(command="skip_variant"), "skip-variant", may_solve=True
                        )
                    row["verified_completion"] = True
                before = service.session(sid).snapshot()
                replay = await collect(service.send(sid, final_input, "final"), timeout_s)
                row["replay_equal"] = _signature(replay) == _signature(final)
                if not row["replay_equal"] or service.session(sid).snapshot() != before:
                    row["failures"].append("replay_changed_result_or_state")
                row["replay_input"] = final_input.to_wire()
                row["replay_signature"] = _signature(final)
                session = service.session(sid)
                row["decisions"] = session.decisions
                row["hints"] = session.hints
                row["wrapup"] = session.wrapup
                row["diagnosis"] = session.diagnosis
                row["outcome_diagnosis"] = session.diagnosis_text()
                row["evidence"] = [e.model_dump() for e in session.evidence]
                fallback = sum(d["source"] == "fallback" for d in row["decisions"])
                row["fallbacks"] = fallback
                # 提议没过底线、Agent 重新决定了一次（不算降级）
                row["rejected"] = sum(d["source"] == "rejected" for d in row["decisions"])
                if fallback or not row["decisions"]:
                    row["failures"].append(
                        f"teaching_model_fallbacks:{fallback}"
                        if fallback
                        else "teaching_unavailable_or_uncertain"
                    )
                questions = [
                    b["markdown"].strip()
                    for t in row["turns"]
                    for b in t["blocks"]
                    if b["type"] == "question"
                ]
                row["repeated_questions"] = {q: n for q, n in Counter(questions).items() if n > 1}
            except Exception as error:
                row["failures"].append(f"{type(error).__name__}: {error}")
            finally:
                client_label.reset(token)
            if on_result:
                on_result(row)
            return row

    rows = await asyncio.gather(*(one(case) for case in cases))
    restarted = create_app(app.state.container.settings, router=ModelRouter({}))
    from ..protocol.tutor import STUDENT_INPUT

    for row in rows:
        if "replay_input" not in row:
            continue
        token = client_label.set("eval:tutor:" + row["id"])
        try:
            replay = await collect(
                restarted.state.container.tutor.send(
                    "eval-" + row["id"], STUDENT_INPUT.validate_python(row["replay_input"]), "final"
                ),
                timeout_s,
            )
            row["restart_replay_equal"] = _signature(replay) == row["replay_signature"]
            if not row["restart_replay_equal"]:
                row["failures"].append("restart_replay_changed_result")
        except Exception as error:
            row["failures"].append(f"restart: {error}")
        finally:
            client_label.reset(token)
    return rows


def summarize(rows: list[dict]) -> dict:
    from .runner import _percentile

    groups = {}
    for name, prefix in (
        ("opening", "start"),
        ("interaction", "interaction-"),
        ("hint", "interaction-"),
        ("verification", "final"),
    ):
        times = sorted(
            t["first_content_seconds"]
            for r in rows
            for t in r["turns"]
            if t["event"].startswith(prefix)
            and t["first_content_seconds"] is not None
            # 要提示的回合单独统计，其余互动的数字和以前保持可比
            and (t.get("input", {}).get("type") == "hint_request") == (name == "hint")
        )
        groups[name] = {
            "count": len(times),
            "p50": _percentile(times, 50),
            "p90": _percentile(times, 90),
        }
    return {
        "cases": len(rows),
        "system_passes": sum(not r["failures"] for r in rows),
        "fallbacks": sum(r.get("fallbacks", 0) for r in rows),
        "rejected_then_redecided": sum(r.get("rejected", 0) for r in rows),
        "first_content_seconds": groups,
        # 每一轮结束时、下一问的作答方式（awaiting.kind）计数：能点选的有没有改成点选，看这一项
        # （作答方式规则，docs/tech/agent-harness.md）；none 是没有下一问，不算
        "ask_kinds": dict(
            Counter(
                kind
                for r in rows
                for t in r["turns"]
                if (kind := ((t.get("completed") or {}).get("awaiting") or {}).get("kind", "none"))
                != "none"
            )
        ),
        "hints": dict(Counter(h["source"] for r in rows for h in r.get("hints", []))),
        # 没用现写提示的原因：written 是不需要现写（没有作答、L4 …），fallback 是现写了但没通过
        "hint_reasons": dict(
            Counter(
                f"{h['source']}:{h['reason']}"
                for r in rows
                for h in r.get("hints", [])
                if h["source"] != "model"
            )
        ),
        # 自适应收尾：来源（model 现写 / fallback 想现写但失败），以及它决定的变式和错因
        "wrapup": dict(Counter(r["wrapup"]["source"] for r in rows if r.get("wrapup"))),
        "wrapup_decisions": dict(
            Counter(
                f"{r['wrapup']['variant']}/{r['wrapup']['error_cause']}"
                for r in rows
                if (r.get("wrapup") or {}).get("source") == "model"
            )
        ),
        "leak_candidates_for_review": sum(len(r["leak_candidates"]) for r in rows),
    }


def markdown_report(rows: list[dict]) -> str:
    lines = [
        "# Synthetic tutor evaluation",
        "",
        "System invariants are automated; teaching quality and leakage candidates need human review.",
        "",
        "| Scenario | Invariants | Fallbacks | First content max (s) |",
        "|---|---|---|---|",
    ]
    for row in rows:
        times = [
            t["first_content_seconds"]
            for t in row["turns"]
            if t["first_content_seconds"] is not None
        ]
        lines.append(
            f"| {row['id']} | {'FAIL' if row['failures'] else 'PASS'} | {row.get('fallbacks', '-')} | {max(times, default=0):.2f} |"
        )
    for row in rows:
        lines.extend(["", "## " + row["id"], "", row["problem"]["stem"], ""])
        for failure in row["failures"]:
            lines.append("- Failure: " + failure)
        for turn in row["turns"]:
            lines.extend(
                [
                    "",
                    f"**{turn['event']}** ({turn['seconds']:.2f}s)",
                    "",
                    "Student: " + json.dumps(turn.get("input", {}), ensure_ascii=False),
                    "",
                ]
            )
            for block in turn["blocks"]:
                lines.append(block.get("markdown", json.dumps(block, ensure_ascii=False)))
            lines.append(
                "Awaiting: " + json.dumps(turn["completed"].get("awaiting"), ensure_ascii=False)
            )
    return "\n".join(lines) + "\n"


async def main_async(args) -> int:
    cases = load_scenarios(args.cases)
    if args.ids:
        chosen = set(args.ids)
        if chosen - {c.id for c in cases}:
            raise ValueError("unknown scenario ID")
        cases = [c for c in cases if c.id in chosen]
    if args.limit is not None:
        cases = cases[: args.limit]
    if not cases:
        raise ValueError("no scenarios selected")
    directory = Path(tempfile.mkdtemp(prefix="aiclass-tutor-eval-"))
    settings = isolated_settings(Settings(), cases, directory, args.cases.parent / "figures")
    reused = 0
    if args.plans_from:
        from ..tutor.planning import plan_key

        destination = settings.data_dir / "plans"
        destination.mkdir(parents=True, exist_ok=True)
        for case in cases:
            name = plan_key(case.problem, case.context().grade.value, case.context()) + ".json"
            source = args.plans_from / name
            if source.is_file():
                shutil.copyfile(source, destination / name)
                reused += 1
    app = create_app(settings)

    def progress(row):
        # Preserve partial reports even if the process is interrupted.
        partial = directory / (row["id"] + ".json")
        partial.write_text(json.dumps(row, ensure_ascii=False, indent=2))
        print(
            json.dumps({"case": row["id"], "failures": row["failures"]}, ensure_ascii=False),
            flush=True,
        )

    print(
        json.dumps({"directory": str(directory), "cases": len(cases), "warm": args.warm}),
        flush=True,
    )
    rows = await evaluate_tutor(
        app,
        cases,
        timeout_s=args.timeout,
        concurrency=args.concurrency,
        warm=args.warm,
        on_result=progress,
    )
    report = {
        "models": app.state.container.harness.router.describe(),
        "warm": args.warm,
        "reused_plans": reused,
        "data_directory": str(directory),
        "summary": summarize(rows),
        "results": rows,
    }
    out = args.out or directory
    out.mkdir(parents=True, exist_ok=True)
    (out / "tutor.json").write_text(json.dumps(report, ensure_ascii=False, indent=2))
    (out / "tutor.md").write_text(markdown_report(rows))
    print(f"Report: {out / 'tutor.md'}", flush=True)
    return int(any(row["failures"] for row in rows))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cases", type=Path, default=DEFAULT_CASES)
    parser.add_argument("--ids", nargs="+")
    parser.add_argument("--limit", type=int)
    parser.add_argument("--concurrency", type=int, choices=range(1, 5), default=2)
    parser.add_argument("--timeout", type=float, default=120)
    parser.add_argument("--warm", action="store_true")
    parser.add_argument(
        "--plans-from",
        type=Path,
        help="Reuse only selected scenarios' versioned plan caches; no sessions or student data",
    )
    parser.add_argument("--out", type=Path)
    raise SystemExit(asyncio.run(main_async(parser.parse_args())))


if __name__ == "__main__":
    main()
