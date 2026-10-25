"""识题收尾：题库命中跳过分类，单题预热与未命中题分类并行。"""

import asyncio
import json

import numpy as np
import pytest

from aigateway.bank import BankEntry, LocalQuestionBank
from aigateway.content import KnowledgePoint
from aigateway.harness import Harness, SkillError
from aigateway.harness.models import ModelRouter, ModelUnavailableError, ScriptedModel, Tier
from aigateway.harness.tools import ToolRegistry
from aigateway.protocol.base import Grade
from aigateway.protocol.problem import Problem, ProblemOption
from aigateway.recognition.files import FileStore
from aigateway.recognition.imaging import encode_png
from aigateway.recognition.layout import Extraction, QuestionDraft
from aigateway.recognition.service import CLASSIFY_SKILL, ClassifyResult, RecognitionService
from aigateway.tutor.planning import plan_key

BANK_STEM = "已知三角形的三条边长分别是 3、4、5，求它的周长。"
FIRST_STEM = "解一元一次方程 $2x+1=7$。"
SECOND_STEM = "利用勾股定理计算直角三角形的斜边长度。"
KNOWLEDGE = [KnowledgePoint("equation", "一元一次方程"), KnowledgePoint("triangle", "勾股定理")]


class Extractor:
    name = "fake"

    def __init__(self, drafts):
        self.drafts = drafts

    async def extract(self, image, *, mode):
        return Extraction(self.drafts, image, False, self.name)


def service_for(tmp_path, drafts, *, harness=None, prefetch=None):
    bank = LocalQuestionBank(
        [BankEntry(Problem(id="bank", stem=BANK_STEM, knowledge_point_ids=["bank-kp"]))]
    )
    return RecognitionService(
        extractor=Extractor(drafts),
        bank=bank,
        files=FileStore(tmp_path / "files"),
        harness=harness if harness is not None else Harness(ModelRouter({}), ToolRegistry()),
        knowledge=KNOWLEDGE,
        prefetch=prefetch,
    )


def photo():
    return encode_png(np.full((200, 200, 3), 255, np.uint8))


async def test_all_bank_hits_make_no_classification_calls(tmp_path):
    model = ScriptedModel([])
    service = service_for(
        tmp_path,
        [QuestionDraft(BANK_STEM, label=str(i)) for i in range(3)],
        harness=Harness(ModelRouter({Tier.light: [model]}), ToolRegistry()),
    )
    result = await service.recognize(photo(), mode="page", grade=Grade.grade8)
    assert model.requests == []
    assert [p.recognition.label for p in result.problems] == ["0", "1", "2"]
    assert all(p.bank_hit and p.knowledge_point_ids == ["bank-kp"] for p in result.problems)


async def test_mixed_page_classifies_only_misses_and_fills_the_correct_positions(tmp_path):
    # 与关键词相反的分类，证明回填取自模型且不串题。
    model = ScriptedModel([json.dumps({"items": [["triangle"], ["equation"]]})])
    stems = [BANK_STEM, FIRST_STEM, BANK_STEM, SECOND_STEM]
    service = service_for(
        tmp_path,
        [QuestionDraft(stem, label=str(i)) for i, stem in enumerate(stems)],
        harness=Harness(ModelRouter({Tier.light: [model]}), ToolRegistry()),
    )
    result = await service.recognize(photo(), mode="page", grade=Grade.grade8)
    assert len(model.requests) == 1
    sent = model.requests[0].messages[-1].content
    assert FIRST_STEM in sent and SECOND_STEM in sent and BANK_STEM not in sent
    assert [p.stem for p in result.problems] == stems
    assert [p.bank_hit for p in result.problems] == [True, False, True, False]
    assert [p.knowledge_point_ids for p in result.problems] == [
        ["bank-kp"],
        ["triangle"],
        ["bank-kp"],
        ["equation"],
    ]


async def test_single_prefetch_starts_before_classification_finishes(tmp_path):
    started, release, completed = asyncio.Event(), asyncio.Event(), asyncio.Event()
    tasks, prefetched = [], []

    class BlockingHarness:
        def available(self, tier):
            return True

        async def run(self, skill, data):
            assert skill is CLASSIFY_SKILL and data.stems == [FIRST_STEM]
            started.set()
            await release.wait()
            completed.set()
            return ClassifyResult(items=[["equation"]])

    async def prepare():
        await started.wait()
        assert not completed.is_set()
        release.set()

    def prefetch(problem, grade, textbook):
        assert not completed.is_set()
        assert grade == Grade.grade8
        assert problem.knowledge_point_ids == []
        # 裁图必须已完成，预热拿到的图地址和响应中的完全相同。
        file_id = problem.figures[0].url.rsplit("/", 1)[-1]
        assert (tmp_path / "files" / file_id).exists()
        prefetched.append(problem)
        tasks.append(asyncio.create_task(prepare()))

    service = service_for(
        tmp_path,
        [QuestionDraft(FIRST_STEM, figure_boxes=[(10, 10, 80, 80)])],
        harness=BlockingHarness(),
        prefetch=prefetch,
    )
    try:
        result = await asyncio.wait_for(
            service.recognize(photo(), mode="single", grade=Grade.grade8), timeout=1
        )
        await asyncio.wait_for(asyncio.gather(*tasks), timeout=1)
    finally:
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)
    assert completed.is_set() and len(prefetched) == 1
    final = result.problems[0]
    assert final.knowledge_point_ids == ["equation"]
    assert final.figures == prefetched[0].figures
    assert plan_key(final, Grade.grade8) == plan_key(prefetched[0], Grade.grade8)


def test_plan_key_is_unchanged_by_knowledge_point_ids():
    problem = Problem(id="p", stem=FIRST_STEM, options=[ProblemOption(key="a", text="3")])
    classified = problem.model_copy(update={"knowledge_point_ids": ["equation"]})
    assert plan_key(problem, Grade.grade8) == plan_key(classified, Grade.grade8)


@pytest.mark.parametrize("failure", ["timeout", "skill", "unavailable", "count", "offline"])
async def test_classification_fallback_preserves_bank_hits(tmp_path, monkeypatch, failure):
    calls = []
    cancelled = asyncio.Event()
    original_wait_for = asyncio.wait_for
    timeouts = []

    def quick_timeout(awaitable, *, timeout):
        timeouts.append(timeout)
        return original_wait_for(awaitable, timeout=0.01)

    class FailingHarness:
        def available(self, tier):
            return failure != "offline"

        async def run(self, skill, data):
            calls.append(data.stems)
            if failure == "timeout":
                try:
                    await asyncio.Event().wait()
                finally:
                    cancelled.set()
            if failure == "skill":
                raise SkillError("bad output")
            if failure == "unavailable":
                raise ModelUnavailableError("unavailable")
            return ClassifyResult(items=[])

    if failure == "timeout":
        monkeypatch.setattr("aigateway.recognition.service.asyncio.wait_for", quick_timeout)
    stems = [FIRST_STEM, BANK_STEM, SECOND_STEM]
    service = service_for(
        tmp_path, [QuestionDraft(stem) for stem in stems], harness=FailingHarness()
    )
    result = await service.recognize(photo(), mode="page", grade=Grade.grade8)
    assert [p.stem for p in result.problems] == stems
    assert [p.bank_hit for p in result.problems] == [False, True, False]
    assert [p.knowledge_point_ids for p in result.problems] == [
        ["equation"],
        ["bank-kp"],
        ["triangle"],
    ]
    assert calls == ([] if failure == "offline" else [[FIRST_STEM, SECOND_STEM]])
    if failure == "timeout":
        assert timeouts == [10] and cancelled.is_set()


@pytest.mark.parametrize("bank_hit", [False, True])
@pytest.mark.parametrize(
    ("mode", "count", "grade", "expected"),
    [
        ("single", 1, Grade.grade8, 1),
        ("page", 1, Grade.grade8, 0),
        ("single", 2, Grade.grade8, 0),
        ("single", 1, None, 0),
        ("single", 0, Grade.grade8, 0),
    ],
)
async def test_prefetch_conditions_are_unchanged(tmp_path, bank_hit, mode, count, grade, expected):
    calls = []
    stem = BANK_STEM if bank_hit else FIRST_STEM
    service = service_for(
        tmp_path,
        [QuestionDraft(stem) for _ in range(count)],
        prefetch=lambda problem, grade, textbook: calls.append((problem, grade)),
    )
    await service.recognize(photo(), mode=mode, grade=grade)
    assert len(calls) == expected
    if calls:
        assert calls[0][0].bank_hit == bank_hit and calls[0][1] == grade
