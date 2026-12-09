"""识题流水线（docs/tech/ai-gateway.md §6）：
解码 → 版面与文字（引擎）→ 切题 → 结构化 → 题库与裁图 → 单题预热 → 未命中题分类 → 响应。
"""

from __future__ import annotations

import asyncio
import hashlib
import logging
import re
import secrets
import time
from collections import OrderedDict
from collections.abc import AsyncIterator, Callable, Sequence
from contextlib import aclosing
from dataclasses import dataclass
from typing import Literal, Protocol

import numpy as np
from pydantic import BaseModel, Field, ValidationError

from ..bank import QuestionBank
from ..content import KnowledgePoint
from ..education.policy import LEARNING_RULES, student_content
from ..harness import Harness, Trace
from ..harness.models.base import ChatMessage, ModelUnavailableError, Tier
from ..harness.objects import ItemDone, ObjectDone
from ..harness.runtime import SkillError
from ..harness.skill import Skill
from ..protocol.base import Grade, TextbookEdition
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
from ..protocol.recognition import (
    DoneEvent,
    ErrorEvent,
    PageEvent,
    ProblemEvent,
    RecognitionEvent,
    RegionItem,
    RegionsEvent,
)
from .engines.base import DocumentEngine, EngineUnavailableError, LineEngine, OrientationEngine
from .engines.vlm import READ_SKILL, ReadInput, ReadQuestion, ReadResult, drafts_from_read
from .files import FileStore
from .imaging import crop, data_url, decode, encode_jpeg, encode_png, limit, upright
from .layout import Extraction, QuestionDraft, TextLine
from .refine import refine_boxes
from .segmenter import segment
from .structurer import structure

log = logging.getLogger(__name__)

Mode = Literal["single", "page"]
MAX_SIDE = {"single": 2048, "page": 3000}
ORIENT_MIN_CONFIDENCE = 0.8
ORIENT_TIMEOUT_S = 5.0


@dataclass
class _ReadPage:
    image: np.ndarray
    rectified: bool


@dataclass
class _ReadFinished:
    pass


@dataclass
class _StreamState:
    recognition_id: str
    started: float
    seq: int = 0
    count: int = 0
    revision: int = 0
    stage: Literal["read", "regions", "internal"] = "read"
    page: _ReadPage | None = None
    prefetched: bool = False

    def fields(self) -> dict:
        return {"recognition_id": self.recognition_id, "seq": self.seq + 1}

    def log(self, phase: str) -> None:
        log.info(
            "recognition_id=%s elapsed_s=%.3f phase=%s",
            self.recognition_id,
            time.perf_counter() - self.started,
            phase,
        )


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

    整页模式下，同时让文字行引擎读出每一行文字的位置，模型读完后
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
                reading.cancel()
        return Extraction(drafts, image, turned, self.name)

    async def stream_extract(
        self, image: np.ndarray
    ) -> AsyncIterator[_ReadPage | QuestionDraft | _ReadFinished | Extraction]:
        """逐项转写；全部题到齐后才校准。文字行任务由这一层拥有并回收。"""
        turned = False
        if self._orientation is not None:
            image, turned = await self._upright(image)
        yield _ReadPage(image, turned)
        reading = (
            asyncio.create_task(self._read_lines(image), name="recognition-lines")
            if self._lines is not None
            else None
        )
        drafts: list[QuestionDraft] = []
        processed = 0
        final: dict | None = None
        height, width = image.shape[:2]
        try:
            async with aclosing(
                self._harness.stream_object(
                    READ_SKILL,
                    ReadInput(data_url(image), "page"),
                    stream_items={"questions"},
                    trace=Trace("recognition.read"),
                )
            ) as stream:
                async for event in stream:
                    if isinstance(event, ItemDone) and event.key == "questions":
                        try:
                            question = ReadQuestion.model_validate(event.value)
                        except ValidationError as error:
                            raise SkillError("invalid recognition item") from error
                        if event.index != processed:
                            raise SkillError("missing recognition item")
                        processed += 1
                        converted = drafts_from_read(
                            ReadResult(questions=[question]), width, height
                        )
                        if converted:
                            drafts.extend(converted)
                            yield converted[0]
                    elif isinstance(event, ObjectDone):
                        final = event.value
            if (
                final is None
                or not isinstance(final.get("questions"), list)
                or processed != len(final["questions"])
            ):
                raise SkillError("incomplete recognition output")
            yield _ReadFinished()
            if reading is not None and drafts:
                drafts = self._refine(drafts, await self._wait_for(reading), width, height)
            yield Extraction(drafts, image, turned, self.name)
        finally:
            if reading is not None:
                reading.cancel()
                await asyncio.gather(reading, return_exceptions=True)

    async def _upright(self, image: np.ndarray) -> tuple[np.ndarray, bool]:
        """侧着、倒着的整页转正。返回（图，有没有转过）。"""
        assert self._orientation is not None
        try:
            found = await asyncio.wait_for(
                self._orientation.read_orientation(image), timeout=ORIENT_TIMEOUT_S
            )
        except Exception as error:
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
        except Exception as error:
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
        except Exception:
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
            source = result.page if result is not None else image
            try:
                read = await self._fallback.extract(source, mode=mode)
                if read.drafts:
                    rectified = result.rectified if result is not None else False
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


class _RecognitionCache:
    """按图片内容哈希缓存识别结果，避免重复拍题反复消耗视觉模型与分类 Token。"""

    def __init__(self, *, max_entries: int = 512, ttl_s: float = 86400.0) -> None:
        self._max_entries = max(0, max_entries)
        self._ttl_s = max(0.0, ttl_s)
        self._items: OrderedDict[tuple[str, ...], tuple[float, RecognitionResponse]] = OrderedDict()
        self.hits = 0
        self.misses = 0

    def get(self, key: tuple[str, ...]) -> RecognitionResponse | None:
        if self._max_entries <= 0:
            return None
        entry = self._items.get(key)
        if entry is None:
            self.misses += 1
            return None
        expires_at, value = entry
        if time.monotonic() > expires_at:
            self._items.pop(key, None)
            self.misses += 1
            return None
        self._items.move_to_end(key)
        self.hits += 1
        return value.model_copy(deep=True)

    def put(self, key: tuple[str, ...], value: RecognitionResponse) -> None:
        if self._max_entries <= 0 or not value.problems:
            return
        self._items[key] = (time.monotonic() + self._ttl_s, value.model_copy(deep=True))
        self._items.move_to_end(key)
        while len(self._items) > self._max_entries:
            self._items.popitem(last=False)


class RecognitionService:
    def __init__(
        self,
        *,
        extractor: Extractor,
        bank: QuestionBank,
        files: FileStore,
        harness: Harness,
        knowledge: Sequence[KnowledgePoint],
        prefetch: Callable[[Problem, Grade, TextbookEdition], object] | None = None,
        deadline_s: float = 90.0,
        classify_concurrency: int = 3,
        cache_max_entries: int = 512,
        cache_ttl_s: float = 86400.0,
    ) -> None:
        self._extractor = extractor
        self._bank = bank
        self._files = files
        self._harness = harness
        self._knowledge = list(knowledge)
        self._knowledge_ids = {p.id for p in self._knowledge}
        self._prefetch = prefetch
        self._deadline_s = deadline_s
        self._classify_concurrency = max(1, classify_concurrency)
        self._cache = _RecognitionCache(max_entries=cache_max_entries, ttl_s=cache_ttl_s)

    @property
    def cache_stats(self) -> dict[str, int]:
        return {"hits": self._cache.hits, "misses": self._cache.misses}

    async def recognize(
        self,
        data: bytes,
        *,
        mode: Mode,
        grade: Grade | None = None,
        textbook: TextbookEdition = TextbookEdition.pep,
    ) -> RecognitionResponse:
        cache_key = (
            hashlib.sha256(data).hexdigest(),
            mode,
            grade.value if grade is not None else "",
            textbook.value,
            self._extractor.name,
        )
        cached = self._cache.get(cache_key)
        if cached is not None:
            log.info(
                "recognition cache hit (engine=%s, mode=%s, problems=%d)",
                self._extractor.name,
                mode,
                len(cached.problems),
            )
            return cached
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
        if (
            self._prefetch is not None
            and grade is not None
            and mode == "single"
            and len(problems) == 1
        ):
            self._prefetch(problems[0], grade, textbook)
        missing = [i for i, problem in enumerate(problems) if not problem.bank_hit]
        knowledge = await self._classify([drafts[i].stem for i in missing])
        for index, ids in zip(missing, knowledge, strict=True):
            problems[index] = problems[index].model_copy(update={"knowledge_point_ids": ids})
        response = RecognitionResponse(problems=problems, page=page_info)
        self._cache.put(cache_key, response)
        return response

    async def recognize_stream(
        self,
        image: np.ndarray,
        *,
        grade: Grade | None = None,
        textbook: TextbookEdition = TextbookEdition.pep,
        started: float | None = None,
    ) -> AsyncIterator[RecognitionEvent]:
        """已解码图片的整页流；路由在 SSE 响应头之前解码。"""
        state = _StreamState(
            f"rec_{secrets.token_hex(6)}", started if started is not None else time.perf_counter()
        )
        deadline = asyncio.get_running_loop().time() + max(
            0, self._deadline_s - (time.perf_counter() - state.started)
        )
        try:
            async with aclosing(
                self._stream_page(limit(image, MAX_SIDE["page"]), grade, textbook, state)
            ) as stream:
                while True:
                    try:
                        async with asyncio.timeout_at(deadline):
                            event = await anext(stream)
                    except StopAsyncIteration:
                        break
                    if asyncio.get_running_loop().time() >= deadline:
                        raise TimeoutError
                    state.seq = event.seq
                    if event.event == "problem":
                        state.count += 1
                        if state.count == 1:
                            state.log("first_problem_sent")
                    elif event.event == "regions":
                        state.log("regions_sent")
                    elif event.event == "done":
                        state.log("done")
                    yield event
                    if event.event == "done":
                        return
        except (asyncio.CancelledError, GeneratorExit):
            state.log("cancelled")
            raise
        except Exception as error:
            state.log("error")
            if isinstance(error, SkillError):
                code, message = "invalid_output", "识题输出不完整，请重试。"
            elif isinstance(error, ModelUnavailableError | EngineUnavailableError):
                code, message = "engine_unavailable", "识题引擎暂不可用，请稍后重试。"
            elif isinstance(error, TimeoutError):
                code, message = "timeout", "识题超时，请重试。"
            else:
                code, message = "recognition_failed", "识题失败，请重新拍摄。"
                log.exception("recognition_id=%s recognition failed", state.recognition_id)
            yield ErrorEvent(
                **state.fields(),
                code=code,
                message=message,
                retryable=code != "recognition_failed",
                stage=state.stage,
                count=state.count,
            )

    async def _stream_page(
        self,
        image: np.ndarray,
        grade: Grade | None,
        textbook: TextbookEdition,
        state: _StreamState,
    ) -> AsyncIterator[RecognitionEvent]:
        extractor = self._extractor
        fallback = None
        if isinstance(extractor, AutoExtractor):
            fallback = extractor._fallback
            extractor = extractor._primary
        if extractor is None:
            if fallback is None:
                raise EngineUnavailableError("no recognition engine available")
            extractor, fallback = fallback, None
        try:
            async with aclosing(
                self._stream_attempt(extractor, image, grade, textbook, state)
            ) as stream:
                async for event in stream:
                    yield event
            if state.count or fallback is None:
                return
        except Exception:
            if state.count or fallback is None:
                raise
            log.info("recognition_id=%s trying layout fallback", state.recognition_id)
        if time.perf_counter() - state.started >= self._deadline_s:
            raise TimeoutError
        state.stage = "read"
        async with aclosing(
            self._stream_attempt(fallback, image, grade, textbook, state)
        ) as stream:
            async for event in stream:
                yield event

    async def _extract_stream(
        self, extractor: Extractor, image: np.ndarray
    ) -> AsyncIterator[_ReadPage | QuestionDraft | _ReadFinished | Extraction]:
        if isinstance(extractor, VlmExtractor):
            async with aclosing(extractor.stream_extract(image)) as stream:
                async for event in stream:
                    yield event
        else:
            result = await extractor.extract(image, mode="page")
            yield _ReadPage(result.page, result.rectified)
            for draft in result.drafts:
                yield draft
            yield _ReadFinished()
            yield result

    async def _stream_attempt(
        self,
        extractor: Extractor,
        image: np.ndarray,
        grade: Grade | None,
        textbook: TextbookEdition,
        state: _StreamState,
    ) -> AsyncIterator[RecognitionEvent]:
        semaphore = asyncio.Semaphore(self._classify_concurrency)
        tasks: list[asyncio.Task[RecognizedProblem]] = []
        pending: asyncio.Task | None = None
        extraction: Extraction | None = None
        page: np.ndarray | None = None
        sent = 0

        async def classify(problem: RecognizedProblem, stem: str) -> RecognizedProblem:
            if problem.bank_hit:
                return problem
            async with semaphore:
                ids = (await self._classify([stem]))[0]
            return problem.model_copy(update={"knowledge_point_ids": ids})

        async with aclosing(self._extract_stream(extractor, image)) as stream:
            try:
                reading = True
                while reading or sent < len(tasks):
                    if reading and pending is None:
                        pending = asyncio.create_task(anext(stream), name="recognition-read")
                    waiting = {pending} if pending is not None else set()
                    if sent < len(tasks):
                        waiting.add(tasks[sent])
                    await asyncio.wait(waiting, return_when=asyncio.FIRST_COMPLETED)
                    if pending is not None and pending.done():
                        finished, pending = pending, None
                        try:
                            item = finished.result()
                        except StopAsyncIteration:
                            reading = False
                        else:
                            if isinstance(item, _ReadPage):
                                page = item.image
                                state.log("orientation_completed")
                                previous = state.page
                                if (
                                    previous is None
                                    or previous.rectified != item.rectified
                                    or not np.array_equal(previous.image, page)
                                ):
                                    state.revision += 1
                                    state.page = item
                                    height, width = page.shape[:2]
                                    page_info = None
                                    if item.rectified:
                                        file_id = self._files.save(
                                            encode_jpeg(page), prefix="pg", suffix="jpg"
                                        )
                                        page_info = PageImage(
                                            url=FileStore.url(file_id), width=width, height=height
                                        )
                                    yield PageEvent(
                                        **state.fields(),
                                        page_revision=state.revision,
                                        page=page_info,
                                        width=width,
                                        height=height,
                                    )
                            elif isinstance(item, QuestionDraft):
                                assert page is not None
                                if not tasks:
                                    state.log("first_item_closed")
                                state.stage = "internal"
                                problem = self._to_problem(
                                    item, page, grade, [], include_region=False
                                )
                                state.stage = "read"
                                if not state.prefetched:
                                    state.prefetched = True
                                    if self._prefetch is not None and grade is not None:
                                        try:
                                            self._prefetch(problem, grade, textbook)
                                            state.log("prefetch_registered")
                                        except Exception:
                                            log.exception(
                                                "recognition_id=%s prefetch failed",
                                                state.recognition_id,
                                            )
                                tasks.append(
                                    asyncio.create_task(
                                        classify(problem, item.stem), name="recognition-classify"
                                    )
                                )
                            elif isinstance(item, _ReadFinished):
                                state.stage = "regions"
                                state.log("read_finished")
                            else:
                                extraction = item
                    while sent < len(tasks) and tasks[sent].done():
                        try:
                            problem = tasks[sent].result()
                        except Exception:
                            state.stage = "internal"
                            raise
                        index = state.count
                        sent += 1
                        yield ProblemEvent(
                            **state.fields(),
                            page_revision=state.revision,
                            item_id=f"{state.recognition_id}:{index}",
                            index=index,
                            problem=problem,
                        )
                if extraction is None or len(extraction.drafts) != sent:
                    raise SkillError("incomplete recognition regions")
                if (
                    not sent
                    and isinstance(self._extractor, AutoExtractor)
                    and extractor is self._extractor._primary
                    and self._extractor._fallback is not None
                ):
                    return
                yield RegionsEvent(
                    **state.fields(),
                    page_revision=state.revision,
                    items=[
                        RegionItem(
                            item_id=f"{state.recognition_id}:{i}",
                            index=i,
                            region=_region(draft, extraction.page),
                        )
                        for i, draft in enumerate(extraction.drafts)
                    ],
                )
                yield DoneEvent(**state.fields(), count=state.count)
            finally:
                owned = [*tasks, *([pending] if pending is not None else [])]
                for task in owned:
                    task.cancel()
                await asyncio.gather(*owned, return_exceptions=True)

    def _to_problem(
        self,
        draft: QuestionDraft,
        page: np.ndarray,
        grade: Grade | None,
        knowledge: list[str],
        *,
        include_region: bool = True,
    ) -> RecognizedProblem:
        figures = [
            Figure(
                id=f"fig{i + 1}",
                url=FileStore.url(
                    self._files.save(encode_png(crop(page, box)), prefix="fig", suffix="png")
                ),
            )
            for i, box in enumerate(draft.figure_boxes)
        ]
        region = _region(draft, page) if include_region else None
        info = RecognitionInfo(
            label=draft.label, section=draft.section, region=region, confidence=draft.confidence
        )
        match = self._bank.search(draft.stem, [text for _, text in draft.options])
        if match is not None:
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


def _region(draft: QuestionDraft, page: np.ndarray) -> Region | None:
    if draft.bbox is None:
        return None
    height, width = page.shape[:2]
    x0, y0, x1, y1 = draft.bbox
    return Region(
        x=_clamp(x0 / width),
        y=_clamp(y0 / height),
        width=_clamp((x1 - x0) / width),
        height=_clamp((y1 - y0) / height),
    )


def _clamp(value: float) -> float:
    return round(min(1.0, max(0.0, value)), 4)
