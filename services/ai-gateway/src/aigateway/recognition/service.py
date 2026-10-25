"""识题流水线（docs/tech/ai-gateway.md §6）：
解码 → 版面与文字（引擎）→ 切题 → 结构化 → 题库与裁图 → 单题预热 → 未命中题分类 → 响应。
"""

from __future__ import annotations

import asyncio
import logging
import re
import secrets
import time
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from typing import Literal, Protocol

import numpy as np
from pydantic import BaseModel, Field

from ..bank import QuestionBank
from ..content import KnowledgePoint
from ..education.policy import LEARNING_RULES, student_content
from ..harness import Harness, Trace
from ..harness.models.base import ChatMessage, ModelUnavailableError, Tier
from ..harness.runtime import SkillError
from ..harness.skill import Skill
from ..protocol.base import Grade
from ..protocol.problem import (
    PageImage,
    Problem,
    ProblemOption,
    RecognitionInfo,
    RecognitionResponse,
    RecognizedProblem,
    Region,
)
from ..protocol.problem import ProblemFigure as Figure
from .engines.base import DocumentEngine, EngineUnavailableError, LineEngine, OrientationEngine
from .engines.vlm import READ_SKILL, ReadInput, drafts_from_read
from .files import FileStore
from .imaging import crop, data_url, decode, encode_jpeg, encode_png, limit, upright
from .layout import Extraction, QuestionDraft, TextLine
from .refine import refine_boxes
from .segmenter import segment
from .structurer import structure

log = logging.getLogger(__name__)

Mode = Literal["single", "page"]
MAX_SIDE = {"single": 2048, "page": 3000}
# 整页朝向：分类器对有字的整页四个方向都在 0.92 左右，空白页、没字的页只有 0.3～0.4。
# 转错比不转更糟（正着的页被转成倒着的），所以只在把握大时才转
ORIENT_MIN_CONFIDENCE = 0.8
ORIENT_TIMEOUT_S = 5.0


class Extractor(Protocol):
    name: str

    async def extract(self, image: np.ndarray, *, mode: Mode) -> Extraction: ...


class LayoutExtractor:
    """版面引擎 + 网关的切题、结构化规则。"""

    def __init__(self, engine: DocumentEngine) -> None:
        self._engine = engine
        self.name = engine.name

    async def extract(self, image: np.ndarray, *, mode: Mode) -> Extraction:
        layout = await self._engine.analyze(image, rectify=mode == "page")
        drafts = [structure(r) for r in segment(layout, single=mode == "single")]
        return Extraction(drafts, layout.image, layout.rectified, self.name)


class VlmExtractor:
    """视觉大模型直接读题。

    整页模式下，同时让文字行引擎（PaddleOCR，装了才有）读出每一行文字的位置，模型读完后
    用它校准模型给的切题框（6.5）：模型的题号、题干、顺序是准的，框是估的。文字行读不出来、
    太慢、出错都不影响识题，只是保留模型的框。

    整页被拍成侧着、倒着的（平板横着拍竖着的纸），读题之前先转正：模型估的框在侧着的页上
    完全不可信，文字行校准也找不到行。转正后的图作为这次的页面图（`rectified=True`）交给客户端，
    框和裁图都以它为准。判断不出朝向、把握不大、出错都不影响识题，只是保持原图。
    """

    name = "vlm"

    def __init__(
        self,
        harness: Harness,
        lines: LineEngine | None = None,
        *,
        orientation: OrientationEngine | None = None,
        lines_wait_s: float = 15.0,
        orient_min_confidence: float = ORIENT_MIN_CONFIDENCE,
    ) -> None:
        self._harness = harness
        self._lines = lines
        self._orientation = orientation
        self._orient_min_confidence = orient_min_confidence
        # 模型读完之后，最多再等文字行这么久
        self._lines_wait_s = lines_wait_s

    @property
    def available(self) -> bool:
        return self._harness.available(Tier.vision)

    async def extract(self, image: np.ndarray, *, mode: Mode) -> Extraction:
        turned = False
        if mode == "page" and self._orientation is not None:
            image, turned = await self._upright(image)
        reading = (
            asyncio.create_task(self._read_lines(image), name="recognition-lines")
            if mode == "page" and self._lines is not None
            else None
        )
        try:
            result = await self._harness.run(
                READ_SKILL, ReadInput(data_url(image), mode), trace=Trace("recognition.read")
            )
        except BaseException:
            if reading is not None:
                reading.cancel()
            raise
        height, width = image.shape[:2]
        drafts = drafts_from_read(result, width, height)
        if reading is not None:
            if drafts:
                drafts = self._refine(drafts, await self._wait_for(reading), width, height)
            else:
                reading.cancel()  # 一道题都没读出来，要换引擎了，用不着文字行
        return Extraction(drafts, image, turned, self.name)

    async def _upright(self, image: np.ndarray) -> tuple[np.ndarray, bool]:
        """侧着、倒着的整页转正。返回（图，有没有转过）。"""
        assert self._orientation is not None
        try:
            found = await asyncio.wait_for(
                self._orientation.read_orientation(image), timeout=ORIENT_TIMEOUT_S
            )
        except Exception as error:  # 转正只是锦上添花，朝向引擎出什么错都不能拖垮识题
            log.warning("page orientation failed: %s", error)
            return image, False
        degrees = found.degrees % 360
        turn = degrees != 0 and found.confidence >= self._orient_min_confidence
        log.info(
            "page orientation %d° (confidence %.2f): %s",
            degrees,
            found.confidence,
            f"turned back by {degrees}°" if turn else "kept as uploaded",
        )
        return (upright(image, degrees), True) if turn else (image, False)

    async def _read_lines(self, image: np.ndarray) -> list[TextLine]:
        assert self._lines is not None
        started = time.perf_counter()
        try:
            lines = await self._lines.read_lines(image)
        except Exception as error:  # 校准只是锦上添花，文字行引擎出什么错都不能拖垮识题
            log.warning("text lines failed: %s", error)
            return []
        log.info("read %d text lines in %.1f s", len(lines), time.perf_counter() - started)
        return lines

    async def _wait_for(self, reading: asyncio.Task[list[TextLine]]) -> list[TextLine]:
        done, _ = await asyncio.wait({reading}, timeout=self._lines_wait_s)
        if done:
            return reading.result()
        reading.cancel()
        log.info(
            "text lines took over %.0f s after the model read, boxes not refined",
            self._lines_wait_s,
        )
        return []

    @staticmethod
    def _refine(
        drafts: list[QuestionDraft], lines: list[TextLine], width: int, height: int
    ) -> list[QuestionDraft]:
        if not drafts or not lines:
            return drafts
        try:
            refined = refine_boxes(drafts, lines, width, height)
        except Exception:  # 同上：算不出来就保留模型的框
            log.exception("refining question boxes failed")
            return drafts
        changed = sum(1 for a, b in zip(drafts, refined, strict=True) if a.bbox != b.bbox)
        log.info(
            "refined %d/%d question boxes with %d text lines", changed, len(drafts), len(lines)
        )
        return refined


class AutoExtractor:
    """视觉大模型为主，本地版面引擎（PaddleOCR，装了才有）备用：
    视觉大模型不可用、出错，或者一道题都没读出来时，改用版面引擎。

    实测同一页练习册：视觉大模型（GLM-5.3-Flash）题号、公式、配图位置都读对了，7～12 秒；
    PaddleOCR 把公式认成 `1^^{2}`、`11+3`（docs/tech/ai-gateway.md 6.2）。
    """

    name = "auto"

    def __init__(self, primary: VlmExtractor | None, fallback: LayoutExtractor | None) -> None:
        self._primary = primary
        self._fallback = fallback

    async def extract(self, image: np.ndarray, *, mode: Mode) -> Extraction:
        if self._primary is not None and self._primary.available:
            try:
                read = await self._primary.extract(image, mode=mode)
                if read.drafts or self._fallback is None:
                    return read
            except (SkillError, ModelUnavailableError) as error:
                log.warning("vlm read failed: %s", error)
        if self._fallback is None:
            raise EngineUnavailableError("no recognition engine available")
        return await self._fallback.extract(image, mode=mode)


class PaddleFirstExtractor:
    """版面引擎为主，视觉大模型兜底：没切出题，或平均置信度低于阈值时改用视觉大模型
    （OCR_ENGINE=paddle_first，auto 改成视觉大模型为主之前的行为）。"""

    name = "paddle_first"

    def __init__(
        self,
        primary: LayoutExtractor | None,
        fallback: VlmExtractor | None,
        threshold: float = 0.75,
    ) -> None:
        self._primary = primary
        self._fallback = fallback
        self._threshold = threshold

    async def extract(self, image: np.ndarray, *, mode: Mode) -> Extraction:
        result: Extraction | None = None
        if self._primary is not None:
            try:
                result = await self._primary.extract(image, mode=mode)
            except EngineUnavailableError as error:
                log.warning("layout engine unavailable: %s", error)
        if (
            self._fallback is not None
            and self._fallback.available
            and _weak(result, self._threshold)
        ):
            # 版面引擎矫正过整页时，在矫正后的图上读题，坐标才能对上
            source = result.page if result is not None else image
            try:
                read = await self._fallback.extract(source, mode=mode)
                if read.drafts:
                    rectified = result.rectified if result is not None else False
                    # 模型读的页面可能又被转正过（read.page）：框是相对它的，页面图要跟着它走
                    return Extraction(read.drafts, read.page, rectified or read.rectified, "vlm")
            except (SkillError, ModelUnavailableError) as error:
                log.warning("vlm fallback failed: %s", error)
        if result is None:
            raise EngineUnavailableError("no recognition engine available")
        return result


def _weak(result: Extraction | None, threshold: float) -> bool:
    if result is None or not result.drafts:
        return True
    return sum(d.confidence for d in result.drafts) / len(result.drafts) < threshold


# ---------------------------------------------------------------- 知识点


class ClassifyResult(BaseModel):
    items: list[list[str]] = Field(description="与输入题目一一对应，每道题 1～3 个知识点 ID")


@dataclass(frozen=True)
class ClassifyInput:
    stems: list[str]
    catalog: str


CLASSIFY_SKILL = Skill[ClassifyInput, ClassifyResult](
    policies=(LEARNING_RULES,),
    name="problem.classify",
    tier=Tier.light,
    instructions="为每道初中数学题选出 1～3 个知识点。只能从给出的知识点目录中选 ID，按相关程度排序。",
    build_messages=lambda data: [
        ChatMessage.user(
            f"知识点目录：\n{data.catalog}\n\n"
            + "\n".join(
                student_content(f"第 {i + 1} 题", stem) for i, stem in enumerate(data.stems)
            )
        )
    ],
    output=ClassifyResult,
    temperature=0.0,
    max_tokens=800,
    max_steps=2,
)


class RecognitionService:
    def __init__(
        self,
        *,
        extractor: Extractor,
        bank: QuestionBank,
        files: FileStore,
        harness: Harness,
        knowledge: Sequence[KnowledgePoint],
        prefetch: Callable[[Problem, Grade], object] | None = None,
    ) -> None:
        self._extractor = extractor
        self._bank = bank
        self._files = files
        self._harness = harness
        self._knowledge = list(knowledge)
        self._knowledge_ids = {p.id for p in self._knowledge}
        # 识到单独一道题时通知讲题服务预热备课（ai-gateway.md 5.8）
        self._prefetch = prefetch

    async def recognize(
        self, data: bytes, *, mode: Mode, grade: Grade | None = None
    ) -> RecognitionResponse:
        image = limit(decode(data), MAX_SIDE[mode])
        extraction = await self._extractor.extract(image, mode=mode)
        page = extraction.page
        height, width = page.shape[:2]
        page_info = None
        if extraction.rectified:
            file_id = self._files.save(encode_jpeg(page), prefix="pg", suffix="jpg")
            page_info = PageImage(url=FileStore.url(file_id), width=width, height=height)

        drafts = extraction.drafts
        problems = [self._to_problem(draft, page, grade, []) for draft in drafts]
        log.info(
            "recognized %d problems (engine=%s, mode=%s, rectified=%s)",
            len(problems),
            extraction.engine,
            mode,
            extraction.rectified,
        )
        # 单题模式识到一道题：学生多半马上就要讲，趁他确认题目的时间先备课
        if (
            self._prefetch is not None
            and grade is not None
            and mode == "single"
            and len(problems) == 1
        ):
            self._prefetch(problems[0], grade)
        # 命中题库的知识点已校对；未命中题的分类与后台备课并行，按原位置回填。
        missing = [i for i, problem in enumerate(problems) if not problem.bank_hit]
        knowledge = await self._classify([drafts[i].stem for i in missing])
        for index, ids in zip(missing, knowledge, strict=True):
            problems[index] = problems[index].model_copy(update={"knowledge_point_ids": ids})
        return RecognitionResponse(problems=problems, page=page_info)

    def _to_problem(
        self, draft: QuestionDraft, page: np.ndarray, grade: Grade | None, knowledge: list[str]
    ) -> RecognizedProblem:
        height, width = page.shape[:2]
        figures = [
            Figure(
                id=f"fig{i + 1}",
                url=FileStore.url(
                    self._files.save(encode_png(crop(page, box)), prefix="fig", suffix="png")
                ),
            )
            for i, box in enumerate(draft.figure_boxes)
        ]
        region = None
        if draft.bbox is not None:
            x0, y0, x1, y1 = draft.bbox
            region = Region(
                x=_clamp(x0 / width),
                y=_clamp(y0 / height),
                width=_clamp((x1 - x0) / width),
                height=_clamp((y1 - y0) / height),
            )
        info = RecognitionInfo(
            label=draft.label, section=draft.section, region=region, confidence=draft.confidence
        )
        match = self._bank.search(draft.stem, [text for _, text in draft.options])
        if match is not None:
            # 命中题库：用校对过的题干、标准答案和配图讲解（题库的图是干净的原图，和标准答案对得上；
            # 照片裁出来的图只在题库题没有配图时留着）
            base = match.entry.problem
            return RecognizedProblem(
                **base.model_dump(exclude={"figures", "bank_hit", "grade"}),
                grade=base.grade or grade,
                figures=base.figures or figures,
                bank_hit=True,
                recognition=info,
            )
        return RecognizedProblem(
            id=f"prb_{secrets.token_hex(6)}",
            grade=grade,
            type=draft.type,
            stem=draft.stem,
            options=[ProblemOption(key=k, text=t) for k, t in draft.options],
            figures=figures,
            knowledge_point_ids=knowledge,
            recognition=info,
        )

    async def _classify(self, stems: list[str]) -> list[list[str]]:
        if not stems:
            return []
        if self._harness.available(Tier.light):
            catalog = "\n".join(f"{p.id}：{p.name}" for p in self._knowledge)
            try:
                result = await asyncio.wait_for(
                    self._harness.run(CLASSIFY_SKILL, ClassifyInput(stems, catalog)), timeout=10
                )
                if len(result.items) == len(stems):
                    return [
                        [k for k in ids if k in self._knowledge_ids][:3] for ids in result.items
                    ]
            except (TimeoutError, SkillError, ModelUnavailableError) as error:
                log.info("classify fell back to keywords: %s", error)
        return [self._keywords(stem) for stem in stems]

    def _keywords(self, stem: str) -> list[str]:
        """离线时的简单匹配：知识点名称（或其中较长的核心词）出现在题干里。"""
        found: list[str] = []
        for point in self._knowledge:
            words = [point.name, *re.split(r"[的与和及、]", point.name)]
            if any(len(w) >= 3 and w in stem for w in words):
                found.append(point.id)
        return found[:3]


def _clamp(value: float) -> float:
    return round(min(1.0, max(0.0, value)), 4)
