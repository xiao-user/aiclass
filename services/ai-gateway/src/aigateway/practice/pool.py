"""题池：AI 出的、核验过的练习题（docs/tech/ai-item-generation.md 2.4）。

每行和题库同形（`BankRecord`：题干、选项、标准答案、解析、kp、难度、出处），另加：
- `origin`："ai"
- `template`、`params`：哪个模板、哪组参数出的（同一个模板的题难度相近，按模板校准难度）
- `skill`、`uses`：主要考的细则、解答里还用到的细则（模板声明的，不是模型猜的）
- `verification`：核验链每一层的结果（第 3.2 节）
- `subject`：哪一科（数学之外的科目是网关按需出的，docs/tech/multi-subject.md 6.3）
- `point`、`targets`：按需出的题的考点、照着哪些错题出的（6.5）；只在网关里用，不进题号，不发给客户端

数学的题池放在题库目录的子目录 `generated/` 里：题库目录下的 `*.jsonl` 都会被当成题库读、参加识题检索，题池不参加。
别的科目的题是网关运行时出的（`template` 是 `model`），追加在 `DATA_DIR/practice/generated.jsonl`，不进仓库。
题号是内容的哈希（`pool_id`），手改了题干、选项或答案，题号对不上就不收：同一个题号永远是同一道题。
"""

from __future__ import annotations

import hashlib
import json
import logging
from collections.abc import Callable, Sequence
from dataclasses import replace
from pathlib import Path
from typing import Any, Literal

from pydantic import BaseModel, Field, model_validator

from ..bank import BankEntry
from ..bank.entries import BankRecord
from ..protocol.base import Subject
from .skill_tags import chapter_of

log = logging.getLogger(__name__)

# 相对于题库目录（settings.bank_dir）
POOL_FILE = Path("generated") / "items.jsonl"
POOL_DATASET = "aiclass-generated"

# 别的科目运行时出的题（相对于 settings.data_dir）
RUNTIME_POOL_FILE = Path("practice") / "generated.jsonl"

# 核验链里每一道题都必须过的层（第 3.2 节）；公式解析由客户端的测试读题池文件检查
REQUIRED_LAYERS = ("structure", "program", "faithful", "solver", "dedupe", "safety")
# 模型直接出的题（别的科目，`template` 是 MODEL_TEMPLATE）：没有模板，就没有程序重算和措辞忠实两层
MODEL_TEMPLATE = "model"
MODEL_LAYERS = ("structure", "solver", "dedupe", "safety")


def pool_id(stem: str, options: Sequence[tuple[str, str]], answer_kind: str, answer: str) -> str:
    """题号：题干、选项、答案的规范 JSON 的 SHA-256 前 12 位。"""
    canonical = json.dumps(
        {"stem": stem, "options": [list(o) for o in options], "answer": [answer_kind, answer]},
        ensure_ascii=False,
        sort_keys=True,
        separators=(",", ":"),
    )
    return "ai-" + hashlib.sha256(canonical.encode()).hexdigest()[:12]


class Verification(BaseModel):
    """一道题的核验记录：过了哪些层、独立求解用的模型和一致的次数、什么时候核验的。"""

    layers: list[str]
    solver_models: list[str] = Field(default_factory=list)
    solver_agree: int = 0
    solver_runs: int = 0
    run: str  # 出题批次
    at: str  # ISO 时间


class GeneratedRecord(BankRecord):
    origin: Literal["ai"] = "ai"
    template: str
    params: dict[str, Any] = Field(default_factory=dict)
    skill: str
    uses: list[str] = Field(default_factory=list)
    verification: Verification
    subject: Subject = Subject.math
    point: str = ""
    targets: list[str] = Field(default_factory=list)

    @model_validator(mode="after")
    def _consistent(self) -> GeneratedRecord:
        if self.figures:
            raise ValueError("generated problems have no figures")
        if self.difficulty is None:
            raise ValueError("generated problems need a difficulty")
        required = MODEL_LAYERS if self.template == MODEL_TEMPLATE else REQUIRED_LAYERS
        missing = [layer for layer in required if layer not in self.verification.layers]
        if missing:
            raise ValueError(f"not verified: {missing}")
        if self.verification.solver_agree < 1 or (
            self.verification.solver_agree != self.verification.solver_runs
        ):
            raise ValueError("independent solves did not all agree")
        expected = pool_id(
            self.stem,
            [(o.key, o.text) for o in self.options],
            self.answer.kind,
            self.answer.value,
        )
        if self.id != expected:
            raise ValueError(f"id {self.id} does not match the content ({expected})")
        if chapter_of(self.skill) not in self.kp:
            raise ValueError("the chapter of the skill must be in kp")
        return self

    def to_entry(self) -> BankEntry:
        entry = super().to_entry()
        if self.subject is Subject.math:
            return entry
        return replace(entry, problem=entry.problem.model_copy(update={"subject": self.subject}))


def load_pool(path: Path) -> list[GeneratedRecord]:
    """读题池；文件不存在就是空题池。坏行、没核验完的行、题号和内容对不上的行跳过并数一数。"""
    if not path.is_file():
        return []
    records: list[GeneratedRecord] = []
    bad = 0
    seen: set[str] = set()
    for number, line in enumerate(path.read_text("utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        try:
            record = GeneratedRecord.model_validate_json(line)
        except ValueError as error:
            bad += 1
            log.warning("skip pool record %s:%d: %s", path.name, number, str(error)[:160])
            continue
        if record.id in seen:
            continue
        seen.add(record.id)
        records.append(record)
    if bad:
        log.warning("pool: %d records skipped in %s", bad, path)
    return records


def dump_pool(records: Sequence[GeneratedRecord], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as out:
        for record in records:
            out.write(json.dumps(record.model_dump(mode="json"), ensure_ascii=False) + "\n")


def append_pool(record: GeneratedRecord, path: Path) -> None:
    """运行时出的一道题追加到题池文件末尾（一行一道，写完就落盘：网关重启后还在）。"""
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as out:
        out.write(json.dumps(record.model_dump(mode="json"), ensure_ascii=False) + "\n")


class PoolLookup:
    """讲题按题号找题：题库里找不到，再找题池（学生在练习里点「AI 带我做这题」，讲题要用 AI 题核验过的标准答案）。

    识题检索、题库浏览、统计只看题库：AI 题不参加拍照识题的匹配，也不出现在题库浏览里。"""

    def __init__(
        self,
        bank: Any,
        pool: Sequence[GeneratedRecord],
        runtime: Callable[[str], BankEntry | None] | None = None,
    ) -> None:
        self._bank = bank
        self._pool = {record.id: record.to_entry() for record in pool}
        # 别的科目运行时出的题（PracticeService.entry）：网关启动以后新出的也找得到
        self._runtime = runtime

    def __len__(self) -> int:
        return len(self._bank)

    def by_id(self, problem_id: str) -> Any:
        found = self._bank.by_id(problem_id) or self._pool.get(problem_id)
        if found is None and self._runtime is not None and problem_id.startswith("ai-"):
            found = self._runtime(problem_id)
        return found

    def __getattr__(self, name: str) -> Any:  # search、browse、stats 等照旧用题库的
        return getattr(self._bank, name)
