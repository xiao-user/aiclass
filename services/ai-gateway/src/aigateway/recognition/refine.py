"""切题框校准（docs/tech/ai-gateway.md 6.5）。

视觉大模型的题干、题号、顺序都读得对，但它给的框是"估"出来的：整页上常常偏上或偏下一两行，
宽度也是千篇一律。本地文字识别（PaddleOCR 的检测 + 识别，不含版面和公式，见 `engines/lines.py`）
给出的每一行文字位置是准的，所以用它把模型的框校准一遍：

1. 把每一行文字分给"它属于的那道题"：看这一行的字和哪道题的题干 / 选项重合（汉字二元组），
   看行首的题号是不是这道题的题号，再看它离模型给的框有多远。题和行都按阅读顺序排，
   一道题的行是连续的，用动态规划求整体最优；大题标题、页码、漏识别的行不分给任何题；
2. 一道题的框 = 它的文字行的范围：上下往相邻的文字行各伸半个间隙（漏识别的行就在间隙里），
   左右取整栏文字的范围，框之间排得整齐；
3. 没有文字证据的（只靠位置分过来的）、校准后离模型的框太远的，保留模型的框；
   但模型的框离题号行偏得太多（整页都不可信）时，不看离模型的框多远，只由文字行的内容定。

只用文字行的位置和内容，不依赖版面引擎；云上没装 PaddleOCR 时就是不校准、保持模型的框。
"""

from __future__ import annotations

import logging
import re
import statistics
from dataclasses import replace

from .imaging import Box
from .layout import QuestionDraft, TextLine

log = logging.getLogger(__name__)

# 大题标题：不属于任何一道题
_SECTION = re.compile(r"^\s*[一二三四五六七八九十]{1,3}\s*[、.．]")
# 行首的题号："7."、"7、"、"第 7 题"；"3.5 加上"里的 3.5 是数，不是题号
_NUMBER = re.compile(r"^\s*(?:第\s*)?(\d{1,3})\s*(?:[.．、]|题)(?!\d)")
# 一道题的开头：比 _NUMBER 严，"第 8 题图"（图的说明）不算
_START = re.compile(r"^\s*(?:第\s*(\d{1,3})\s*题\s*[.．、:：]|(\d{1,3})\s*[.．、](?!\d))")
_COMMAND = re.compile(r"\\[a-zA-Z]+")
# 参与比较的字：汉字（数字和字母在公式里到处都是，没有区分度）
_HAN = re.compile(r"[一-鿿]+")

# 一道题的文字证据（题号对上、字对上）至少要有这么多，才改它的框
_MIN_EVIDENCE = 1.5
# 校准后的框中心和模型的框中心相差超过页高的这个比例，就认为分错了，保留模型的框
_MAX_SHIFT = 0.15
# 模型的框离它的题号行偏得多（各题上沿相差占页高的比例，取中位数），说明这一页模型估的位置不可信：
# 偏一两行（2%～6%）是常事，但真机上有一页 5 道题偏了 7%～27%、越往下越偏。不可信时，
# 不再看离模型的框多远，也不因为"离模型的框太远"保留模型的框，只由文字行的内容和题号定
_MODEL_TRUST = 0.08
# 离模型的框多远（占页宽 / 页高的比例）开始扣分，扣到 2 倍封顶：框偏一两行是常事，
# 但表格、页眉这些杂行离题目远，不能因为"在附近"就被拉进来
_NEAR = 0.03
# 题的最后一行后面紧跟着的行（间隙不超过一行半）里，自己没有文字证据的，算这道题的：选项行、小问
_TAIL_LINK = 0.5
# 一行的文字证据低于这个分，算"没有文字证据"（选项行、公式行、图里的标注）
_WEAK = 1.0
# 两栏之间至少要有页宽这么宽的空隙
_GUTTER = 0.04
# 大题标题这类行：分给任何一道题都是不可能的
_FORBIDDEN = -9.0


def refine_boxes(
    drafts: list[QuestionDraft], lines: list[TextLine], width: int, height: int
) -> list[QuestionDraft]:
    """用文字行校准每道题的框；校准不了的保持原样。"""
    lines = [line for line in lines if line.text.strip() and _area(line.bbox) > 0]
    if len(lines) < 2 or not any(d.bbox for d in drafts):
        return drafts

    ordered, column_of = _reading_order(lines, width)
    texts = [_bigrams(_question_text(d)) for d in drafts]
    numbers = [d.label for d in drafts]
    evidence = [_evidence(line, texts, numbers) for line in ordered]
    error = _model_error(drafts, ordered, evidence, height)
    trusted = error is None or error <= _MODEL_TRUST
    if not trusted:
        log.info(
            "model boxes are off by %.0f%% of the page height (median over the questions with a "
            "number line): placing boxes by the text lines only",
            (error or 0) * 100,
        )
    gains = [
        [
            e + (_nearness(line, d.bbox, width, height) if trusted else 0.0)
            for e, d in zip(row, drafts, strict=True)
        ]
        for line, row in zip(ordered, evidence, strict=True)
    ]
    for line, row in zip(ordered, gains, strict=True):
        if _is_section(line):
            row[:] = [_FORBIDDEN] * len(drafts)  # 大题标题不属于任何一道题
    _start_at_numbers(gains, ordered, numbers)

    pitch = statistics.median(line.bottom - line.top for line in ordered)
    owners = _assign(gains, len(drafts))
    _extend_tails(owners, evidence, ordered, column_of, _links(ordered, column_of, pitch))
    margins = _margins(ordered, column_of, owners)
    refined = list(drafts)
    kept: list[str] = []
    for index, draft in enumerate(drafts):
        mine = [i for i, owner in enumerate(owners) if owner == index]
        if not mine or draft.bbox is None:
            if draft.bbox is not None:
                kept.append(f"{draft.label}: no text line assigned")
            continue
        if sum(max(0.0, evidence[i][index]) for i in mine) < _MIN_EVIDENCE:
            kept.append(f"{draft.label}: not enough text evidence")
            continue
        box = _box_of(mine, ordered, column_of, owners, margins, pitch, width, height)
        shift = abs((box[1] + box[3]) / 2 - (draft.bbox[1] + draft.bbox[3]) / 2) / height
        if trusted and shift > _MAX_SHIFT:
            kept.append(f"{draft.label}: {shift:.0%} away from the model box")
            continue
        refined[index] = replace(draft, bbox=box)
    if kept:
        log.info("question boxes kept as the model gave them: %s", "; ".join(kept))
    return refined


def _model_error(
    drafts: list[QuestionDraft], lines: list[TextLine], evidence: list[list[float]], height: int
) -> float | None:
    """模型的框离题号行偏了页高的多少（中位数）。只看"找到了题号行"的题：行首题号对上、
    字也对得上；少于两道题有这样的行就判断不了（None，当作可信）。"""
    errors: list[float] = []
    for index, draft in enumerate(drafts):
        if draft.bbox is None or draft.label is None:
            continue
        anchors = [
            i
            for i, line in enumerate(lines)
            if (m := _START.match(line.text))
            and (m.group(1) or m.group(2)) == draft.label
            and evidence[i][index] >= 3.0
        ]
        if anchors:
            top = lines[max(anchors, key=lambda i: evidence[i][index])].top
            errors.append(abs(top - draft.bbox[1]) / height)
    return statistics.median(errors) if len(errors) >= 2 else None


def _area(box: Box) -> float:
    return max(0.0, box[2] - box[0]) * max(0.0, box[3] - box[1])


# ---------------------------------------------------------------- 阅读顺序


def _reading_order(lines: list[TextLine], width: int) -> tuple[list[TextLine], list[int]]:
    """分栏后一栏一栏地从上到下，一行里从左到右。返回排好的行和每行所在的栏。"""
    pitch = statistics.median(line.bottom - line.top for line in lines)
    ordered: list[TextLine] = []
    column_of: list[int] = []
    for number, column in enumerate(_split_columns(lines, width)):
        rows: list[list[TextLine]] = []
        for line in sorted(column, key=lambda item: item.center_y):
            if rows and line.center_y - statistics.fmean(r.center_y for r in rows[-1]) < pitch / 3:
                rows[-1].append(line)
            else:
                rows.append([line])
        for row in rows:
            for line in sorted(row, key=lambda item: item.bbox[0]):
                ordered.append(line)
                column_of.append(number)
    return ordered, column_of


def _split_columns(lines: list[TextLine], width: int) -> list[list[TextLine]]:
    """中间有一道从上到下没有文字的竖向空隙，就是两栏。跨栏的宽行（大标题）不参与找空隙，
    按中心位置归栏。两栏都要有足够的文字，免得把页边孤零零的题号当成一栏。"""
    body = [line for line in lines if line.bbox[2] - line.bbox[0] < width * 0.6]
    if len(body) < 8:
        return [lines]
    covered = [False] * (width + 1)
    for line in body:
        for x in range(max(0, int(line.bbox[0])), min(width, int(line.bbox[2])) + 1):
            covered[x] = True
    gutter: tuple[int, int] | None = None
    start: int | None = None
    for x in range(int(width * 0.3), int(width * 0.7) + 1):
        if not covered[x]:
            start = x if start is None else start
        elif start is not None:
            if gutter is None or x - start > gutter[1] - gutter[0]:
                gutter = (start, x)
            start = None
    if gutter is None or gutter[1] - gutter[0] < width * _GUTTER:
        return [lines]
    middle = (gutter[0] + gutter[1]) / 2
    sides = ([], [])
    for line in lines:
        sides[(line.bbox[0] + line.bbox[2]) / 2 >= middle].append(line)
    reach = [sum(line.bbox[2] - line.bbox[0] for line in side) for side in sides]
    if min(len(side) for side in sides) < 4 or min(reach) < max(reach) * 0.25:
        return [lines]
    return [sides[0], sides[1]]


# ---------------------------------------------------------------- 分配


def _evidence(line: TextLine, texts: list[set[str]], numbers: list[str | None]) -> list[float]:
    """这一行的内容像不像各道题的：字对得上加分；行首题号对上加分，对上了别的题的扣分。
    行里的字哪道题都解释不了（图里的标注文字）就不表态，由它离哪道题近决定。"""
    grams = _bigrams(line.text)
    shared = [len(grams & text) / len(grams) for text in texts] if grams else []
    explained = bool(shared) and max(shared) >= 0.25
    weight = min(len(grams), 4) / 4
    found = _NUMBER.match(line.text)
    scores = []
    for index, label in enumerate(numbers):
        score = weight * (4 * shared[index] - 1.0) if explained else 0.0
        if found:
            if found.group(1) == label:
                score += 3.0
            elif found.group(1) in numbers:
                score -= 2.0
        scores.append(score)
    return scores


def _nearness(line: TextLine, box: Box | None, width: int, height: int) -> float:
    """离模型的框越远越扣分。"""
    if box is None:
        return 0.0
    x0, y0, x1, y1 = box
    cx = (line.bbox[0] + line.bbox[2]) / 2
    dx = max(0.0, x0 - cx, cx - x1) / width
    dy = max(0.0, y0 - line.center_y, line.center_y - y1) / height
    distance = (dx * dx + dy * dy) ** 0.5
    return 0.4 - min(distance / _NEAR, 2.0) ** 2


def _question_text(draft: QuestionDraft) -> str:
    return draft.stem + " " + " ".join(text for _, text in draft.options)


def _bigrams(text: str) -> set[str]:
    pairs: set[str] = set()
    for run in _HAN.findall(_COMMAND.sub("", text)):
        pairs.update(run[i : i + 2] for i in range(len(run) - 1))
    return pairs


def _start_at_numbers(
    gains: list[list[float]], lines: list[TextLine], numbers: list[str | None]
) -> None:
    """一道题从它的题号那一行开始：找到了题号行，它前面的行不会是这道题的（那是上一道题的
    选项、大题标题、表格）。没找到题号行（没认出来）的题不加这个限制。"""
    start = 0
    for index, number in enumerate(numbers):
        found = [
            i
            for i in range(start, len(lines))
            if (m := _START.match(lines[i].text)) and (m.group(1) or m.group(2)) == number
        ]
        if not found:
            continue
        anchor = max(found, key=lambda i: gains[i][index])
        if gains[anchor][index] < 3.0:
            continue
        for i in range(anchor):
            gains[i][index] = _FORBIDDEN
        start = anchor + 1


def _links(lines: list[TextLine], column_of: list[int], pitch: float) -> list[float]:
    """每一行和它上一行的连续度（0～1）：同一栏、间隙不超过一行高是 1，两行高以上是 0。"""
    links = [0.0]
    for i in range(1, len(lines)):
        if column_of[i] != column_of[i - 1]:
            links.append(0.0)
            continue
        gap = lines[i].top - lines[i - 1].bottom
        links.append(1.0 if gap <= pitch else max(0.0, 2.0 - gap / pitch))
    return links


def _assign(gains: list[list[float]], count: int) -> list[int | None]:
    """每一行属于哪道题（None = 不属于任何题）。题按顺序、行按顺序，一道题的行不会跑到
    后面那道题的行后面去：状态是"目前分到了第几道题"，一行要么不分给任何题，要么分给
    不早于当前状态的题。求总分最高的分法。"""
    best = [0.0, *([float("-inf")] * count)]
    trace: list[list[int | None]] = []
    for row in gains:
        updated = list(best)
        came: list[int | None] = [None] * (count + 1)
        top, top_at = best[0], 0
        for state in range(1, count + 1):
            if best[state] > top:
                top, top_at = best[state], state
            if top + row[state - 1] > updated[state]:
                updated[state] = top + row[state - 1]
                came[state] = top_at
        best = updated
        trace.append(came)

    state = max(range(count + 1), key=lambda s: best[s])
    owners: list[int | None] = [None] * len(gains)
    for i in range(len(gains) - 1, -1, -1):
        previous = trace[i][state]
        if previous is not None:
            owners[i] = state - 1
            state = previous
    return owners


def _extend_tails(
    owners: list[int | None],
    evidence: list[list[float]],
    lines: list[TextLine],
    column_of: list[int],
    links: list[float],
) -> None:
    """题的最后一行后面紧跟着、自己没有文字证据的行（选项行、小问、图的标注）算这道题的，
    不管模型的框偏到哪里。碰到别的题、大题标题、有证据属于别处的行就停。"""
    for index in range(max((o for o in owners if o is not None), default=-1) + 1):
        mine = [i for i, owner in enumerate(owners) if owner == index]
        if not mine:
            continue
        i = mine[-1] + 1
        while (
            i < len(lines)
            and owners[i] is None
            and column_of[i] == column_of[mine[-1]]
            and links[i] >= _TAIL_LINK
            and not _is_section(lines[i])
            and evidence[i][index] >= max(evidence[i])
            and evidence[i][index] < _WEAK
        ):
            owners[i] = index
            i += 1


def _is_section(line: TextLine) -> bool:
    return bool(_SECTION.match(line.text) and not _NUMBER.match(line.text))


# ---------------------------------------------------------------- 框


def _reach(gap: float, pitch: float) -> float:
    """框往相邻文字行伸多远：间隙的一半（漏识别的行就在间隙里），最多一行高；
    间隙大到三行以上，那是空白（答题的地方、页边），不是漏掉的行，只留一点边。"""
    if gap > pitch * 3:
        return pitch * 0.3
    return min(max(0.0, gap) / 2, pitch)


def _margins(
    lines: list[TextLine], column_of: list[int], owners: list[int | None]
) -> dict[int, tuple[float, float]]:
    """每一栏文字的左右边界：分给了题的文字行的最左和最右。同一栏的框一样宽，排得整齐。"""
    result: dict[int, tuple[float, float]] = {}
    for column in set(column_of):
        used = [
            line
            for line, number, owner in zip(lines, column_of, owners, strict=True)
            if number == column and owner is not None
        ]
        if used:
            result[column] = (
                min(line.bbox[0] for line in used),
                max(line.bbox[2] for line in used),
            )
    return result


def _box_of(
    mine: list[int],
    lines: list[TextLine],
    column_of: list[int],
    owners: list[int | None],
    margins: dict[int, tuple[float, float]],
    pitch: float,
    width: int,
    height: int,
) -> Box:
    column = statistics.mode(column_of[i] for i in mine)
    mine = [i for i in mine if column_of[i] == column]
    own = [lines[i] for i in mine]
    left, right = margins[column]
    x0 = min(left, *(line.bbox[0] for line in own))
    x1 = max(right, *(line.bbox[2] for line in own))
    top = min(line.top for line in own)
    bottom = max(line.bottom for line in own)

    taken = set(mine)
    others = [line for i, line in enumerate(lines) if column_of[i] == column and i not in taken]
    above = [line.bottom for line in others if line.center_y < top]
    below = [line.top for line in others if line.center_y > bottom]
    pad = pitch * 0.3
    top -= _reach(top - max(above), pitch) if above else pad
    bottom += _reach(min(below) - bottom, pitch) if below else pad
    return (
        max(0.0, x0 - pad),
        max(0.0, top),
        min(float(width), x1 + pad),
        min(float(height), bottom),
    )
