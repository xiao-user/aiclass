"""同一录制原文分别经旧路径和增量路径，比较完整 wire 与实际文件。"""

import copy
import json

import numpy as np
import pytest

from aigateway.bank import BankEntry, LocalQuestionBank
from aigateway.content import KnowledgePoint
from aigateway.harness import Harness
from aigateway.harness.models import ModelRouter, ScriptedModel, Tier
from aigateway.harness.models.scripted import ScriptedReply
from aigateway.harness.tools import ToolRegistry
from aigateway.protocol.base import Grade
from aigateway.protocol.problem import Problem, ProblemFigure
from aigateway.recognition.engines import FakeLineEngine, FakeOrientationEngine
from aigateway.recognition.files import FileStore
from aigateway.recognition.imaging import decode, encode_png
from aigateway.recognition.service import RecognitionService, VlmExtractor

from .samples import HEIGHT, LINES, MODEL_READ, WIDTH


def fold(events):
    result = {"problems": []}
    for event in events:
        wire = event.to_wire()
        if event.event == "page":
            result.pop("page", None)
            if "page" in wire:
                result["page"] = wire["page"]
        elif event.event == "problem":
            assert "region" not in wire["problem"]["recognition"]
            result["problems"].append(wire["problem"])
        elif event.event == "regions":
            assert len(wire["items"]) == len(result["problems"])
            for item, problem in zip(wire["items"], result["problems"], strict=True):
                if "region" in item:
                    problem["recognition"]["region"] = item["region"]
    assert events[-1].event == "done"
    assert events[-1].count == len(result["problems"])
    return result


@pytest.mark.parametrize("turned", [False, True])
@pytest.mark.parametrize("refined", [False, True])
@pytest.mark.parametrize("columns", [False, True])
@pytest.mark.parametrize("chunk_size", [1, 31])
async def test_recorded_read_full_wire_and_crop_bytes_match_old_path(
    tmp_path, monkeypatch, turned, refined, columns, chunk_size
):
    monkeypatch.setattr("secrets.token_hex", lambda n: "a" * (2 * n))
    recorded = copy.deepcopy(MODEL_READ)
    first, second = recorded["questions"]
    second["stem"] = "一个长方形的周长是30厘米 长比宽多3厘米求这个长方形的面积"
    first.update(
        label=" ",
        stem="1. 计算 $\\frac{1}{2}$ 并化简",
        type="choice",
        options=[{"key": "A", "text": " $\\sqrt{2}$ "}],
        figure_boxes=[[100, 150, 300, 190]],
    )
    if columns:
        first["box"] = [60, 140, 460, 180]
        second["box"] = [540, 230, 940, 290]
    recorded["questions"].insert(1, {**first, "stem": "  ", "label": ""})
    raw = json.dumps(recorded, ensure_ascii=False)
    bank = LocalQuestionBank(
        [
            BankEntry(
                Problem(
                    id="bank",
                    stem=second["stem"],
                    knowledge_point_ids=["bank-kp"],
                    figures=[ProblemFigure(id="bank-figure", url="/v1/problems/figures/exam.png")],
                )
            )
        ]
    )
    pixels = np.arange(HEIGHT * WIDTH * 3, dtype=np.uint8).reshape(HEIGHT, WIDTH, 3)
    photo = encode_png(pixels)
    results, files = [], []
    for streaming in (False, True):
        model = ScriptedModel([ScriptedReply(raw, chunk_size=chunk_size)])
        harness = Harness(
            ModelRouter(
                {Tier.vision: [model], Tier.light: [ScriptedModel(['{"items":[["fraction"]]}'])]}
            ),
            ToolRegistry(),
        )
        root = tmp_path / str(streaming)
        service = RecognitionService(
            extractor=VlmExtractor(
                harness,
                FakeLineEngine(LINES) if refined else None,
                orientation=FakeOrientationEngine(90 if turned else 0),
            ),
            harness=harness,
            bank=bank,
            files=FileStore(root),
            knowledge=[KnowledgePoint("fraction", "分数")],
        )
        if streaming:
            results.append(
                fold([e async for e in service.recognize_stream(decode(photo), grade=Grade.grade7)])
            )
        else:
            results.append(
                (await service.recognize(photo, mode="page", grade=Grade.grade7)).to_wire()
            )
        files.append({p.name: p.read_bytes() for p in root.iterdir()})
    assert [p["bankHit"] for p in results[0]["problems"]] == [False, True]
    assert results[0]["problems"][0]["knowledgePointIds"] == ["fraction"]
    assert results[0] == results[1]
    assert files[0] == files[1]
