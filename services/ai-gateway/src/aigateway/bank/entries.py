"""题库条目：题目 + 标准答案 / 教研脚本 + 出处。

条目有三种常见形态：
- 有教研脚本（`script`）：直接按脚本讲，质量最高、没有模型成本（客户端示例题）
- 只有标准答案和解析（`reference`）：讲题脚本仍由模型现场备课，但最终答案必须和标准答案一致，
  对不上就标记"没把握"并进复核队列；也用来评测模型
- 两样都没有：不会进题库

标准答案和解析只在网关内部使用，不会下发给客户端（产品底线，见 CLAUDE.md）。
"""

from __future__ import annotations

import json
import logging
import re
from collections.abc import Sequence
from dataclasses import dataclass
from pathlib import Path
from typing import Literal

from pydantic import BaseModel, Field, field_validator

from ..protocol.base import Grade, ProblemType
from ..protocol.problem import Problem, ProblemFigure, ProblemOption
from ..tutor.script import TutorScript

log = logging.getLogger(__name__)

# 题库配图：文件放在题库目录下的 figures/，网关用这个地址发给客户端（api/problems.py）。
# 文件名字母数字开头、只含字母数字和 _ . -，只有 jpg / png：既是路径穿越的防线，也让地址一眼能看懂
FIGURES_DIR = "figures"
BANK_FIGURE_PREFIX = "/v1/problems/figures/"
FIGURE_NAME = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_.-]{0,80}\.(?:jpg|png)$")


def bank_figure_url(name: str) -> str:
    return f"{BANK_FIGURE_PREFIX}{name}"


@dataclass(frozen=True)
class Reference:
    """标准答案。choice：value 是小写的正确选项 key；number / expression：value 是数值或式子。"""

    kind: Literal["choice", "number", "expression"]
    value: str
    analysis: str | None = None  # 参考解析：只给备课模型看，不给学生


@dataclass(frozen=True)
class SourceInfo:
    dataset: str
    license: str
    item_id: str | None = None
    origin: str | None = None  # 题目原来的出处，例如 "2022 浙江金华 中考真题"


@dataclass(frozen=True)
class BankEntry:
    problem: Problem
    script: TutorScript | None = None
    reference: Reference | None = None
    source: SourceInfo | None = None
    difficulty: int | None = None  # 1 基础 / 2 中等 / 3 较难（按解析长度估计）

    @property
    def kind(self) -> Literal["scripted", "reference"]:
        return "scripted" if self.script is not None else "reference"


# ---------------------------------------------------------------- 题库文件（JSONL）

RECORD_VERSION = 1


class RecordAnswer(BaseModel):
    kind: Literal["choice", "number", "expression"]
    value: str


class RecordSource(BaseModel):
    dataset: str
    license: str
    id: str | None = None
    origin: str | None = None


class RecordOption(BaseModel):
    key: str
    text: str


class RecordFigure(BaseModel):
    """题目配图：file 是题库目录 figures/ 下的文件名；caption 是题干里图下面的说明（"图(1)"）。"""

    file: str
    caption: str | None = None

    @field_validator("file")
    @classmethod
    def _safe_name(cls, value: str) -> str:
        if not FIGURE_NAME.match(value):
            raise ValueError(f"bad figure file name: {value!r}")
        return value


class BankRecord(BaseModel):
    """题库文件里的一行。导入工具生成，网关启动时读取并校验（docs/tech/question-bank.md）。"""

    v: Literal[1] = RECORD_VERSION
    id: str
    grade: Grade
    type: ProblemType
    stem: str
    options: list[RecordOption] = Field(default_factory=list)
    figures: list[RecordFigure] = Field(default_factory=list)
    answer: RecordAnswer
    analysis: str | None = None
    kp: list[str] = Field(default_factory=list)
    difficulty: int | None = Field(default=None, ge=1, le=3)
    source: RecordSource

    def to_entry(self) -> BankEntry:
        return BankEntry(
            problem=Problem(
                id=self.id,
                grade=self.grade,
                type=self.type,
                stem=self.stem,
                options=[ProblemOption(key=o.key, text=o.text) for o in self.options],
                figures=[
                    ProblemFigure(id=f"fig{i + 1}", url=bank_figure_url(f.file), caption=f.caption)
                    for i, f in enumerate(self.figures)
                ],
                knowledge_point_ids=self.kp,
            ),
            reference=Reference(self.answer.kind, self.answer.value, self.analysis),
            source=SourceInfo(
                self.source.dataset, self.source.license, self.source.id, self.source.origin
            ),
            difficulty=self.difficulty,
        )

    @staticmethod
    def from_entry(entry: BankEntry) -> BankRecord:
        assert entry.reference is not None and entry.source is not None
        problem = entry.problem
        assert problem.grade is not None
        return BankRecord(
            id=problem.id,
            grade=problem.grade,
            type=problem.type,
            stem=problem.stem,
            options=[RecordOption(key=o.key, text=o.text) for o in problem.options],
            figures=[
                RecordFigure(file=f.url.removeprefix(BANK_FIGURE_PREFIX), caption=f.caption)
                for f in problem.figures
                if f.url
            ],
            answer=RecordAnswer(kind=entry.reference.kind, value=entry.reference.value),
            analysis=entry.reference.analysis,
            kp=problem.knowledge_point_ids,
            difficulty=entry.difficulty,
            source=RecordSource(
                dataset=entry.source.dataset,
                license=entry.source.license,
                id=entry.source.item_id,
                origin=entry.source.origin,
            ),
        )


def load_records(path: Path) -> list[BankRecord]:
    """读一个 JSONL 文件；坏行跳过并记警告，不让一行坏数据拖垮整个网关。"""
    records: list[BankRecord] = []
    for number, line in enumerate(path.read_text("utf-8").splitlines(), start=1):
        if not line.strip():
            continue
        try:
            records.append(BankRecord.model_validate_json(line))
        except ValueError as error:
            log.warning("skip bad bank record %s:%d: %s", path.name, number, str(error)[:120])
    return records


def missing_figures(record: BankRecord, directory: Path) -> list[str]:
    """记录里有哪些配图文件在 directory/figures/ 下找不到。"""
    return [f.file for f in record.figures if not (directory / FIGURES_DIR / f.file).is_file()]


def load_bank_dir(directory: Path) -> list[BankEntry]:
    """目录里所有 *.jsonl（题库文件）；目录不存在就是没有导入的题库。

    带配图的题缺了图片文件就不收（没有图的配图题没法讲）：图片目录没有一起部署时，
    网关照常启动，只是这部分题不在题库里；记一条警告说明缺了多少。"""
    if not directory.is_dir():
        return []
    entries: list[BankEntry] = []
    unusable = 0
    for path in sorted(directory.glob("*.jsonl")):
        for record in load_records(path):
            if missing_figures(record, directory):
                unusable += 1
                continue
            entries.append(record.to_entry())
    if unusable:
        log.warning(
            "bank: %d problems skipped because their figure files are missing under %s/%s",
            unusable,
            directory,
            FIGURES_DIR,
        )
    return entries


def merge_entries(*groups: Sequence[BankEntry]) -> list[BankEntry]:
    """合并多组条目；同一个 id 以先出现的为准（教研脚本题排在导入题前面）。"""
    seen: set[str] = set()
    merged: list[BankEntry] = []
    for group in groups:
        for entry in group:
            if entry.problem.id not in seen:
                seen.add(entry.problem.id)
                merged.append(entry)
    return merged


def dump_records(records: Sequence[BankRecord], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as out:
        for record in records:
            out.write(json.dumps(record.model_dump(mode="json"), ensure_ascii=False) + "\n")
