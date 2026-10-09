"""把 CMM-Math（华东师大 ICALK，BSD-3-Clause）里的初中题清洗成题库文件。

数据集：https://huggingface.co/datasets/ecnu-icalk/cmm-math（train_data.jsonl / test_data.jsonl，
每行字段 id、image、answer、solution、level、question、options、subject、analysis）。

只收"能放心用"的题（每一项过滤都对应真实数据里见到的问题，见 docs/tech/question-bank.md）：
- 七、八、九年级
- 配图：题干里的 <ImageHere> 按出现顺序对应 image 列表里的前几张图（后面的图是解析和答案里的，不要）；
  给了图片包（images.zip）就一起收录：图片存到 figures/ 下，题干里去掉占位符、图下面的"图(1)"变成图的说明。
  没给图片包、配图在选项里（每个选项是一张图）、图缺失或坏了、题干提到"如图"却没有图，都不收
- 选择题：选项能拆成 A、B、C、D…（每行一个、挤在一行、第一个选项丢了字母，都能拆），答案是单个字母，解析里写了"故选 X"的必须和答案一致
- 填空题：答案是一个数或一个式子（整数、小数、分数、`x^2+x` 这样的式子；"或"连着几个答案的、完整解题过程的、不等式都不收），题干只有一问、一个空
- 公式完整：有些行的 LaTeX 反斜杠丢了（`$angleABC$`），这样的行不收，显示出来是乱码
- 去重；约 5% 留作评测题（按 id 哈希，固定不变），不进运行时题库
- 人工核对过、确认数据集本身有错的题（`content/bank/excluded.json`，评测里"答错"的题逐道核对后记在这里）

用法（在 services/ai-gateway 下）：
    uv run python -m aigateway.bank.importers.cmm_math train_data.jsonl test_data.jsonl
    # 连同配图一起收录（images.zip 约 278 MB，见 docs/tech/question-bank.md）
    uv run python -m aigateway.bank.importers.cmm_math train_data.jsonl test_data.jsonl --images images.zip
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import sys
import zipfile
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Protocol

from PIL import Image, UnidentifiedImageError

from ...harness.tools.mathtools import MathError, evaluate, to_expr
from ...protocol.base import Grade, ProblemType
from ..entries import (
    FIGURE_NAME,
    BankRecord,
    RecordAnswer,
    RecordFigure,
    RecordOption,
    RecordSource,
    dump_records,
    load_records,
)
from ..search import normalize_stem

DATASET = "CMM-Math"
LICENSE = "BSD-3-Clause"
GRADES = {"七年级": Grade.grade7, "八年级": Grade.grade8, "九年级": Grade.grade9}
EVAL_PERCENT = 5

# 题干开头的分值、出处："(本小题 8.0 分)"、"（2021 秋・威宁县校级期末）"、"（2022$\cdot$河北初三其他）"
_SCORE = re.compile(r"^\s*[\(（]\s*(?:本小?题)?\s*\d+(?:\.\d+)?\s*分\s*[\)）]\s*")
_ORIGIN = re.compile(r"^\s*[\(（]\s*(20\d\d[^\)）]{0,40})[\)）]\s*")
_JUNK_TAIL = re.compile(
    r"\n*\s*#*\s*第\s*[IⅡVv]+\s*卷.*\Z|\n*\s*[一二三四五六七八九十]、.*\Z", re.S
)
_CHOSEN = re.compile(r"故?选\s*[:：]?\s*[\$\\]*(?:\\?(?:mathrm|text|mathbf)\{)?\s*([A-F])")
_FIGURE = re.compile(r"如图|下图|右图|左图|图中|图\s*\d|见图|所示")
_STRIPPED_LATEX = re.compile(
    r"\$[^$]*(?<![\\a-zA-Z])(?:angle|triangle|odot|circ|cdot|times|frac|sqrt|perp|parallel)"
    r"(?![a-z])[^$]*\$"
)
# OCR 把公式识成了乱码：全角反斜杠 `＼mathrm{~ 这 9 个 数 字…}`、`\xlongequal{\text { 尺 }}`（原文是 HL）、
# 分式里套中文 `\frac{\text { 三 }}{…}`，根指数是字母 `\sqrt[m]{…}`（原文是 m√，OCR 认成了 m 次根号）。
# 这些公式排出来是乱的（有的宽达几千像素），不收
_GARBLED_MATH = re.compile(
    r"＼|\\x(?:long)?(?:equal|rightarrow|leftarrow)|\\stackrel|\\underset|\\frac\{\\text"
    r"|\\sqrt\s*\[\s*[a-zA-Z]\s*\]"
)
_BLANK = re.compile(r"_{2,}|＿{2,}|\\underline|\\qquad|（\s*）|\(\s*\)")
# 题干问了两个以上的未知数（`$m=$ ____ ，$n=$`）：答案是两个值，数据集常把它们连成一个数（3 和 2 成了 32）
_UNKNOWN_BLANK = re.compile(r"\$\s*[a-zA-Z]\s*=\s*\$")
_MULTI_PART = re.compile(r"[\(（]\s*[1-9]\s*[\)）]")

PLACEHOLDER = "<ImageHere>"
# 占位符后面单独一行的图名："图1"、"图 2"、"图(1)"、"(图 2)"、"(1)"，或者几个视图的名字
_CAPTION_LINE = re.compile(
    r"[\(（]?\s*图\s*[\(（]?\s*[0-9一二三四五六七八九十甲乙丙丁]+\s*[\)）]?\s*[\)）]?"
    r"|[\(（]\s*[1-9]\s*[\)）]"
    r"|主视图|左视图|右视图|俯视图|正视图|侧视图|从正面看|从上面看|从左面看|从右面看|正面|主视方向"
)
# 图下面印的"（第 13 题）"：试卷版式留下的，不是题的内容
_FIGURE_LABEL = re.compile(r"[ \t]*[\(（]\s*第\s*\d+\s*题\s*[\)）][ \t]*")
# 单独成行的 ##（夹带的 Markdown 标题符号）、"（第 13 题）"
_LAYOUT_JUNK = re.compile(r"^[ \t]*#+[ \t]*$|^" + _FIGURE_LABEL.pattern + "$", re.M)
_FIRST_LINE = re.compile(r"\A\s*([^\n]+)")
_SENTENCE_END = "。！？.?!:：;；"
# 配图太小不是图（图标、残图），太大的缩小后再存
MIN_FIGURE_SIDE = 24
MAX_FIGURE_SIDE = 900


class ImageSource(Protocol):
    """数据集的图片：按数据里的文件名（"11773.jpg"）取内容，没有就是 None。"""

    def read(self, name: str) -> bytes | None: ...


class ZipImages:
    """images.zip（All_Images/<编号>.jpg）。"""

    def __init__(self, path: Path, prefix: str = "All_Images/") -> None:
        self._zip = zipfile.ZipFile(path)
        self._prefix = prefix

    def read(self, name: str) -> bytes | None:
        try:
            return self._zip.read(self._prefix + name)
        except KeyError:
            return None


@dataclass(frozen=True)
class FigureFile:
    name: str  # 题库里的文件名，例如 cmm-11773.jpg
    data: bytes


@dataclass(frozen=True)
class Converted:
    record: BankRecord | None = None
    skipped: str | None = None
    figures: tuple[FigureFile, ...] = ()


def convert(row: dict[str, Any], images: ImageSource | None = None) -> Converted:
    """一行原始数据 → 题库记录，或者说明为什么不收。给了 images 才收带配图的题。"""
    grade = GRADES.get(str(row.get("level", "")).strip())
    if grade is None:
        return Converted(skipped="not_junior_high")
    question = str(row.get("question") or "")
    options_text = str(row.get("options") or "")
    analysis_text = str(row.get("analysis") or "")
    answer = str(row.get("answer") or "").strip()
    everything = question + options_text + analysis_text + answer

    if PLACEHOLDER in options_text:
        return Converted(skipped="figure_in_options")  # 每个选项是一张图：选项还不能带图
    if (
        _STRIPPED_LATEX.search(everything)
        or _GARBLED_MATH.search(question + options_text)
        # 题干、选项各自的美元符号要成对（合起来成对不够：题干多一个、选项少一个，公式就错位了）
        or _dollars(question) % 2
        or _dollars(options_text) % 2
        or _dollars(everything) % 2
    ):
        return Converted(skipped="broken_latex")

    question = _LAYOUT_JUNK.sub("", question)
    shown = question.count(PLACEHOLDER)
    figures: list[FigureFile] = []
    captions: list[str | None] = []
    if shown:
        # 题干里的 <ImageHere> 对应 image 列表的前 shown 张；后面的是解析、答案里的图，不要
        if images is None:
            return Converted(skipped="needs_figure")
        taken = _take_figures(_image_names(row)[:shown], shown, images)
        if isinstance(taken, str):
            return Converted(skipped=taken)
        figures = taken
        question, captions = _split_figures(question)

    stem, origin = _clean_stem(question)
    if not figures and _FIGURE.search(stem):
        return Converted(skipped="needs_figure")  # 题干说"如图"，数据里却没有这张图
    if len(stem) < 8:
        return Converted(skipped="stem_too_short")

    options = _split_options(options_text)
    if options is None:
        return Converted(skipped="bad_options")
    analysis = _clean_analysis(analysis_text)

    if options:
        if not re.fullmatch(r"[A-F]", answer) or answer.lower() not in {k for k, _ in options}:
            return Converted(skipped="bad_answer")
        chosen = _CHOSEN.findall(analysis_text)
        if chosen and chosen[-1] != answer:
            return Converted(skipped="answer_contradicts_analysis")
        kind, value, problem_type = "choice", answer.lower(), ProblemType.choice
    else:
        final = _final_value(answer)
        if (
            final is None
            or _MULTI_PART.search(stem)
            or len(_BLANK.findall(stem)) > 1
            or len(_UNKNOWN_BLANK.findall(stem)) > 1
        ):
            return Converted(skipped="answer_not_judgeable")
        kind, value = final
        if re.fullmatch(r"[A-F]", value):
            # 没有选项的题，答案却是一个大写的选项字母：原题是选择题，选项在转换时丢了，标准答案和题目对不上
            # （小写字母是变量、人名的答案，如"先生 A 的妻子是 c"，不算）
            return Converted(skipped="letter_answer_without_options")
        problem_type = ProblemType.fill if _BLANK.search(stem) else ProblemType.solve

    record = BankRecord(
        id=f"cmm-{row['id']}",
        grade=grade,
        type=problem_type,
        stem=stem,
        options=[RecordOption(key=k, text=t) for k, t in options],
        figures=[
            RecordFigure(file=f.name, caption=caption)
            for f, caption in zip(figures, captions, strict=True)
        ],
        answer=RecordAnswer(kind=kind, value=value),  # type: ignore[arg-type]
        analysis=analysis,
        kp=[],
        difficulty=_difficulty(analysis),
        source=RecordSource(dataset=DATASET, license=LICENSE, id=str(row["id"]), origin=origin),
    )
    return Converted(record=record, figures=tuple(figures))


def _dollars(text: str) -> int:
    """没有被转义的美元符号个数（`\\$` 是普通的美元符号）。"""
    return len(re.findall(r"(?<!\\)\$", text))


def _image_names(row: dict[str, Any]) -> list[str]:
    value = row.get("image")
    if isinstance(value, str):
        try:
            value = json.loads(value)
        except ValueError:
            value = [value] if value.strip() else []
    return [str(v) for v in value or []]


def _take_figures(names: list[str], expected: int, images: ImageSource) -> list[FigureFile] | str:
    """取出题干配图（读出来、能解码、大小合理）；不行就返回不收的原因。"""
    if len(names) < expected:
        return "figure_mismatch"
    taken: list[FigureFile] = []
    for name in names:
        file_name = f"cmm-{name}"
        raw = images.read(name)
        data = _prepare_figure(raw) if raw is not None and FIGURE_NAME.match(file_name) else None
        if data is None:
            return "figure_unreadable"
        taken.append(FigureFile(file_name, data))
    return taken


def _prepare_figure(raw: bytes) -> bytes | None:
    """校验图片能解码、不是太小的残图；小图原样保存，太大的缩小后存成 JPEG。"""
    try:
        with Image.open(io.BytesIO(raw)) as image:
            image.load()
            width, height = image.size
            if min(width, height) < MIN_FIGURE_SIDE:
                return None
            if image.format == "JPEG" and max(width, height) <= MAX_FIGURE_SIDE:
                return raw
            image = image.convert("RGB")
            image.thumbnail((MAX_FIGURE_SIDE, MAX_FIGURE_SIDE))
            out = io.BytesIO()
            image.save(out, "JPEG", quality=90)
            return out.getvalue()
    except (UnidentifiedImageError, OSError, ValueError):
        return None


def _split_figures(text: str) -> tuple[str, list[str | None]]:
    """去掉题干里的 <ImageHere>，返回每张图的说明（占位符后面单独一行的"图(1)"、"主视图"）。

    占位符在句子中间时（"女孩有 $y$ <图> 人，则……"）前后接起来，不留断行；
    在两个完整的句子之间、或后面是"(1)"这样的小问时，保留换行。"""
    first, *rest = text.split(PLACEHOLDER)
    out = first
    captions: list[str | None] = []
    for piece in rest:
        caption, piece = _take_caption(piece)
        captions.append(caption)
        before, after = out.rstrip(), piece.lstrip()
        if not before or not after:
            out = before + after
        else:
            breaks = before[-1] in _SENTENCE_END or after[0] in "(（"
            out = before + ("\n" if breaks else "") + after
    return out, captions


def _take_caption(piece: str) -> tuple[str | None, str]:
    """占位符后面的第一行是图的说明就拿走（"（第 13 题）"这种版式文字直接丢掉）。"""
    found = _FIRST_LINE.match(piece)
    if found is None:
        return None, piece
    line = found.group(1).strip()
    if _FIGURE_LABEL.fullmatch(line):
        return None, piece[found.end() :]
    if _CAPTION_LINE.fullmatch(line):
        label = re.sub(r"\s+", "", line)
        return re.sub(r"^[\(（](图.*?)[\)）]$", r"\1", label), piece[found.end() :]
    return None, piece


# 填空的横线：数据里写成 `$\qquad$`、`\$ \qquad \$`（把美元符号也转义了）；统一成识题输出的 `____`
_BLANK_MARK = re.compile(r"\\?\$\s*\\qquad\s*\\?\$")


def _clean_stem(question: str) -> tuple[str, str | None]:
    text = _BLANK_MARK.sub("____", _SCORE.sub("", question.strip()))
    origin = None
    found = _ORIGIN.match(text)
    if found:
        origin = re.sub(r"\s+", " ", re.sub(r"[・·]|\$\\cdot\$", " ", found.group(1))).strip()
        text = text[found.end() :]
    text = re.sub(r"\s*第\s*\d+\s*题\s*\Z", "", text)  # 图下面印的题号，被带进了题干末尾
    text = re.sub(r"^[ \t]*#{1,6}[ \t]+", "", text, flags=re.M)  # 行首夹带的 Markdown 标题符号
    return re.sub(r"\n{3,}", "\n\n", re.sub(r"[ \t]+\n", "\n", text)).strip(), origin


def _find_labels(body: str, first: str, *, strict: bool) -> list[tuple[str, int, int]]:
    """从 first 开始，依次找 first、下一个字母、……的标号（`B.`、`B．`、`B、`）：(字母, 标号开始, 标号结束)。

    必须是 A、B、C、D 这样接连出现。strict 时标号必须在行首或前面隔着两个以上空白（每行一个、
    或者一行里几个并排）；否则只要前面不是字母数字就行（`A. xB. y` 连着写）。
    先严格找，找不到再宽松找：选项里偶然出现的"点 B."不会抢在真正的标号前面。"""
    where = r"(?:^|(?<=\n)|(?<=\s\s))" if strict else r"(?<![A-Za-z0-9\\])"
    labels: list[tuple[str, int, int]] = []
    position = 0
    for key in "ABCDEF"[ord(first) - ord("A") :]:
        found = re.compile(rf"{where}{key}\s*[\.．、](?!\d)").search(body, position)
        if found is None:
            break
        labels.append((key, found.start(), found.end()))
        position = found.end()
    return labels


def _split_options(text: str) -> list[tuple[str, str]] | None:
    """没有选项返回 []；有选项但拆不干净返回 None（这样的题不收）。

    真实数据里选项的写法：每行一个、几个挤在一行（`A. x B. y`、甚至 `A. xB. y` 连着写）、
    第一个选项丢了字母（题干末尾带走了 `A.`，选项从内容直接开始）。"""
    body = _JUNK_TAIL.sub("", text.strip())
    if body in ("", "[]", "null"):
        return []
    for first in ("A", "B"):
        for strict in (True, False):
            labels = _find_labels(body, first, strict=strict)
            if len(labels) < 2:
                continue
            if first == "A" and labels[0][1] > 2:
                continue  # A 的标号前面还有一大段文字：不是选项的开头
            if first == "B" and labels[0][1] == 0:
                continue
            starts = [(key, end) for key, _, end in labels]
            ends = [start for _, start, _ in labels[1:]] + [len(body)]
            if first == "B":
                # 没有 A 的标号：B 之前的整段就是选项 A
                starts = [("A", 0), *starts]
                ends = [labels[0][1], *ends]
            return _slice_options(body, starts, ends)
    return None


def _slice_options(
    body: str, starts: list[tuple[str, int]], ends: list[int]
) -> list[tuple[str, str]] | None:
    options: list[tuple[str, str]] = []
    for (key, begin), end in zip(starts, ends, strict=True):
        option = re.sub(r"[\s#]+$", "", body[begin:end]).strip()
        if not option:
            return None
        options.append((key.lower(), option))
    return options


def _clean_analysis(text: str) -> str | None:
    """去掉【分析】【解答】【点评】这类栏目标记，留下正文；"略"之类没有内容的不要。"""
    body = re.sub(r"【\s*(?:答案|分析|解答|详解|解析|点评|考点|专题)\s*】", "\n", text)
    body = re.sub(r"^#+[ \t]*", "", body, flags=re.M)  # 夹带的 Markdown 标题符号
    body = body.replace(PLACEHOLDER, "（配图略）")  # 解析里的图（辅助线等）不收，只留文字
    body = re.sub(r"\n{3,}", "\n\n", body).strip()
    return body[:1500] if len(body) >= 12 else None


_CJK = re.compile(r"[\u4e00-\u9fff]")
# 看起来是一个值、其实是几个答案挤在一起：序号 "(1)(2)(3)(4)"（算出来是 24）、"-3-4-3"（原文是 -3, -4, -3）、
# "\frac{1}{4} / 0.25"、"5\sqrt{5}-5 /-5+5\sqrt{5}"（"或"写成了斜杠：前面有空格的斜杠，分数的斜杠前面没有空格）。
# 程序会当成一个算式算出一个数来，学生怎么答都不对
_SEVERAL_ANSWERS = re.compile(
    r"^(?:\(\d+\)){2,}$|^-?\d+(?:[-+]\d+){2,}$|\\frac\{[^{}]*\}\{[^{}]*\}\s*/|/\s*\d+\.\d|\s/\s*[-\d\\a-zA-Z]"
)


def _final_value(answer: str) -> tuple[str, str] | None:
    """填空题的答案是一个数或一个式子时，返回 (kind, value)；多个答案（"或"）、完整解题过程、不等式都不收。"""
    text = re.split(r"【(?:解析|分析|详解)】", answer.strip())[0]
    text = re.sub(r"^【答案】", "", text).replace("$", " ").strip()
    text = re.sub(r"[。．.,，;；\s]+$", "", text).strip()
    if not text or len(text) > 40 or _CJK.search(text) or _SEVERAL_ANSWERS.search(text):
        return None
    try:
        _, decimal = evaluate(text)
    except MathError:
        try:
            to_expr(text)
        except MathError:
            return None
        return "expression", re.sub(r"\s+", " ", text)
    if decimal is not None:
        fraction = re.sub(r"\\(?:dfrac|tfrac|frac)\{(-?\d+)\}\{(\d+)\}", r"\1/\2", text)
        return "number", fraction.replace(" ", "")
    return "expression", re.sub(r"\s+", " ", text)


def _difficulty(analysis: str | None) -> int:
    length = len(analysis or "")
    return 1 if length < 120 else 2 if length < 350 else 3


def is_held_out(record: BankRecord) -> bool:
    """留作评测题：按 id 哈希，固定不变（重新导入、换数据版本都是同一批）。"""
    return int(hashlib.sha256(record.id.encode()).hexdigest(), 16) % 100 < EVAL_PERCENT


def read_rows(path: Path) -> Iterable[dict[str, Any]]:
    text = path.read_text("utf-8")
    if path.suffix == ".json":
        yield from json.loads(text)
        return
    for line in text.splitlines():
        if line.strip():
            yield json.loads(line)


def load_excluded(path: Path | None) -> dict[str, str]:
    """题号 → 不收的原因（人工核对过，数据集本身有错）。"""
    if path is None or not path.exists():
        return {}
    return json.loads(path.read_text("utf-8"))


def _previous_tags(path: Path) -> dict[str, list[str]]:
    """上一次导入后标好的知识点：重新导入时带过来，免得每次都重新标（要调模型）。"""
    if not path.exists():
        return {}
    return {r.id: r.kp for r in load_records(path) if r.kp}


def _save_figure(directory: Path, figure: FigureFile) -> None:
    directory.mkdir(parents=True, exist_ok=True)
    target = directory / figure.name
    if not target.exists() or target.read_bytes() != figure.data:
        target.write_bytes(figure.data)


def run(
    inputs: list[Path],
    bank_out: Path,
    eval_out: Path | None,
    excluded: dict[str, str] | None = None,
    *,
    images: ImageSource | None = None,
    figures_dir: Path | None = None,
) -> tuple[Counter[str], list[BankRecord], list[BankRecord]]:
    """导入；带配图的题要同时给 images（数据集的图片）和 figures_dir（存放题库配图的目录）。"""
    if images is not None and figures_dir is None:
        raise ValueError("收录配图需要指定存放配图的目录 figures_dir")
    tags = _previous_tags(bank_out)
    skipped: Counter[str] = Counter()
    seen: set[str] = set()
    bank: list[BankRecord] = []
    held_out: list[BankRecord] = []
    for path in inputs:
        for row in read_rows(path):
            result = convert(row, images)
            if result.record is None:
                skipped[result.skipped or "unknown"] += 1
                continue
            record = result.record
            if record.id in (excluded or {}):
                skipped["excluded_by_review"] += 1
                continue
            # 文字一样、图不一样是两道题（"如图，求∠1 的度数"）：配图文件名也算进去重的依据
            key = normalize_stem(
                record.stem
                + "".join(o.text for o in record.options)
                + "|".join(f.file for f in record.figures)
            )
            if key in seen:
                skipped["duplicate"] += 1
                continue
            seen.add(key)
            record.kp = tags.get(record.id, [])
            for figure in result.figures:
                assert figures_dir is not None
                _save_figure(figures_dir, figure)
            (held_out if eval_out is not None and is_held_out(record) else bank).append(record)
    bank.sort(key=lambda r: int(r.source.id or 0))
    held_out.sort(key=lambda r: int(r.source.id or 0))
    dump_records(bank, bank_out)
    if eval_out is not None:
        dump_records(held_out, eval_out)
    if figures_dir is not None and figures_dir.is_dir():
        # 上一次导入收了、这一次不收的题，它的配图不留（只清自己的 cmm- 前缀，别的数据集的图不动）
        used = {f.file for r in bank + held_out for f in r.figures}
        for stale in figures_dir.glob("cmm-*"):
            if stale.name not in used:
                stale.unlink()
    return skipped, bank, held_out


def main(argv: list[str] | None = None) -> None:
    here = Path(__file__).resolve().parents[4]  # services/ai-gateway
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawTextHelpFormatter
    )
    parser.add_argument("inputs", nargs="+", type=Path, help="train_data.jsonl、test_data.jsonl")
    parser.add_argument(
        "--images", type=Path, help="数据集的图片包 images.zip：给了就一起收录带配图的题"
    )
    parser.add_argument(
        "--figures",
        type=Path,
        default=here / "content" / "bank" / "figures",
        help="题库配图的存放目录",
    )
    parser.add_argument(
        "--bank", type=Path, default=here / "content" / "bank" / "cmm_math_junior.jsonl"
    )
    parser.add_argument(
        "--eval",
        type=Path,
        default=here / "evals" / "cases" / "cmm_math_junior.jsonl",
        dest="eval_out",
    )
    parser.add_argument(
        "--excluded",
        type=Path,
        default=here / "content" / "bank" / "excluded.json",
        help='人工核对后确认有错的题：{"cmm-254": "原因"}',
    )
    args = parser.parse_args(argv)
    images = ZipImages(args.images) if args.images else None
    skipped, bank, held_out = run(
        args.inputs,
        args.bank,
        args.eval_out,
        load_excluded(args.excluded),
        images=images,
        figures_dir=args.figures if images else None,
    )
    total = len(bank) + len(held_out) + sum(skipped.values())
    print(
        f"读了 {total} 行：题库 {len(bank)} 题，评测 {len(held_out)} 题，不收 {sum(skipped.values())} 行"
    )
    for reason, count in skipped.most_common():
        print(f"  不收 · {reason}: {count}")
    grades = Counter(r.grade.value for r in bank)
    kinds = Counter(r.answer.kind for r in bank)
    print(f"题库按年级 {dict(grades)}；按答案类型 {dict(kinds)}")
    with_figures = [r for r in bank + held_out if r.figures]
    if with_figures:
        used = {f.file for r in with_figures for f in r.figures}
        size = sum((args.figures / name).stat().st_size for name in used)
        print(f"带配图的题 {len(with_figures)} 道，用到 {len(used)} 张图，共 {size / 1e6:.1f} MB")


if __name__ == "__main__":
    sys.exit(main())
