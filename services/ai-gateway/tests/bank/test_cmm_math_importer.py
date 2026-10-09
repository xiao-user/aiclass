"""CMM-Math 导入：每种"不收"的原因、清洗规则、评测题留出、去重。

用的行是照真实数据的样子手写的（字段和格式一致），不拷贝数据集内容。
"""

import io
import json
import logging

import pytest
from PIL import Image

from aigateway.bank import dump_records, load_bank_dir, load_records
from aigateway.bank.importers.cmm_math import convert, is_held_out, load_excluded, run


def row(**changes):
    base = {
        "id": "100",
        "image": "[]",
        "answer": "C",
        "solution": "null",
        "level": "七年级",
        "question": "下列计算正确的是 $(\\quad)$",
        "options": "A. $x^{2} \\cdot x^{3}=x^{6}$\nB. $(x y)^{2}=x y^{2}$\nC. $\\left(x^{2}\\right)^{4}=x^{8}$\nD. $x^{2}+x^{3}=x^{5}$",
        "subject": "代数",
        "analysis": "【分析】根据幂的运算法则逐项判断。\n【解答】A. $x^{5}$，错误；C. $x^{8}$，正确。故选 C.",
    }
    return base | changes


def kept(**changes):
    result = convert(row(**changes))
    assert result.record is not None, result.skipped
    return result.record


def skipped(**changes) -> str:
    result = convert(row(**changes))
    assert result.record is None
    return result.skipped


def test_a_clean_choice_problem_is_kept_with_everything_needed():
    record = kept()
    assert record.id == "cmm-100" and record.grade == "grade7" and record.type == "choice"
    assert [o.key for o in record.options] == ["a", "b", "c", "d"]
    assert record.answer.kind == "choice" and record.answer.value == "c"
    assert record.source.dataset == "CMM-Math" and record.source.license == "BSD-3-Clause"
    assert record.source.id == "100"
    # 栏目标记去掉，正文留下
    assert "【" not in record.analysis and "根据幂的运算法则" in record.analysis


def test_only_junior_high_grades_are_kept():
    assert skipped(level="五年级") == "not_junior_high"
    assert skipped(level="高一") == "not_junior_high"
    assert kept(level="九年级").grade == "grade9"


def test_stem_that_says_see_the_figure_but_has_none_is_skipped():
    assert (
        skipped(question="如图，在 $\\triangle ABC$ 中，求 $AB$ 的长是 $(\\quad)$ 呢")
        == "needs_figure"
    )


def test_figures_that_only_the_analysis_uses_do_not_matter():
    # 图在解析里（辅助线之类），题干是纯文字：照常收，解析里的图只留一句"配图略"
    record = kept(
        image='["9263.jpg"]', analysis="【解答】如 <ImageHere> 所示，$x^{5}$ 错误。故选 C."
    )
    assert record.figures == [] and "（配图略）" in record.analysis


# ---------------------------------------------------------------- 配图


def jpeg(width: int = 120, height: int = 90) -> bytes:
    out = io.BytesIO()
    Image.new("RGB", (width, height), "white").save(out, "JPEG")
    return out.getvalue()


class Images:
    """假的图片包：{文件名: 内容}。"""

    def __init__(self, files: dict[str, bytes]) -> None:
        self.files = files

    def read(self, name: str) -> bytes | None:
        return self.files.get(name)


FIGURE_ROW = {
    "image": '["3177.jpg", "3178.jpg"]',
    "question": "如图，在 $\\triangle ABC$ 中，$\\angle C=90^{\\circ}$，$AC=3$，求 $\\tan A$ 的值是 $(\\quad)$\n\n<ImageHere>",
    "analysis": "【解答】如 <ImageHere> 所示，$\\tan A=\\frac{4}{3}$。故选 C.",
}


def with_figures(**changes):
    images = Images({"3177.jpg": jpeg(), "3178.jpg": jpeg(200, 100)})
    return convert(row(**(FIGURE_ROW | changes)), images)


def test_figure_problem_keeps_its_figures_and_drops_the_placeholder():
    result = with_figures()
    record = result.record
    assert record is not None, result.skipped
    # 题干里的 <ImageHere> 对应 image 列表的第一张；第二张是解析里的，不收
    assert [f.file for f in record.figures] == ["cmm-3177.jpg"]
    assert [f.name for f in result.figures] == ["cmm-3177.jpg"]
    assert "ImageHere" not in record.stem and record.stem.endswith("$(\\quad)$")
    assert "（配图略）" in record.analysis


def test_without_the_image_pack_figure_problems_are_not_kept():
    assert convert(row(**FIGURE_ROW)).skipped == "needs_figure"


def test_text_under_a_figure_becomes_its_caption():
    question = "如图(1)，大正方形剪去小正方形后拼成图(2)，则 $a^{2}-b^{2}$ 等于 $(\\quad)$\n\n<ImageHere>\n\n图(1)\n\n<ImageHere>\n\n图(2)\n"
    result = with_figures(image='["3177.jpg", "3178.jpg"]', question=question)
    record = result.record
    assert record is not None, result.skipped
    assert [(f.file, f.caption) for f in record.figures] == [
        ("cmm-3177.jpg", "图(1)"),
        ("cmm-3178.jpg", "图(2)"),
    ]
    assert "图(1)\n" not in record.stem.split("则")[-1] and "ImageHere" not in record.stem


@pytest.mark.parametrize(
    ("changes", "reason"),
    [
        (
            {"options": "A. <ImageHere>\nB. <ImageHere>\nC. <ImageHere>\nD. <ImageHere>"},
            "figure_in_options",
        ),
        ({"image": "[]"}, "figure_mismatch"),
        ({"image": '["404.jpg"]'}, "figure_unreadable"),
        ({"image": '["../../etc/passwd"]'}, "figure_unreadable"),
    ],
)
def test_figure_problems_that_cannot_be_shown_properly_are_skipped(changes, reason):
    assert with_figures(**changes).skipped == reason


def test_broken_or_tiny_figures_are_not_accepted_and_big_ones_are_shrunk():
    broken = convert(row(**FIGURE_ROW), Images({"3177.jpg": b"not an image"}))
    assert broken.skipped == "figure_unreadable"
    tiny = convert(row(**FIGURE_ROW), Images({"3177.jpg": jpeg(10, 10)}))
    assert tiny.skipped == "figure_unreadable"
    big = convert(row(**FIGURE_ROW), Images({"3177.jpg": jpeg(2400, 1200)}))
    assert big.record is not None
    with Image.open(io.BytesIO(big.figures[0].data)) as shrunk:
        assert max(shrunk.size) <= 900


def test_run_saves_figures_and_keeps_same_text_with_different_figures(tmp_path):
    rows = [
        row(id="1", **FIGURE_ROW),
        row(id="2", **(FIGURE_ROW | {"image": '["3180.jpg"]'})),  # 文字一样，图不一样：是另一道题
        row(id="3", **FIGURE_ROW),  # 文字和图都一样：重复
    ]
    source = tmp_path / "rows.json"
    source.write_text(json.dumps(rows, ensure_ascii=False), "utf-8")
    images = Images({"3177.jpg": jpeg(), "3178.jpg": jpeg(), "3180.jpg": jpeg(150, 150)})
    figures = tmp_path / "figures"
    counts, bank, held_out = run(
        [source], tmp_path / "b.jsonl", None, images=images, figures_dir=figures
    )
    assert counts["duplicate"] == 1 and len(bank) == 2 and not held_out
    assert sorted(f.name for f in figures.iterdir()) == ["cmm-3177.jpg", "cmm-3180.jpg"]
    with pytest.raises(ValueError):
        run([source], tmp_path / "b.jsonl", None, images=images)  # 收配图必须说明存哪里


def test_figures_of_problems_no_longer_kept_are_cleaned_up(tmp_path):
    source = tmp_path / "rows.json"
    source.write_text(json.dumps([row(id="1", **FIGURE_ROW)], ensure_ascii=False), "utf-8")
    images = Images({"3177.jpg": jpeg(), "3178.jpg": jpeg()})
    figures = tmp_path / "figures"
    figures.mkdir()
    (figures / "cmm-999.jpg").write_bytes(b"old")  # 上次导入留下的
    (figures / "other-1.jpg").write_bytes(b"other dataset")  # 别的数据集的，不动
    run([source], tmp_path / "b.jpg.jsonl", None, images=images, figures_dir=figures)
    assert sorted(f.name for f in figures.iterdir()) == ["cmm-3177.jpg", "other-1.jpg"]


def test_reimporting_keeps_the_knowledge_points_already_tagged(tmp_path):
    source = tmp_path / "rows.json"
    source.write_text(json.dumps([row(id="7")], ensure_ascii=False), "utf-8")
    bank_file = tmp_path / "b.jsonl"
    _, bank, _ = run([source], bank_file, None)
    bank[0].kp = ["kp-linear-eq"]
    dump_records(bank, bank_file)
    _, again, _ = run([source], bank_file, None)
    assert again[0].kp == ["kp-linear-eq"]


def test_bank_without_its_figure_files_still_loads_but_leaves_those_problems_out(tmp_path, caplog):
    source = tmp_path / "rows.json"
    source.write_text(
        json.dumps([row(id="1", **FIGURE_ROW), row(id="2")], ensure_ascii=False), "utf-8"
    )
    images = Images({"3177.jpg": jpeg(), "3178.jpg": jpeg()})
    run([source], tmp_path / "b.jsonl", None, images=images, figures_dir=tmp_path / "figures")

    entries = load_bank_dir(tmp_path)
    figure_problem = next(e.problem for e in entries if e.problem.id == "cmm-1")
    assert [(f.id, f.url) for f in figure_problem.figures] == [
        ("fig1", "/v1/problems/figures/cmm-3177.jpg")
    ]

    (tmp_path / "figures" / "cmm-3177.jpg").unlink()
    with caplog.at_level(logging.WARNING):
        entries = load_bank_dir(tmp_path)
    assert [e.problem.id for e in entries] == ["cmm-2"]
    assert "figure files are missing" in caplog.text


def test_rows_whose_latex_lost_its_backslashes_are_skipped():
    assert (
        skipped(question="已知 $angleABC=108^{circ}$，则它的补角是 $(\\quad)$ 度吗")
        == "broken_latex"
    )
    assert (
        skipped(question="计算 $x^{2}+1 的结果是（　　）吧，你来看一看") == "broken_latex"
    )  # $ 不成对


def test_garbled_formulas_and_misplaced_dollar_signs_are_skipped():
    for question in (
        "把写有 1 到 9 的卡片 $＼\\mathrm{~ 这 9 个 数 字}$ 反扣在桌面上，摸到的可能性最大 $(\\quad)$",
        "使 $\\triangle ABC \\xlongequal{\\text { 尺 }} \\triangle DCB$，你添加的条件是 $(\\quad)$",
        "计算 $\\frac{\\text { 三 }}{z^{2}}+\\frac{\\text { 甲 }}{3}$ 的结果是 $(\\quad)$ 吧",
    ):
        assert skipped(question=question) == "broken_latex"
    # 题干里多一个 $、选项里少一个：合起来是偶数，但公式已经错位
    assert (
        skipped(
            question="已知 $x=1$ 且 $y 的值是（　　）吧，你来算一算",
            options="A. $1$\nB. $2$\nC. 3 $\nD. $4",
        )
        == "broken_latex"
    )
    # 被转义的 \$ 是普通的美元符号，不算
    assert kept(question="一本书 \\$5，$x$ 本的价钱是 $(\\quad)$ 美元，你来算算看看").stem


def test_choice_answer_must_be_one_letter_among_the_options():
    assert skipped(answer="AB") == "bad_answer"
    assert skipped(answer="E") == "bad_answer"
    assert skipped(answer="") == "bad_answer"


def test_answer_contradicting_the_analysis_is_skipped():
    assert skipped(analysis="经过计算，$x^{5}$ 是对的。故选 B.") == "answer_contradicts_analysis"


def test_analysis_without_a_conclusion_cannot_be_cross_checked_but_is_kept():
    record = kept(analysis="根据幂的运算法则，逐项判断，只有一项符合要求，所以只有这一项是对的。")
    assert record.answer.value == "c"


def test_options_on_one_line_junk_and_missing_labels():
    one_line = "A. $\\frac{1}{6}$   B. $\\frac{1}{3}$   C. $\\frac{1}{12}$   D. $\\frac{2}{3}$"
    assert [o.text for o in kept(options=one_line).options][1] == "$\\frac{1}{3}$"
    junk = "A. $3$\nB. $4$\nC. $5$\nD. $6$\n\n## 第 II 卷（非选择题）"
    assert kept(options=junk).options[-1].text == "$6$"
    assert kept(options="A. $3$\nB. $4$\nC. $5$\nD. $6$\n\n##").options[-1].text == "$6$"
    # 第一个选项的字母丢了（被题干末尾带走了）：B 之前的整段就是选项 A
    missing = kept(options="8\nB. 7\nC. 6\nD. 5\n\n第 II 卷（非选择题）").options
    assert [(o.key, o.text) for o in missing] == [("a", "8"), ("b", "7"), ("c", "6"), ("d", "5")]
    # 连着写：A. x B. y（中间没有空白）
    glued = kept(options="A. $y_{1}>y_{2}$B. $y_{3}>y_{2}$C. $y_{1}>y_{3}$D. $y_{2}>y_{3}$").options
    assert [o.text for o in glued] == [
        "$y_{1}>y_{2}$",
        "$y_{3}>y_{2}$",
        "$y_{1}>y_{3}$",
        "$y_{2}>y_{3}$",
    ]
    # 一行里有的并排、有的换行
    mixed = kept(options="A. $y=1$ B. $y=2$\nC. $y=3$\nD. $y=4$\n").options
    assert [o.key for o in mixed] == ["a", "b", "c", "d"]
    # 选项文字里偶然出现的"点 B."不能抢在真正的标号前面
    tricky = kept(options="A. 点 B. 在圆上\nB. 点 C 在圆内\nC. 点 D 在圆外\nD. 都不对").options
    assert [o.text for o in tricky] == ["点 B. 在圆上", "点 C 在圆内", "点 D 在圆外", "都不对"]
    assert skipped(options="A. 只有一个选项") == "bad_options"
    assert skipped(options="先说一大段话。然后才有 A. 选项一 B. 选项二") == "bad_options"


def test_score_and_origin_are_moved_out_of_the_stem():
    record = kept(
        question="(本小题 8.0 分)（2021 秋・威宁县校级期末）计算 $3+5$ 的结果是 $(\\quad)$"
    )
    assert record.stem == "计算 $3+5$ 的结果是 $(\\quad)$"
    assert record.source.origin == "2021 秋 威宁县校级期末"
    latex_dot = kept(question="（2022$\\cdot$河北初三其他）计算 $3+5$ 的结果是 $(\\quad)$")
    assert latex_dot.source.origin == "2022 河北初三其他"


def test_fill_in_with_a_single_number_is_kept_and_multi_part_is_not():
    record = kept(
        question="计算：$3-(-2)=$ $\\qquad$ ．", options="[]", answer="$5$", analysis="略"
    )
    assert record.type == "fill" and record.answer.kind == "number" and record.answer.value == "5"
    assert record.analysis is None  # "略"：没有内容的解析不要
    fraction = kept(
        question="化简求值，结果是 ____ 呢，请填写", options="[]", answer="$\\frac{3}{4}$"
    )
    assert fraction.answer.value == "3/4"
    assert (
        skipped(question="（1）求 $x$；（2）求 $y$ 的值，要写出过程吧", options="[]", answer="3")
        == "answer_not_judgeable"
    )
    assert skipped(options="[]", answer="解：设 $x$ 为……所以 $x=3$") == "answer_not_judgeable"


def test_blank_markers_become_underscores():
    for marked in (
        "实数的方差等于 \\$ \\qquad \\$",
        "实数的方差等于 $\\qquad$",
        "实数的方差等于 $ \\qquad $ 。",
    ):
        record = kept(question=marked, options="[]", answer="3")
        assert "____" in record.stem and "qquad" not in record.stem and "$" not in record.stem
        assert record.type == "fill"


def test_fill_in_with_an_expression_answer_is_kept():
    # 答案是个式子：之后按 SymPy 判等价（x^2+x 和 x(x+1) 都算对）
    record = kept(
        question="长方形面积是 $x^{3}+2x^{2}+x$，一边长 $x+1$，则邻边长为 ____ 。",
        options="[]",
        answer="$x^{2}+x$",
    )
    assert record.answer.kind == "expression" and record.answer.value == "x^{2}+x"
    shown = kept(
        question="分解因式：$(2a-b)^{2}-2a+b=$ ____ 。", options="[]", answer="(2a-b) $(2 a-b-1)$"
    )
    assert shown.answer.kind == "expression"
    with_analysis = kept(
        question="分解因式：$x^{2}-9$ 的结果是 ____ 。",
        options="[]",
        answer="【答案】$(x+3)(x-3)$\n\n【解析】\n\n利用平方差公式",
    )
    assert with_analysis.answer.value == "(x+3)(x-3)"


@pytest.mark.parametrize("answer", ["(1)(2)(3)(4)", "$-3-4-3$", "$\\frac{1}{4} / 0.25$"])
def test_several_answers_squeezed_into_one_string_are_not_taken_for_one_value(answer):
    # "(1)(2)(3)(4)" 会被算成 24，"-3-4-3" 算成 -10：学生输入正确的答案反而判错
    assert skipped(options="[]", answer=answer, question="填空：正确的序号是 ____ 呢") == (
        "answer_not_judgeable"
    )


def test_answers_that_are_not_one_final_value_are_not_kept():
    base = {"options": "[]", "question": "已知条件如下，求结果是 ____ 。题目比较长一点"}
    for answer in (
        "-6 或8",
        "$4<a \\leqslant 5$",
        "(1) $m=3$; (2) $x=1$",
        "解：设 $x$ 为……所以 $x=3$",
    ):
        assert skipped(answer=answer, **base) == "answer_not_judgeable"
    two_blanks = "先填 $\\qquad$ ，再填 $\\qquad$ 。题目比较长一点"
    assert skipped(options="[]", answer="3", question=two_blanks) == "answer_not_judgeable"


def test_difficulty_follows_the_length_of_the_analysis():
    assert kept(analysis="直接计算可得，故选 C。").difficulty == 1
    assert kept(analysis="步骤很多。" * 100 + "故选 C。").difficulty == 3


def test_run_writes_bank_and_held_out_files_and_drops_duplicates(tmp_path):
    rows = [
        row(id=str(i), question=f"下列计算 $2x+{i}$ 的结果正确的是 $(\\quad)$ 吗")
        for i in range(200)
    ]
    rows += [row(id="999", question=rows[3]["question"])]  # 同一道题换了 id
    rows += [row(id="1000", level="高二")]
    source = tmp_path / "rows.json"
    source.write_text(json.dumps(rows, ensure_ascii=False), "utf-8")
    counts, bank, held_out = run([source], tmp_path / "bank.jsonl", tmp_path / "eval.jsonl")
    assert counts["duplicate"] == 1 and counts["not_junior_high"] == 1
    assert len(bank) + len(held_out) == 200
    assert 1 <= len(held_out) < 30  # 约 5%
    assert not {r.id for r in bank} & {r.id for r in held_out}
    # 写出的文件网关能直接读
    assert len(load_records(tmp_path / "bank.jsonl")) == len(bank)
    assert len(load_bank_dir(tmp_path)) == len(bank) + len(held_out)  # 目录里两个文件都是 *.jsonl


def test_questions_checked_by_hand_and_found_wrong_are_left_out(tmp_path):
    rows = [
        row(id=str(i), question=f"下列计算 $2x+{i}$ 的结果正确的是 $(\\quad)$ 吗") for i in range(5)
    ]
    source = tmp_path / "rows.json"
    source.write_text(json.dumps(rows, ensure_ascii=False), "utf-8")
    excluded = {"cmm-3": "选项顺序和解析对不上"}
    counts, bank, held_out = run([source], tmp_path / "b.jsonl", tmp_path / "e.jsonl", excluded)
    assert counts["excluded_by_review"] == 1
    assert "cmm-3" not in {r.id for r in bank + held_out}
    assert load_excluded(tmp_path / "nope.json") == {}
    (tmp_path / "x.json").write_text(json.dumps(excluded), "utf-8")
    assert load_excluded(tmp_path / "x.json") == excluded


def test_held_out_set_is_stable_across_runs():
    first = [kept(id=str(i)) for i in range(300)]
    again = [kept(id=str(i)) for i in range(300)]
    assert [is_held_out(r) for r in first] == [is_held_out(r) for r in again]
    assert 5 <= sum(map(is_held_out, first)) <= 30


def test_printed_layout_leftovers_and_view_names_are_handled():
    # 图下面的"（第 13 题）"、孤零零的 ##、几个视图的名字
    question = "如图是由几个小立方块搭成的几何体，则它的 $(\\quad)$\n<ImageHere>\n\n主视图\n\n<ImageHere>\n\n左视图\n\n<ImageHere>\n\n（第 13 题）\n\n##\n"
    result = with_figures(image='["3177.jpg", "3178.jpg", "3177.jpg"]', question=question)
    record = result.record
    assert record is not None, result.skipped
    assert [f.caption for f in record.figures] == ["主视图", "左视图", None]
    assert record.stem.endswith("$(\\quad)$") and "第 13 题" not in record.stem
    assert "#" not in record.stem


def test_a_figure_in_the_middle_of_a_sentence_does_not_break_it():
    question = "游泳池中有一群小朋友，设男孩有 $x$ 人，女孩有 $y$\n\n<ImageHere>\n人，则下列方程组正确的是 $(\\quad)$"
    record = with_figures(image='["3177.jpg"]', question=question).record
    assert record is not None
    assert "女孩有 $y$人，则下列方程组" in record.stem and "\n" not in record.stem
    # 两个完整的句子之间的图：保留换行
    between = "如图所示的几何体由小立方块搭成。\n\n<ImageHere>\n\n则它的主视图是 $(\\quad)$"
    record = with_figures(image='["3177.jpg"]', question=between).record
    assert record is not None and "搭成。\n则它的主视图" in record.stem


def test_a_question_number_printed_under_the_figure_is_dropped():
    question = "如图，$AB=AC$，$\\angle B=55^{\\circ}$，则 $\\angle A$ 的度数为 $(\\quad)$\n<ImageHere>第 5 题"
    record = with_figures(image='["3177.jpg"]', question=question).record
    assert record is not None and record.stem.endswith("$(\\quad)$")


def test_markdown_heading_marks_stuck_to_a_line_are_removed():
    # 数据里常见 "……的概率大约是\n\n## ( )"、"……\n## 第 $n$ 个" 这样夹带的标题符号
    record = kept(question="某转盘获得一袋橘子的概率大约是\n\n## ( )")
    assert "#" not in record.stem and record.stem.endswith("( )")


def test_fill_in_with_a_letter_answer_lost_its_options_and_is_skipped():
    # 原题是选择题，选项在转换时丢了，答案只剩一个字母：学生没法作答，标准答案也和题目对不上
    question = "若田忌的三匹马随机出场，则田忌能赢得比赛的概率为 ____ 。这道题的题干要够长一点"
    assert skipped(question=question, options="[]", answer="B") == "letter_answer_without_options"
    assert skipped(question=question, options="[]", answer="$A$") == "letter_answer_without_options"
    # 小写字母是变量、人名的答案（"先生 A 的妻子是 c"），比一个字母长的式子也不受影响
    assert kept(question=question, options="[]", answer="c").answer.value == "c"
    assert kept(question=question, options="[]", answer="$-m-n$").answer.value == "-m-n"


def test_asking_for_two_unknowns_is_not_a_single_answer():
    # "m=3, n=2" 被数据集连成了 "32"：两个空的题，只有一个值，怎么答都不对
    question = "若 $\\sqrt{5-2 \\sqrt{6}}=\\sqrt{m}-\\sqrt{n}$，则 $m=$ ____ ， $n=$ 这是题"
    assert skipped(question=question, options="[]", answer="32") == "answer_not_judgeable"
    one = "若 $x+1=3$，则 $x=$ ____ 。这是只问一个未知数的填空题"
    assert kept(question=one, options="[]", answer="2").answer.value == "2"


def test_root_with_a_letter_index_is_ocr_garbage():
    # `m\sqrt{…}` 被认成了 m 次根号 `\sqrt[m]{…}`：公式没有意义
    question = "化简 $\\sqrt[m]{-\\frac{1}{m}}$ 的结果为 ____ 。这道题的题干要够长一点"
    assert skipped(question=question, options="[]", answer="$-\\sqrt{-m}$") == "broken_latex"
    # 数字根指数是正常的立方根
    cube = "计算 $\\sqrt[3]{27}$ 的结果为 ____ 。这道题的题干要够长一点"
    assert kept(question=cube, options="[]", answer="3").answer.value == "3"


def test_two_equivalent_writings_joined_by_a_slash_are_not_one_expression():
    # "5√5-5 /-5+5√5"：同一个值的两种写法，斜杠前面有空格；程序会把它当成除法，算出完全不同的数
    question = "则 $B C$ 的长为 ____ 。（保留根号）这道题的题干要够长一点"
    assert skipped(question=question, options="[]", answer="$5 \\sqrt{5}-5 /-5+5 \\sqrt{5}$") == (
        "answer_not_judgeable"
    )
    assert kept(question=question, options="[]", answer="$\\frac{8}{3}$").answer.value == "8/3"
