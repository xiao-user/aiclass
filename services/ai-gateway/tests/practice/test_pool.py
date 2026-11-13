"""题池里 AI 出的题（docs/tech/ai-item-generation.md 2.4、2.5、6.4）：读文件、进练习、题库题优先、
一组里同一模板最多两道、举报和自动下架、下架以后不计学情。"""

import json
from contextlib import contextmanager

import pytest

from aigateway.bank import BankEntry, Reference
from aigateway.bank.search import LocalQuestionBank
from aigateway.content import KnowledgePoint
from aigateway.ops import client_label
from aigateway.practice import GeneratedRecord, PracticeQuality, PracticeService, UnknownProblem
from aigateway.practice.pool import dump_pool, load_pool, pool_id
from aigateway.practice.skill_tags import SkillTag
from aigateway.protocol.base import Grade, ProblemType
from aigateway.protocol.practice import Answer, CheckRequest, RecommendRequest
from aigateway.protocol.problem import Problem, ProblemOption

SKILL = "m8a-fraction.integer-exponent"
POINTS = [KnowledgePoint("m8a-fraction", "分式", "grade8")]
LAYERS = ["structure", "program", "faithful", "solver", "dedupe", "safety"]


def record(
    stem: str,
    *,
    family: str = "fam-a",
    difficulty: int = 1,
    options: tuple[tuple[str, str], ...] = (),
    answer: tuple[str, str] = ("number", "1/9"),
    **overrides,
) -> GeneratedRecord:
    data = {
        "id": pool_id(stem, list(options), *answer),
        "grade": "grade8",
        "type": "choice" if options else "fill",
        "stem": stem,
        "options": [{"key": k, "text": t} for k, t in options],
        "answer": {"kind": answer[0], "value": answer[1]},
        "analysis": "程序写的解析",
        "kp": ["m8a-fraction"],
        "difficulty": difficulty,
        "source": {"dataset": "aiclass-generated", "license": "internal", "id": family},
        "template": family,
        "params": {},
        "skill": SKILL,
        "verification": {
            "layers": LAYERS,
            "solver_models": ["scripted"],
            "solver_agree": 3,
            "solver_runs": 3,
            "run": "test",
            "at": "2026-11-12T12:00:00",
        },
    }
    data.update(overrides)
    return GeneratedRecord.model_validate(data)


def bank_entry(pid: str, stem: str) -> BankEntry:
    return BankEntry(
        problem=Problem(
            id=pid,
            grade=Grade.grade8,
            type=ProblemType.fill,
            stem=stem,
            knowledge_point_ids=["m8a-fraction"],
        ),
        reference=Reference(kind="number", value="1", analysis="题库的解析"),
        difficulty=1,
    )


BANK = [bank_entry("bank-1", "计算 $3^0$"), bank_entry("bank-2", "计算 $5^0$")]
TAGS = {"bank-1": SkillTag(SKILL), "bank-2": SkillTag(SKILL)}
POOL = [
    record("计算：$3^{-2}=$ ____"),
    record("计算：$2^{-3}=$ ____", answer=("number", "1/8")),
    record("计算：$4^{-1}=$ ____", answer=("number", "1/4")),
    record(
        "计算 $2^{-1}$ 的结果是（　　）",
        family="fam-b",
        options=(("a", "$\\frac{1}{2}$"), ("b", "$-2$"), ("c", "$-\\frac{1}{2}$"), ("d", "$2$")),
        answer=("choice", "a"),
    ),
]


def service(pool=POOL, quality=None) -> PracticeService:
    return PracticeService(
        LocalQuestionBank(BANK), POINTS, skill_tags=TAGS, pool=pool, quality=quality
    )


def skill_request(size=4, seen=()) -> RecommendRequest:
    return RecommendRequest(
        grade=Grade.grade8,
        mastery=[{"kp": "m8a-fraction", "theta": 0.0, "n": 4}],
        kinds=["chapter"],
        kp="m8a-fraction",
        skill=SKILL,
        size=size,
        seen=list(seen),
    )


@contextmanager
def as_client(label: str):
    token = client_label.set(label)
    try:
        yield
    finally:
        client_label.reset(token)


# ---------------------------------------------------------------- 读题池


def test_a_verified_record_round_trips_through_the_pool_file(tmp_path):
    path = tmp_path / "generated" / "items.jsonl"
    dump_pool(POOL, path)
    assert [r.id for r in load_pool(path)] == [r.id for r in POOL]


def test_no_pool_file_means_an_empty_pool(tmp_path):
    assert load_pool(tmp_path / "generated" / "items.jsonl") == []


@pytest.mark.parametrize(
    "change",
    [
        {"id": "ai-000000000000"},  # 题号和内容对不上（手改过题干、选项或答案）
        {"stem": "改过的题干"},
        {
            "verification": {
                "layers": LAYERS[:-1],
                "solver_agree": 3,
                "solver_runs": 3,
                "run": "t",
                "at": "t",
            }
        },
        {
            "verification": {
                "layers": LAYERS,
                "solver_agree": 2,
                "solver_runs": 3,
                "run": "t",
                "at": "t",
            }
        },
        {
            "verification": {
                "layers": LAYERS,
                "solver_agree": 0,
                "solver_runs": 0,
                "run": "t",
                "at": "t",
            }
        },
        {"figures": [{"file": "cmm-1.jpg"}]},
        {"kp": ["m9a-circle"]},  # 细则的章不在 kp 里
        {"difficulty": None},
    ],
)
def test_records_that_are_not_fully_verified_or_were_edited_are_skipped(tmp_path, change):
    good = POOL[0].model_dump(mode="json")
    path = tmp_path / "items.jsonl"
    path.write_text(json.dumps({**good, **change}, ensure_ascii=False) + "\n", "utf-8")
    assert load_pool(path) == []


# ---------------------------------------------------------------- 进练习


def test_ai_problems_fill_in_only_after_the_bank_problems_of_the_same_band():
    (pset,) = service().recommend(skill_request(size=4))
    origins = [p.origin for p in pset.problems]
    assert origins[:2] == [None, None] and origins[2:] == ["ai", "ai"]
    assert {p.id for p in pset.problems[:2]} == {"bank-1", "bank-2"}
    assert pset.skill == SKILL and pset.skill_matched == 4


def test_one_template_gives_at_most_two_problems_in_a_set():
    (pset,) = service().recommend(skill_request(size=6, seen=["bank-1", "bank-2"]))
    families = [
        p.id for p in pset.problems if p.id in {r.id for r in POOL if r.template == "fam-a"}
    ]
    assert (
        len(pset.problems) == 3 and len(families) == 2
    )  # fam-a 两道 + fam-b 一道，没有第三道 fam-a


def test_an_ai_problem_says_where_it_comes_from_and_still_hides_the_answer():
    svc = service()
    (problem,) = svc.get_problems([POOL[0].id])
    wire = problem.to_wire()
    assert wire["origin"] == "ai" and wire["answerStatus"] == "verified" and wire["bankHit"]
    assert not {"answer", "analysis", "solution", "reference"} & set(wire)
    (bank,) = svc.get_problems(["bank-1"])
    assert "origin" not in bank.to_wire() and "answerStatus" not in bank.to_wire()


def test_bank_overviews_and_listings_leave_the_ai_problems_out():
    svc = service()
    (stat,) = svc.kp_stats()
    total, problems = svc.list_problems("m8a-fraction")
    assert stat.total == total == 2 and {p.id for p in problems} == {"bank-1", "bank-2"}
    assert len(svc) == 2 and svc.ai_count == 4


def test_checking_an_ai_problem_counts_as_evidence_and_says_it_is_ai():
    svc = service()
    response = svc.check(
        CheckRequest(
            problem_id=POOL[0].id, answer=Answer(kind="number", value="1/9"), predicted=0.7
        )
    )
    assert response.correct and response.evidence and response.origin == "ai"
    assert response.kp == ["m8a-fraction"] and response.difficulty == 1


# ---------------------------------------------------------------- 举报、下架


def test_two_different_clients_reporting_a_problem_take_it_down():
    svc = service()
    target = POOL[0].id
    with as_client("ipad-a"):
        assert svc.report(target, "wrong_answer").suspended is False
        assert svc.report(target, "wrong_answer").suspended is False  # 同一个令牌报两次不算两个人
    with as_client("ipad-b"):
        assert svc.report(target, "unclear").suspended is True
    assert svc.get_problems([target]) == []
    (pset,) = svc.recommend(skill_request(size=6))
    assert target not in {p.id for p in pset.problems}
    late = svc.check(CheckRequest(problem_id=target, answer=Answer(kind="number", value="1/9")))
    assert late.correct and late.evidence is False  # 还在进行中的组里遇到：照常判分，不计学情


def test_reporting_an_unknown_problem_is_an_error():
    with pytest.raises(UnknownProblem):
        service().report("nope", "other")


def test_each_client_can_only_report_so_many_problems_a_day():
    svc = service(quality=PracticeQuality(daily_report_cap=1))
    with as_client("ipad-a"):
        assert svc.report("bank-1", "display").accepted
        refused = svc.report("bank-2", "display")
    assert not refused.accepted and refused.retry_after_s and refused.retry_after_s > 0


def test_an_ai_problem_whose_wrong_option_most_students_pick_is_taken_down():
    svc = service()
    choice = POOL[3]
    for i in range(20):
        picked = "b" if i < 12 else "a"
        svc.check(CheckRequest(problem_id=choice.id, answer=Answer(kind="choice", value=picked)))
    assert svc.get_problems([choice.id]) == []


def test_a_bank_problem_is_never_taken_down_by_its_answer_statistics():
    svc = service()
    for _ in range(30):
        svc.check(CheckRequest(problem_id="bank-1", answer=Answer(kind="number", value="7")))
    assert [p.id for p in svc.get_problems(["bank-1"])] == ["bank-1"]


def test_reports_and_take_downs_survive_a_restart(tmp_path):
    first = PracticeQuality(tmp_path)
    first.report("bank-1", "wrong_answer", "ipad-a")
    again = PracticeQuality(tmp_path)  # 重启：还记得 ipad-a 报过
    assert again.report("bank-1", "wrong_answer", "ipad-b").suspended
    assert PracticeQuality(tmp_path).is_suspended("bank-1")
    rows = (tmp_path / "reports.jsonl").read_text("utf-8").splitlines()
    assert len(rows) == 2 and json.loads(rows[0])["reason"] == "wrong_answer"


def test_answers_are_logged_without_any_client_label(tmp_path):
    svc = service(quality=PracticeQuality(tmp_path))
    with as_client("ipad-secret"):
        svc.check(
            CheckRequest(
                problem_id=POOL[0].id, answer=Answer(kind="number", value="2"), predicted=0.66
            )
        )
    (row,) = [
        json.loads(line) for line in (tmp_path / "responses.jsonl").read_text("utf-8").splitlines()
    ]
    assert row["id"] == POOL[0].id and row["ai"] and row["predicted"] == 0.66 and not row["correct"]
    assert "ipad-secret" not in json.dumps(row)


def test_options_of_a_generated_choice_problem_come_through_unchanged():
    (problem,) = service().get_problems([POOL[3].id])
    assert problem.options == [
        ProblemOption(key=k, text=t) for k, t in (o.model_dump().values() for o in POOL[3].options)
    ]


def test_the_tutor_finds_an_ai_problem_by_id_but_photo_matching_never_sees_it():
    from aigateway.practice import PoolLookup

    lookup = PoolLookup(LocalQuestionBank(BANK), POOL)
    found = lookup.by_id(POOL[0].id)
    assert found is not None and found.reference.value == "1/9"  # 讲题用核验过的标准答案
    assert lookup.by_id("bank-1").problem.id == "bank-1"
    assert lookup.search(POOL[0].stem) is None  # 识题检索只看题库
    assert len(lookup) == 2
