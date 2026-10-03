"""题库：条目文件、检索（数字必须一致）、合并。"""

import time

from aigateway.bank import (
    BankEntry,
    BankRecord,
    LocalQuestionBank,
    Reference,
    SourceInfo,
    dump_records,
    load_bank_dir,
    load_records,
    merge_entries,
    signature,
)
from aigateway.protocol.problem import Problem, ProblemFigure, ProblemOption


def entry(
    problem_id: str, stem: str, options: tuple[str, ...] = (), answer: str = "b"
) -> BankEntry:
    return BankEntry(
        problem=Problem(
            id=problem_id,
            grade="grade7",
            type="choice" if options else "solve",
            stem=stem,
            options=[ProblemOption(key="abcd"[i], text=t) for i, t in enumerate(options)],
        ),
        reference=Reference("choice" if options else "number", answer, "解析"),
        source=SourceInfo("test", "MIT", problem_id),
    )


STEM = "已知关于 $x$ 的方程 $2x+3=11$，则 $x$ 的值是（　　）"
OPTIONS = ("$3$", "$4$", "$5$", "$6$")


def test_ocr_differences_still_find_the_same_problem():
    bank = LocalQuestionBank([entry("p1", STEM, OPTIONS)])
    noisy = "已知关于x的方程 2x+3=11 ，则 x 的值是 ( )"
    match = bank.search(noisy, ["3", "4", "5", "6"])
    assert match is not None and match.entry.problem.id == "p1"


def test_problem_with_different_numbers_is_not_the_same_problem():
    # "计算 3-5" 与 "计算 3+5" 文字相似度很高，但是两道题：宁可不命中，也不能讲错
    bank = LocalQuestionBank([entry("p1", "计算下列各式的值：$(-3)+5-2\\times 4$ 的结果是多少？")])
    assert bank.search("计算下列各式的值：$(-3)-5-2\\times 4$ 的结果是多少？") is None
    assert bank.search("计算下列各式的值：$(-3)+5-2\\times 4$ 的结果是多少？") is not None


def test_same_numbers_but_different_words_is_a_different_problem():
    # 甲乙对调：数字一样，文字相似度 0.895。讲错的代价比多备一次课大得多
    bank = LocalQuestionBank([entry("p1", "甲比乙多 5 本书，两人共有 25 本，求甲有几本？")])
    assert bank.search("乙比甲多 5 本书，两人共有 25 本，求甲有几本？") is None
    assert bank.search("甲比乙多 5 本书，两人共有 25 本，求甲有几本？") is not None


def test_signature_ignores_how_formulas_are_written():
    assert signature("求 $\\frac{1}{2}+0.5$ 的值") == signature("求 1/2＋0.5 的值")
    assert signature("$x^{2}-4$") == signature("x²−4")
    assert signature("$3\\times 4$") != signature("$3\\div 4$")


def test_problems_without_numbers_are_told_apart_by_their_words():
    bank = LocalQuestionBank(
        [
            entry("p1", "下列说法正确的是：平行四边形的对角线互相平分，矩形的对角线相等"),
            entry("p2", "下列说法错误的是：菱形的对角线互相垂直，正方形的对角线互相平分"),
        ]
    )
    match = bank.search("下列说法正确的是：平行四边形的对角线互相平分，矩形的对角线相等。")
    assert match is not None and match.entry.problem.id == "p1"


def test_same_stem_with_different_options_is_a_different_problem():
    bank = LocalQuestionBank([entry("p1", STEM, OPTIONS)])
    assert bank.search(STEM, ["$3$", "$4$", "$5$", "$7$"]) is None


def test_short_text_never_matches():
    bank = LocalQuestionBank([entry("p1", "求 $x$ 的值")])
    assert bank.search("求 $x$ 的值") is None


def test_search_stays_fast_with_thousands_of_problems():
    entries = [
        entry(
            f"p{i}", f"某班有 {i} 名学生，其中男生比女生多 {i % 7 + 1} 人，求男生和女生各有多少人？"
        )
        for i in range(3000)
    ]
    bank = LocalQuestionBank(entries)
    started = time.perf_counter()
    # 1234 % 7 + 1 = 3
    match = bank.search("某班有 1234 名学生，其中男生比女生多 3 人，求男生和女生各有多少人？")
    assert time.perf_counter() - started < 0.5
    assert match is not None and match.entry.problem.id == "p1234"
    assert bank.stats() == {
        "total": 3000,
        "reference": 3000,
        "with_figures": 0,
        "figure_problems_not_searchable": 0,
    }


def test_by_id():
    bank = LocalQuestionBank([entry("p1", STEM, OPTIONS)])
    assert bank.by_id("p1") is not None and bank.by_id("nope") is None


def test_records_round_trip_through_a_file(tmp_path):
    original = entry("cmm-1", STEM, OPTIONS)
    record = BankRecord.from_entry(original)
    path = tmp_path / "bank" / "test.jsonl"
    dump_records([record], path)
    loaded = load_bank_dir(path.parent)
    assert len(loaded) == 1
    again = loaded[0]
    assert again.problem == original.problem
    assert again.reference == original.reference and again.source == original.source


def test_bad_lines_are_skipped_not_fatal(tmp_path):
    good = BankRecord.from_entry(entry("cmm-1", STEM, OPTIONS)).model_dump_json()
    path = tmp_path / "x.jsonl"
    path.write_text(f"{good}\n\n不是 JSON\n" + '{"v": 1, "id": "半条记录"}\n', "utf-8")
    assert [r.id for r in load_records(path)] == ["cmm-1"]


def test_missing_bank_directory_is_an_empty_bank(tmp_path):
    assert load_bank_dir(tmp_path / "nope") == []


def test_merge_keeps_the_first_entry_for_an_id():
    scripted = entry("p1", "教研脚本题的题干，一共有十几个字吧")
    imported = entry("p1", "导入题的题干，同一个 id")
    merged = merge_entries([scripted], [imported, entry("p2", "另一道导入的题目内容")])
    assert [e.problem.stem[:4] for e in merged] == ["教研脚本", "另一道导"]


# ---------------------------------------------------------------- 带配图的题


def figure_entry(problem_id: str, stem: str, figure: str = "cmm-1.jpg") -> BankEntry:
    base = entry(problem_id, stem)
    problem = base.problem.model_copy(
        update={"figures": [ProblemFigure(id="fig1", url=f"/v1/problems/figures/{figure}")]}
    )
    return BankEntry(problem=problem, reference=base.reference, source=base.source)


def test_figure_problems_are_found_by_text_only_when_the_text_is_distinctive():
    distinctive = (
        "如图，在 $\\triangle ABC$ 中，$\\angle C=90^{\\circ}$，$AB=10$，$BC=6$，求 $AC$ 的长"
    )
    vague = "如图，下列说法中正确的是哪一个，请你仔细观察图形后再回答"
    twin = "如图，$\\angle 1=50^{\\circ}$，求 $\\angle 2$ 的度数是多少，请你写出过程"
    bank = LocalQuestionBank(
        [
            figure_entry("f1", distinctive),
            figure_entry("f2", vague),
            figure_entry("f3", twin, "cmm-3.jpg"),
            figure_entry("f4", twin, "cmm-4.jpg"),  # 文字一样、图不一样：是两道题
        ]
    )
    assert bank.search(distinctive).entry.problem.id == "f1"
    # 没有具体数字的、文字重复的：只凭文字认不出是哪一道，宁可不命中
    assert bank.search(vague) is None and bank.search(twin) is None
    # 仍然可以按题号取（客户端已经拿到这道题时）
    assert bank.by_id("f2").problem.figures and bank.by_id("f4") is not None
    assert bank.stats()["with_figures"] == 4
    assert bank.stats()["figure_problems_not_searchable"] == 3


def test_problems_without_figures_are_searchable_even_without_numbers():
    text = "下列说法中，关于平行四边形的判定条件，正确的是哪一个呢，请选择"
    bank = LocalQuestionBank([entry("t1", text)])
    assert bank.search(text).entry.problem.id == "t1"


def test_figures_survive_the_record_round_trip(tmp_path):
    original = figure_entry("f1", "如图，$AB=10$，$BC=6$，求 $AC$ 的长度是多少，请写出过程")
    record = BankRecord.from_entry(original)
    assert [f.file for f in record.figures] == ["cmm-1.jpg"]
    assert record.to_entry().problem.figures == original.problem.figures
