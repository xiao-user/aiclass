"""教学诊断的领域准入；Harness 只负责把准入结果原子提交。

目标映射是服务端审定材料，不接收模型自行标注的“相关性证明”。
审定探针也只支持本题的诊断，不证明长期掌握或因果根因。
"""

from __future__ import annotations

from typing import TYPE_CHECKING, Literal
from uuid import uuid4

from pydantic import BaseModel, Field

if TYPE_CHECKING:
    from .agent import Evidence
    from .script import TutorScript

POLICY_VERSION = "3"
STRONG_STATES = ("confirmed", "ruled_out", "repaired")


class DiagnosisUpdate(BaseModel):
    misconception: str | None = Field(
        default=None, description="误解库的编号；库里没有写 new，并在 note 里一句话写清"
    )
    hypothesis_id: str | None = Field(
        default=None, max_length=80, description="更新已有假设时填上下文中的实例 ID；新增假设不填"
    )
    status: Literal["suspected", "confirmed", "ruled_out", "repaired"]
    note: str = Field(default="", max_length=120)
    support_ids: list[str] = Field(default_factory=list, max_length=12)
    contradict_ids: list[str] = Field(default_factory=list, max_length=12)


def migrate(history: list[dict]) -> list[dict]:
    """旧记录不追认准入；new 的身份不可从文案相似性重建。"""
    result = []
    lineage: dict[str, dict] = {}
    for i, original in enumerate(history):
        note = dict(original)
        key = note.get("misconception")
        identity = note.setdefault(
            "hypothesis_id", f"library:{key}" if key and key != "new" else f"legacy:{i}"
        )
        prior = lineage.get(identity, {})
        # 反证与纠正的时序是事实；降为 suspected 或历史裁剪都不能让它们消失。
        resolved = note.get("legacy_status", note.get("status")) in ("repaired", "ruled_out")
        note["counterevidence_ids"] = list(
            dict.fromkeys(
                prior.get("counterevidence_ids", [])
                + note.get("counterevidence_ids", [])
                + note.get("contradict_ids", [])
                + (note.get("support_ids", []) if resolved else [])
            )
        )
        note["reconsider_after_turn"] = max(
            prior.get("reconsider_after_turn", 0),
            note.get("reconsider_after_turn", 0),
            note.get("turn", 0) if resolved else 0,
        )
        if note.get("policy_version") != POLICY_VERSION and note.get("status") in STRONG_STATES:
            note["legacy_status"] = note["status"]
            note["status"] = "suspected"
        lineage[identity] = note
        result.append(note)
    return result


def current(history: list[dict], evidence: list[Evidence]) -> list[dict]:
    latest: dict[str, dict] = {}
    available = {e.id for e in evidence if e.submitted}
    for note in migrate(history):
        key = note["hypothesis_id"]
        latest.pop(key, None)
        latest[key] = note
    for note in latest.values():
        missing = sorted(
            set(
                note.get("support_ids", [])
                + note.get("contradict_ids", [])
                + note.get("confirmation_ids", [])
                + note.get("counterevidence_ids", [])
            )
            - available
        )
        if missing:
            note["unavailable_ids"] = missing
            if note["status"] in STRONG_STATES:
                note["status"] = "suspected"
    return list(latest.values())


def admit(
    update: DiagnosisUpdate,
    *,
    evidence: list[Evidence],
    script: TutorScript,
    history: list[dict],
    turn: int,
) -> tuple[dict | None, str]:
    key = update.misconception
    if key != "new" and script.misconception(key) is None:
        return None, "unknown_misconception"
    if key == "new" and not update.note.strip():
        return None, "missing_hypothesis_description"
    supports, counters = (
        list(dict.fromkeys(update.support_ids)),
        list(dict.fromkeys(update.contradict_ids)),
    )
    if not supports:
        return None, "explicit_support_required"
    if set(supports) & set(counters):
        return None, "overlapping_evidence"
    available = {e.id: e for e in evidence if e.submitted}
    if any(i not in available for i in (*supports, *counters)):
        return None, "evidence_unavailable_or_unsubmitted"
    previous = current(history, evidence)
    identity = update.hypothesis_id
    if identity is None and key != "new":
        identity = f"library:{key}"
    prior = next((n for n in previous if n["hypothesis_id"] == identity), None)
    if update.hypothesis_id and (prior is None or prior.get("misconception") != key):
        return None, "unknown_or_mismatched_hypothesis"
    if update.status in STRONG_STATES:
        if key == "new":
            return None, "reviewed_probe_required"
        if counters:
            return None, "unresolved_counterevidence"
        historical_counters = prior.get("counterevidence_ids", []) if prior else []
        if any(eid not in available for eid in historical_counters):
            return None, "historical_evidence_unavailable"
        if update.status == "confirmed":
            boundary = max(
                [prior.get("reconsider_after_turn", 0) if prior else 0]
                + [available[eid].turn for eid in historical_counters]
            )
            if (historical_counters or boundary) and any(
                available[eid].turn <= boundary for eid in supports
            ):
                return None, "newer_error_signal_required"
        if update.status == "repaired" and (prior is None or prior["status"] != "confirmed"):
            return None, "repair_requires_current_confirmation"
        if update.status == "ruled_out" and prior is None:
            return None, "exclusion_requires_existing_hypothesis"
        for eid in supports:
            item = available[eid]
            step = script.step(item.resource_id)
            if step is None or key not in step.diagnosis_targets:
                return None, "reviewed_probe_required"
            reference = script.assessment if step.final else step.assessment
            if (
                not item.objective
                or item.source not in ("program", "check")
                or not item.reference_assessment.eligible
                or not reference.eligible
            ):
                return None, "verified_judgment_required"
            if update.status == "confirmed":
                if item.verdict not in ("incorrect", "partial") or item.misconception != key:
                    return None, "matching_error_signal_required"
            elif (
                item.verdict != "correct"
                or item.assisted
                or prior is None
                or item.turn <= prior.get("turn", 0)
            ):
                return None, "later_independent_probe_required"
    confirmation_ids = (
        supports
        if update.status == "confirmed"
        else (prior.get("confirmation_ids", []) if prior else [])
    )
    resolved = update.status in ("repaired", "ruled_out")
    counterevidence_ids = list(
        dict.fromkeys(
            (prior.get("counterevidence_ids", []) if prior else [])
            + counters
            + (supports if resolved else [])
        )
    )
    return {
        "confirmation_ids": confirmation_ids,
        "counterevidence_ids": counterevidence_ids,
        "reconsider_after_turn": max(
            prior.get("reconsider_after_turn", 0) if prior else 0, turn if resolved else 0
        ),
        "hypothesis_id": identity or f"hypothesis:{uuid4().hex}",
        "misconception": key,
        "status": update.status,
        "note": update.note,
        "support_ids": supports,
        "contradict_ids": counters,
        "source": "agent",
        "policy_version": POLICY_VERSION,
        "turn": turn,
    }, "accepted"


def attributed(script: TutorScript, history: list[dict], evidence: list[Evidence]):
    """这次讲题的结果归到哪条误解（结果的 diagnosis、错因、收尾的细则候选、提交前核对共用）。

    1. 教研审定准入的确认 / 已纠正（最近的那条）；
    2. 没有时，已提交、可作客观证据的错答（练习入口、原题最终核对、备课后核验过的教学检查点等
       答案已核验的作答）命中误解库
       次数最多的那条，一样多取先出现的；被审定探针排除的不取。这是 AI 依据误解库的判断，不是确认：
       内部诊断状态不变，模型自己读出的判定、未核验小问上的错答都不参与（2026-11-05）。
    不把原题做对或 repaired 翻译成长期掌握。"""
    notes = current(history, evidence)
    for note in reversed(notes):
        if note["status"] not in ("confirmed", "repaired"):
            continue
        found = script.misconception(note.get("misconception"))
        if found is not None:
            return found
    excluded = {note.get("misconception") for note in notes if note["status"] == "ruled_out"}
    hits: dict[str, int] = {}  # 按第一次出现的顺序
    for item in evidence:
        key = item.misconception
        if (
            key
            and item.submitted
            and item.objective
            and item.verdict == "incorrect"
            and key not in excluded
            and script.misconception(key) is not None
        ):
            hits[key] = hits.get(key, 0) + 1
    if not hits:
        return None
    most = max(hits.values())
    return script.misconception(next(key for key, count in hits.items() if count == most))


def description(script: TutorScript, history: list[dict], evidence: list[Evidence]) -> str | None:
    found = attributed(script, history, evidence)
    return found.description if found is not None else None
