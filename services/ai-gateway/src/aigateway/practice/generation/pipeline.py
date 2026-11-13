"""出题流水线：模板出题 → 程序层核验 → 措辞改写（可关）→ 独立求解 k 次 → 写成题池记录。

docs/tech/ai-item-generation.md 2.3、3.2。离线批量跑，不在网关的请求路径上；学生拿到的只有全部通过的题。
**每一次模型调用**的输入、输出和追踪都写进 `run_dir/calls.jsonl`，被拒的题和原因写进 `run_dir/report.json`：
上线前人工读这两个文件（不做审核后台）。
"""

from __future__ import annotations

import asyncio
import json
import logging
import re
from collections import Counter, defaultdict
from collections.abc import Callable, Mapping, Sequence
from dataclasses import asdict, dataclass, field, replace
from datetime import datetime
from pathlib import Path
from typing import Any

from ...bank.entries import RecordAnswer, RecordOption, RecordSource
from ...bank.search import LocalQuestionBank
from ...content import KnowledgePoint
from ...harness import Harness
from ...harness.tracing import Trace
from ...protocol.base import Grade, ProblemType
from ...protocol.problem import Problem, ProblemOption
from ...tutor.authoring import SOLVE_SKILL, PlanInput, knowledge_catalog_text
from ...tutor.planning import answers_agree
from ..pool import POOL_DATASET, REQUIRED_LAYERS, GeneratedRecord, Verification, pool_id
from ..skill_tags import chapter_of
from .checks import (
    Candidate,
    check_dedupe,
    check_faithful,
    check_program,
    check_safety,
    check_structure,
    kps_of,
    render,
)
from .models import CHOICE_BLANK, FILL_BLANK, ItemModel
from .wording import WORDING_SKILL, WordingInput

log = logging.getLogger(__name__)


def _choice_letter(value: str, options: Sequence[ProblemOption]) -> str:
    """选择题的独立求解有时把选项内容一起写上（"c. $14$"、"C）"）：只取前面的字母再比。"""
    if not options:
        return value
    matched = re.match(r"\s*([a-dA-D])(?:\s*[.．、)）:：]|\s*$)", value)
    return matched[1].lower() if matched else value


# 独立求解：和讲题的第二意见同一个技能（verify 档、挂 calc / solve、不看答案），换个名字好在用量日志里分开；
# 同一个模型温度 0 跑 k 次几乎一样，等于跑一次，所以用 0.7（第 3.2 节 L5）
SOLVE_ITEM_SKILL = replace(SOLVE_SKILL, name="practice.item_solve", temperature=0.7)


@dataclass
class Rejection:
    template: str
    seed: int
    kind: str
    layer: str
    reasons: list[str]
    stem: str
    answer: str
    solver_answers: list[str | None] = field(default_factory=list)


@dataclass
class GenerationReport:
    run: str
    accepted: list[GeneratedRecord] = field(default_factory=list)
    rejected: list[Rejection] = field(default_factory=list)
    tried: Counter[str] = field(default_factory=Counter)
    reworded: int = 0
    reworded_fallback: int = 0  # 改写没过"措辞忠实"、退回模板原句的次数

    def summary(self) -> dict[str, Any]:
        layers = Counter(r.layer for r in self.rejected)
        by_template: dict[str, dict[str, int]] = defaultdict(dict)
        for template, n in self.tried.items():
            by_template[template]["tried"] = n
        for record in self.accepted:
            by_template[record.template]["accepted"] = (
                by_template[record.template].get("accepted", 0) + 1
            )
        return {
            "run": self.run,
            "accepted": len(self.accepted),
            "rejected": len(self.rejected),
            "rejected_by_layer": dict(layers),
            "reworded": self.reworded,
            "reworded_fallback": self.reworded_fallback,
            "by_template": dict(by_template),
        }


class Generator:
    def __init__(
        self,
        harness: Harness | None,
        *,
        points: Sequence[KnowledgePoint],
        skill_names: Mapping[str, str],
        bank: LocalQuestionBank | None = None,
        existing: Sequence[GeneratedRecord] = (),
        run: str = "",
        run_dir: Path | None = None,
        solver_runs: int = 3,
        wording: bool = True,
        now: Callable[[], datetime] = datetime.now,
    ) -> None:
        if solver_runs < 1:
            raise ValueError("at least one independent solve")
        self._harness = harness
        self._points = {p.id: p for p in points}
        self._skill_names = skill_names
        self._bank = bank
        self._ids = {r.id for r in existing}
        self._keys = {
            f"{r.template}|{json.dumps(r.params, ensure_ascii=False, sort_keys=True)}|{r.type.value}"
            for r in existing
        }
        self._now = now
        self._run = run or now().strftime("%Y%m%d-%H%M%S")
        self._dir = run_dir
        self._solver_runs = solver_runs
        self._wording = wording and harness is not None

    async def generate(
        self, models: Sequence[ItemModel], per_model: int, *, max_tries: int | None = None
    ) -> GenerationReport:
        """每个模板出到 per_model 道通过的题为止（最多试 max_tries 个种子，默认 per_model 的 4 倍）。"""
        if self._harness is None:
            raise RuntimeError("generating needs a model for the independent solves")
        report = GenerationReport(self._run)
        tries = max_tries or per_model * 4
        for model in models:
            done = 0
            for seed in range(tries):
                if done >= per_model:
                    break
                kind = model.kinds[seed % len(model.kinds)]
                candidate = render(model, seed, kind)
                if candidate is None and len(model.kinds) > 1:
                    candidate = render(model, seed, model.kinds[(seed + 1) % len(model.kinds)])
                if candidate is None:
                    continue
                report.tried[model.id] += 1
                record = await self._verify(candidate, report)
                if record is not None:
                    report.accepted.append(record)
                    self._ids.add(record.id)
                    self._keys.add(candidate.key)
                    done += 1
        self._write_report(report)
        return report

    # ---- 一道题过完整条链

    async def _verify(self, c: Candidate, report: GenerationReport) -> GeneratedRecord | None:
        blank = FILL_BLANK if c.kind == "fill" else CHOICE_BLANK

        def reject(layer: str, reasons: list[str], answers: Sequence[str | None] = ()) -> None:
            report.rejected.append(
                Rejection(
                    c.model.id,
                    c.seed,
                    c.kind,
                    layer,
                    reasons,
                    c.stem,
                    c.answer_value,
                    list(answers),
                )
            )

        for layer, check in (
            ("structure", check_structure),
            ("program", check_program),
            ("safety", check_safety),
        ):
            problems = check(c)
            if problems:
                reject(layer, problems)
                return None
        problems = check_dedupe(c, self._bank, self._ids, self._keys, self._record_id(c))
        if problems:
            reject("dedupe", problems)
            return None
        if self._wording:
            c = await self._reword(c, blank, report)
            problems = check_dedupe(c, self._bank, self._ids, self._keys, self._record_id(c))
            if problems:
                reject("dedupe", problems)
                return None
        answers, models = await self._solve(c)
        expected = c.answer_value
        options = [ProblemOption(key=k, text=t) for k, t in c.options]
        agree = sum(
            1
            for a in answers
            if a is not None and answers_agree(expected, _choice_letter(a, options), options)
        )
        if agree != self._solver_runs:
            reject("solver", [f"独立求解 {agree}/{self._solver_runs} 次和答案一致"], answers)
            return None
        return self._record(c, models)

    async def _reword(self, c: Candidate, blank: str, report: GenerationReport) -> Candidate:
        assert self._harness is not None
        data = WordingInput(
            stem=c.template_stem,
            skill_name=self._skill_names.get(c.model.skill, c.model.skill),
            grade=self._grade(c.model),
            context=c.draft.context,
        )
        trace = Trace(WORDING_SKILL.name, session_id=f"{self._run}:{c.model.id}:{c.seed}")
        try:
            output = await self._harness.run(WORDING_SKILL, data, trace=trace)
        except Exception as error:  # 改写失败就用模板原句，不影响这道题
            self._log_call(
                c, WORDING_SKILL.name, WORDING_SKILL.build_messages(data), None, trace, error
            )
            report.reworded_fallback += 1
            return c
        self._log_call(
            c, WORDING_SKILL.name, WORDING_SKILL.build_messages(data), output.model_dump(), trace
        )
        stem = output.stem.strip()
        if stem == c.template_stem:
            return c
        reworded = c.with_stem(stem)
        if (
            check_faithful(c.template_stem, stem, blank)
            or check_structure(reworded)
            or check_safety(reworded)
        ):
            report.reworded_fallback += 1
            return c
        report.reworded += 1
        return reworded

    async def _solve(self, c: Candidate) -> tuple[list[str | None], list[str]]:
        assert self._harness is not None
        grade = self._grade(c.model)
        problem = Problem(
            id=self._record_id(c),
            grade=Grade(grade),
            type=ProblemType.choice if c.kind == "choice" else ProblemType.fill,
            stem=c.stem,
            options=[ProblemOption(key=k, text=t) for k, t in c.options],
            knowledge_point_ids=kps_of(c.model),
        )
        chapters = [self._points[k] for k in kps_of(c.model) if k in self._points]
        data = PlanInput(
            problem=problem, grade=grade, knowledge_catalog=knowledge_catalog_text(chapters)
        )

        async def once(i: int) -> tuple[str | None, list[str]]:
            assert self._harness is not None
            trace = Trace(
                SOLVE_ITEM_SKILL.name, session_id=f"{self._run}:{c.model.id}:{c.seed}:{i}"
            )
            try:
                solved = await self._harness.run(SOLVE_ITEM_SKILL, data, trace=trace)
            except Exception as error:
                self._log_call(
                    c,
                    SOLVE_ITEM_SKILL.name,
                    SOLVE_ITEM_SKILL.build_messages(data),
                    None,
                    trace,
                    error,
                )
                return None, []
            self._log_call(
                c,
                SOLVE_ITEM_SKILL.name,
                SOLVE_ITEM_SKILL.build_messages(data),
                solved.model_dump(),
                trace,
            )
            models = [s.name for s in trace.spans if s.kind == "model"]
            return solved.final_value, models

        results = await asyncio.gather(*(once(i) for i in range(self._solver_runs)))
        return [r[0] for r in results], sorted({m for r in results for m in r[1]})

    # ---- 记录

    def _grade(self, model: ItemModel) -> str:
        point = self._points.get(chapter_of(model.skill))
        return (point.grade if point is not None else None) or "grade8"

    def _record_id(self, c: Candidate) -> str:
        return pool_id(c.stem, list(c.options), c.answer_kind, c.answer_value)

    def _record(self, c: Candidate, solver_models: list[str]) -> GeneratedRecord:
        return GeneratedRecord(
            id=self._record_id(c),
            grade=Grade(self._grade(c.model)),
            type=ProblemType.choice if c.kind == "choice" else ProblemType.fill,
            stem=c.stem,
            options=[RecordOption(key=k, text=t) for k, t in c.options],
            answer=RecordAnswer(kind=c.answer_kind, value=c.answer_value),  # type: ignore[arg-type]
            analysis=c.analysis,
            kp=kps_of(c.model),
            difficulty=c.model.band,
            source=RecordSource(dataset=POOL_DATASET, license="internal", id=c.model.id),
            template=c.model.id,
            params=json.loads(json.dumps(dict(c.draft.params), default=str)),
            skill=c.model.skill,
            uses=list(c.model.uses),
            verification=Verification(
                layers=list(REQUIRED_LAYERS),
                solver_models=solver_models,
                solver_agree=self._solver_runs,
                solver_runs=self._solver_runs,
                run=self._run,
                at=self._now().isoformat(timespec="seconds"),
            ),
        )

    def _log_call(
        self,
        c: Candidate,
        skill: str,
        messages: Sequence[Any],
        output: Mapping[str, Any] | None,
        trace: Trace,
        error: BaseException | None = None,
    ) -> None:
        if self._dir is None:
            return
        row = {
            "t": self._now().isoformat(timespec="seconds"),
            "skill": skill,
            "template": c.model.id,
            "seed": c.seed,
            "kind": c.kind,
            "input": [
                m.content if isinstance(m.content, str) else str(m.content) for m in messages
            ],
            "output": output,
            "error": repr(error) if error is not None else None,
            "trace": {"outcome": trace.outcome, "spans": [asdict(s) for s in trace.spans]},
        }
        self._dir.mkdir(parents=True, exist_ok=True)
        with (self._dir / "calls.jsonl").open("a", encoding="utf-8") as out:
            out.write(json.dumps(row, ensure_ascii=False, default=str) + "\n")

    def _write_report(self, report: GenerationReport) -> None:
        if self._dir is None:
            return
        self._dir.mkdir(parents=True, exist_ok=True)
        body = {**report.summary(), "rejections": [asdict(r) for r in report.rejected]}
        (self._dir / "report.json").write_text(
            json.dumps(body, ensure_ascii=False, indent=1), "utf-8"
        )
