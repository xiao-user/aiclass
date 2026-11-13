"""第一批模板：题库里一道主考题都没有、或者不到 5 道，而且答案能由程序算的细则（docs/tech/ai-item-generation.md 2.1）。

写模板的规矩：
- 题干里所有的数都写在 $…$ 里：措辞改写只能动公式外面的字，公式要一字不差（checks.py 的"措辞忠实"）
- 干扰项每个都对应一条易错（优先用 skill_graph.json 里这个细则的 pitfalls），不凑数；凑不够 3 个就只出填空
- 难度档按步骤数和数的类型定：1 一步、整数；2 两步或有分数；3 多步或含参数。这只是初值，上线后按作答校准
- 每个模板有单元测试（tests/practice/test_generation_templates.py）：每组参数都过程序核验
"""

from __future__ import annotations

import random
import re
from collections.abc import Mapping
from decimal import ROUND_DOWN, ROUND_HALF_UP, Decimal
from typing import Any

import sympy

from .models import BLANK, Draft, Option, item_model, latex, paren, signed

a_, b_ = sympy.symbols("a b")


def _nonzero(rng: random.Random, low: int, high: int, *, avoid: set[int] | None = None) -> int:
    choices = [v for v in range(low, high + 1) if v != 0 and v not in (avoid or set())]
    return rng.choice(choices)


def _point(text: str) -> tuple[int, ...]:
    return tuple(int(v) for v in re.findall(r"-?\d+", text))


# ---------------------------------------------------------------- 零指数幂与负整数指数幂（八上 分式）

INTEGER_EXPONENT = "m8a-fraction.integer-exponent"


@item_model(f"{INTEGER_EXPONENT}/negative-power", skill=INTEGER_EXPONENT, band=1)
def _negative_power(rng: random.Random) -> Draft:
    a = rng.choice([2, 3, 4, 5, 10])
    n = rng.choice([1, 2]) if a == 10 else rng.choice([1, 2, 3])
    value = sympy.Rational(1, a**n)
    return Draft(
        stem=f"计算：${a}^{{-{n}}}=$ {BLANK}",
        answer=value,
        solution=(f"${a}^{{-{n}}}=\\frac{{1}}{{{a}^{{{n}}}}}={latex(value)}$",),
        distractors={
            "把 a⁻ⁿ 当成 −aⁿ": sympy.Integer(-(a**n)),
            "把负指数当成和底数相乘": sympy.Integer(-a * n),
            "只取了倒数，没有乘方": sympy.Rational(1, a),
            "把负指数当成正指数": sympy.Integer(a**n),
        },
        params={"a": a, "n": n},
    )


@item_model(f"{INTEGER_EXPONENT}/fraction-and-zero", skill=INTEGER_EXPONENT, band=2)
def _fraction_and_zero(rng: random.Random) -> Draft:
    p, q = rng.choice([(1, 2), (1, 3), (2, 3), (3, 2), (1, 4), (3, 4)])
    n = rng.choice([1, 2])
    c = rng.choice([-3, -2, 2, 3, 5, 7])
    base = sympy.Rational(p, q)
    value = base**-n + 1
    zero = f"{c}^{{0}}" if c > 0 else f"({c})^{{0}}"
    return Draft(
        stem=f"计算：$\\left(\\frac{{{p}}}{{{q}}}\\right)^{{-{n}}}+{zero}=$ {BLANK}",
        answer=value,
        solution=(
            f"$\\left(\\frac{{{p}}}{{{q}}}\\right)^{{-{n}}}=\\left(\\frac{{{q}}}{{{p}}}\\right)^{{{n}}}"
            f"={latex(base**-n)}$，${zero}=1$（任何不等于 $0$ 的数的零次幂都是 $1$）",
            f"所以原式 $={latex(base**-n)}+1={latex(value)}$",
        ),
        distractors={
            "把零次幂当成 0": base**-n,
            "把零次幂当成底数本身": base**-n + c,
            "把 a⁻ⁿ 当成 −aⁿ": -(base**n) + 1,
            "只取了倒数，没有乘方": 1 / base + 1,
        },
        params={"p": p, "q": q, "n": n, "c": c},
    )


# ---------------------------------------------------------------- 关于原点对称的点（九上 旋转）

ORIGIN_SYMMETRIC = "m9a-rotation.origin-symmetric"


def _origin_point_check(params: Mapping[str, Any], text: str) -> bool:
    return _point(text) == (-params["a"], -params["b"])


@item_model(
    f"{ORIGIN_SYMMETRIC}/point",
    skill=ORIGIN_SYMMETRIC,
    band=1,
    kinds=("choice",),
    check=_origin_point_check,
)
def _origin_point(rng: random.Random) -> Draft:
    a = _nonzero(rng, -9, 9)
    b = _nonzero(rng, -9, 9, avoid={a, -a})
    return Draft(
        stem=f"在平面直角坐标系中，点 $P({a},{b})$ 关于原点对称的点的坐标是{BLANK}",
        options=(
            Option(f"$({-a},{-b})$", True),
            Option(f"$({-a},{b})$", False, "只改变了横坐标的符号"),
            Option(f"$({a},{-b})$", False, "只改变了纵坐标的符号"),
            Option(f"$({b},{a})$", False, "把横、纵坐标互换了"),
        ),
        solution=(
            "关于原点对称的两个点，横坐标互为相反数，纵坐标也互为相反数",
            f"所以点 $P({a},{b})$ 关于原点对称的点是 $({-a},{-b})$",
        ),
        params={"a": a, "b": b},
    )


@item_model(f"{ORIGIN_SYMMETRIC}/sum", skill=ORIGIN_SYMMETRIC, band=2)
def _origin_sum(rng: random.Random) -> Draft:
    a = _nonzero(rng, -9, 9)
    b = _nonzero(rng, -9, 9, avoid={a, -a})
    m, n = -b, -a
    return Draft(
        stem=f"若点 $A(m,{a})$ 与点 $B({b},n)$ 关于原点对称，则 $m+n=$ {BLANK}",
        answer=sympy.Integer(m + n),
        solution=(
            f"关于原点对称的两个点，横、纵坐标都互为相反数，所以 $m={m}$，$n={n}$",
            f"$m+n={m}{signed(n)}={m + n}$",
        ),
        distractors={
            "没有改变符号": sympy.Integer(b + a),
            "只改变了横坐标的符号": sympy.Integer(-b + a),
            "只改变了纵坐标的符号": sympy.Integer(b - a),
        },
        params={"a": a, "b": b},
    )


# ---------------------------------------------------------------- 勾股数（八下 勾股定理）

PYTHAGOREAN_TRIPLES = "m8b-pythagorean.pythagorean-triples"


def _is_triple(text: str) -> bool:
    raw = re.findall(r"\d+(?:\.\d+)?", text)
    if len(raw) != 3 or any("." in v for v in raw):
        return False  # 勾股数必须是正整数
    x, y, z = sorted(int(v) for v in raw)
    return x > 0 and x * x + y * y == z * z


def _triple_check(params: Mapping[str, Any], text: str) -> bool:
    return _is_triple(text)


def _numbers(values: tuple[float, ...]) -> str:
    return "$" + ", ".join(f"{v:g}" for v in values) + "$"


@item_model(
    f"{PYTHAGOREAN_TRIPLES}/which",
    skill=PYTHAGOREAN_TRIPLES,
    band=1,
    kinds=("choice",),
    check=_triple_check,
)
def _which_triple(rng: random.Random) -> Draft:
    base = rng.choice([(3, 4, 5), (5, 12, 13), (8, 15, 17), (7, 24, 25)])
    k = rng.choice([1, 2, 3]) if base == (3, 4, 5) else 1
    triple = [k * v for v in base]
    if rng.random() < 0.5:  # 最大的数不放最后：只检验"前两个的平方和等于第三个"的学生会漏掉它
        triple = [triple[2], triple[0], triple[1]]
    x, y, z = base
    return Draft(
        stem=f"下列各组数中，是勾股数的一组是{BLANK}",
        options=(
            Option(_numbers(tuple(triple)), True),
            Option(
                _numbers((x / 10, y / 10, z / 10)),
                False,
                "满足平方关系但不是正整数，也当成了勾股数",
            ),
            Option(_numbers((k * x, k * y, k * z + 1)), False, "没有检验平方关系"),
            Option(_numbers((4, 5, 6)), False, "以为连续的三个整数就是勾股数"),
        ),
        solution=(
            "勾股数是能作为直角三角形三边长的三个正整数，即较小两数的平方和等于最大数的平方",
            f"${triple[0]}, {triple[1]}, {triple[2]}$ 中最大的是 ${max(triple)}$，"
            f"${k * x}^2+{k * y}^2={(k * x) ** 2 + (k * y) ** 2}={k * z}^2$，是勾股数；"
            "小数不是勾股数，其余两组不满足平方关系",
        ),
        params={"base": list(base), "k": k, "order": triple},
    )


# ---------------------------------------------------------------- 多边形及其对角线（八上 三角形）

POLYGON = "m8a-triangle.polygon-concept"


@item_model(f"{POLYGON}/diagonals", skill=POLYGON, band=1)
def _diagonals(rng: random.Random) -> Draft:
    n = rng.randint(5, 16)
    value = n * (n - 3) // 2
    return Draft(
        stem=f"一个 ${n}$ 边形共有 {BLANK} 条对角线",
        answer=sympy.Integer(value),
        solution=(
            f"从一个顶点出发可以引 $({n}-3)$ 条对角线，${n}$ 个顶点共引 ${n}\\times{n - 3}$ 条",
            f"每条对角线都被算了两次，所以共有 $\\frac{{{n}\\times{n - 3}}}{{2}}={value}$ 条",
        ),
        distractors={
            "只算了从一个顶点出发的对角线": sympy.Integer(n - 3),
            "对角线条数公式记错：忘了除以 2": sympy.Integer(n * (n - 3)),
            "对角线条数公式记错：把边也算进去了": sympy.Integer(n * (n - 1) // 2),
        },
        params={"n": n},
    )


@item_model(f"{POLYGON}/triangles-from-vertex", skill=POLYGON, band=1)
def _triangles_from_vertex(rng: random.Random) -> Draft:
    n = rng.randint(5, 16)
    return Draft(
        stem=f"从 ${n}$ 边形的一个顶点出发画出所有的对角线，可以把这个多边形分成 {BLANK} 个三角形",
        answer=sympy.Integer(n - 2),
        solution=(
            f"从一个顶点出发可以画 $({n}-3)$ 条对角线",
            f"这些对角线把多边形分成 ${n}-2={n - 2}$ 个三角形",
        ),
        distractors={
            "把对角线的条数当成了三角形的个数": sympy.Integer(n - 3),
            "以为每条边对应一个三角形": sympy.Integer(n),
            "多算了一个三角形": sympy.Integer(n - 1),
        },
        params={"n": n},
    )


# ---------------------------------------------------------------- 待定系数法求一次函数解析式（八下 一次函数）

UNDETERMINED = "m8b-linear-function.undetermined-coefficients"


def _line(rng: random.Random) -> tuple[int, int, int, int, int, int]:
    k = rng.choice([-3, -2, -1, 1, 2, 3])
    b = rng.randint(-5, 5)
    x1, x2 = rng.sample([-3, -2, -1, 1, 2, 3, 4], 2)
    return k, b, x1, k * x1 + b, x2, k * x2 + b


def _kx_plus_b(x: int) -> str:
    """把横坐标代进 kx+b：2k+b、-k+b。"""
    coefficient = {1: "", -1: "-"}.get(x, str(x))
    return f"{coefficient}k+b"


@item_model(f"{UNDETERMINED}/slope", skill=UNDETERMINED, band=2)
def _slope(rng: random.Random) -> Draft:
    k, b, x1, y1, x2, y2 = _line(rng)
    return Draft(
        stem=f"已知一次函数 $y=kx+b$ 的图象经过点 $({x1},{y1})$ 和 $({x2},{y2})$，则 $k=$ {BLANK}",
        answer=sympy.Integer(k),
        solution=(
            f"把两点代入 $y=kx+b$，得 ${y1}={_kx_plus_b(x1)}$，${y2}={_kx_plus_b(x2)}$",
            f"两式相减：${y2}-{paren(y1)}=({x2}-{paren(x1)})k$，所以 $k={k}$",
        ),
        distractors={
            "代入点的坐标时横纵坐标颠倒": sympy.Rational(x2 - x1, y2 - y1),
            "两式相减时前后顺序不一致": sympy.Integer(-k),
            "把截距 b 当成了 k": sympy.Integer(b),
        },
        params={"k": k, "b": b, "x1": x1, "x2": x2},
    )


@item_model(f"{UNDETERMINED}/intercept", skill=UNDETERMINED, band=2)
def _intercept(rng: random.Random) -> Draft:
    k, b, x1, y1, x2, y2 = _line(rng)
    return Draft(
        stem=f"已知一次函数 $y=kx+b$ 的图象经过点 $({x1},{y1})$ 和 $({x2},{y2})$，则 $b=$ {BLANK}",
        answer=sympy.Integer(b),
        solution=(
            f"把两点代入 $y=kx+b$，得 ${y1}={_kx_plus_b(x1)}$，${y2}={_kx_plus_b(x2)}$",
            f"两式相减得 $k={k}$，代回第一个式子：$b={y1}-{paren(k)}\\times{paren(x1)}={b}$",
        ),
        distractors={
            "代入点的坐标时横纵坐标颠倒": sympy.Integer(x1 - k * y1),
            "移项时符号弄反": sympy.Integer(-b),
            "把 k 当成了 b": sympy.Integer(k),
        },
        params={"k": k, "b": b, "x1": x1, "x2": x2},
    )


# ---------------------------------------------------------------- 近似数（七上 有理数的运算）

APPROXIMATE = "m7a-rational-ops.approximate-number"
_PLACES = ((1, "0.1"), (2, "0.01"), (3, "0.001"))


@item_model(f"{APPROXIMATE}/round", skill=APPROXIMATE, band=1, kinds=("fill",))
def _round(rng: random.Random) -> Draft:
    """只出填空：选择题的干扰项要写成同样的小数位数，"精确到的数位弄错了"这条易错写不出来，不凑数。"""
    digits, unit = rng.choice(_PLACES)
    step = Decimal(1).scaleb(-digits)
    while True:
        x = Decimal(rng.randint(1, 99)) + Decimal(rng.randint(1, 9999)) / Decimal(10000)
        rounded = x.quantize(step, rounding=ROUND_HALF_UP)
        truncated = x.quantize(step, rounding=ROUND_DOWN)
        # 结果末位不是 0（免得"末尾的 0 能不能去"的争议）、要进位（截取和四舍五入不一样，干扰项才有意义）
        if rounded != truncated and str(rounded)[-1] != "0" and len(str(x).split(".")[1]) > digits:
            break
    return Draft(
        stem=f"用四舍五入法把 ${x}$ 精确到 ${unit}$，结果是 {BLANK}",
        answer=sympy.Rational(str(rounded)),
        decimals=digits,
        solution=(
            f"精确到 ${unit}$，看它后面的一位：是 ${str(x).split('.')[1][digits]}$，满 $5$ 向前一位进 $1$",
            f"所以 ${x}\\approx {rounded}$",
        ),
        params={"x": str(x), "digits": digits},
    )


# ---------------------------------------------------------------- 分式的乘方（八上 分式）

FRACTION_POWER = "m8a-fraction.fraction-power"


@item_model(f"{FRACTION_POWER}/monomial", skill=FRACTION_POWER, band=1)
def _fraction_power(rng: random.Random) -> Draft:
    c = rng.choice([-3, -2, 2, 3])
    p, q, n = rng.choice([1, 2]), rng.choice([1, 2]), rng.choice([2, 3])
    numerator, denominator = c * a_**p, b_**q
    value = numerator**n / denominator**n
    return Draft(
        stem=(
            f"计算：$\\left(\\frac{{{latex(numerator)}}}{{{latex(denominator)}}}\\right)^{{{n}}}=$ {BLANK}"
        ),
        answer=value,
        answer_kind="expression",
        solution=(
            "分式乘方，把分子、分母分别乘方：$\\left(\\frac{a}{b}\\right)^n=\\frac{a^n}{b^n}$",
            f"分子 $({latex(numerator)})^{{{n}}}={latex(numerator**n)}$，"
            f"分母 $({latex(denominator)})^{{{n}}}={latex(denominator**n)}$，结果是 ${latex(value)}$",
        ),
        distractors={
            "只对分子乘方": numerator**n / denominator,
            "系数没有乘方": c * a_ ** (p * n) / b_ ** (q * n),
            "把乘方当成了指数相加": c**n * a_ ** (p + n) / b_ ** (q + n),
            "负数的偶次方符号弄错": -value,
        },
        params={"c": c, "p": p, "q": q, "n": n},
    )


# ---------------------------------------------------------------- 一元一次不等式组（七下 不等式与不等式组）

INEQUALITY_SYSTEM = "m7b-inequality.system-inequalities"


@item_model(
    f"{INEQUALITY_SYSTEM}/integer-solutions", skill=INEQUALITY_SYSTEM, band=2, kinds=("fill",)
)
def _integer_solutions(rng: random.Random) -> Draft:
    low = rng.randint(-4, 2)
    high = rng.randint(low + 2, low + 6)
    p = rng.randint(1, 5)
    r = rng.choice([2, 3])
    q, s = low + p, r * high
    count = high - low
    integers = "、".join(f"${v}$" for v in range(low + 1, high + 1))
    return Draft(
        stem=(
            f"不等式组 $\\left\\{{\\begin{{array}}{{l}}x+{p}>{q} \\\\ {r} x \\leq {s}\\end{{array}}\\right.$"
            f" 的整数解共有 {BLANK} 个"
        ),
        answer=sympy.Integer(count),
        solution=(
            f"解 $x+{p}>{q}$ 得 $x>{low}$；解 ${r} x \\leq {s}$ 得 $x \\leq {high}$",
            f"不等式组的解集是 ${low}<x \\leq {high}$，整数解是 {integers}，共 ${count}$ 个",
        ),
        distractors={
            "求公共部分时多算了左端点": sympy.Integer(count + 1),
            "求公共部分时漏了右端点": sympy.Integer(count - 1),
        },
        params={"low": low, "high": high, "p": p, "r": r},
    )


# ---------------------------------------------------------------- 用样本估计总体（八下 数据的分析）

ESTIMATE = "m8b-data-analysis.estimate-population"
_TRAITS = ("近视", "每天坚持锻炼一小时", "喜欢阅读", "参加了科技社团")


@item_model(f"{ESTIMATE}/proportion", skill=ESTIMATE, band=1, kinds=("fill",), contexts=_TRAITS)
def _estimate_proportion(rng: random.Random) -> Draft:
    trait = rng.choice(_TRAITS)
    total = rng.choice([600, 800, 1000, 1200, 1500, 2000])
    sample = rng.choice([40, 50, 100])
    k = rng.choice([v for v in range(5, sample - 4) if total * v % sample == 0])
    value = total * k // sample
    return Draft(
        stem=(
            f"某校有 ${total}$ 名学生，随机抽查了 ${sample}$ 名，其中 ${k}$ 名{trait}。"
            f"估计全校{trait}的学生约有 {BLANK} 名"
        ),
        answer=sympy.Integer(value),
        solution=(
            f"样本中{trait}的占 $\\frac{{{k}}}{{{sample}}}$",
            f"用样本估计总体：${total}\\times\\frac{{{k}}}{{{sample}}}={value}$（名）",
        ),
        distractors={
            "直接拿样本数量当总体数量": sympy.Integer(k),
            "算成了另一部分学生": sympy.Integer(total - value),
        },
        params={"total": total, "sample": sample, "k": k},
        context=trait,
    )


# ---------------------------------------------------------------- 点的平移与坐标变化（七下 平面直角坐标系）

TRANSLATE = "m7b-coordinate.translate-points"


def _translate_check(params: Mapping[str, Any], text: str) -> bool:
    return _point(text) == (params["a"] + params["dx"], params["b"] + params["dy"])


@item_model(
    f"{TRANSLATE}/two-steps", skill=TRANSLATE, band=1, kinds=("choice",), check=_translate_check
)
def _translate(rng: random.Random) -> Draft:
    a, b = rng.randint(-6, 6), rng.randint(-6, 6)
    h, v = rng.randint(1, 5), rng.randint(1, 5)
    sx, sy = rng.choice([1, -1]), rng.choice([1, -1])
    horizontal = "向右" if sx > 0 else "向左"
    vertical = "向上" if sy > 0 else "向下"
    dx, dy = sx * h, sy * v
    return Draft(
        stem=(
            f"把点 $P({a},{b})$ 先{horizontal}平移 ${h}$ 个单位长度，再{vertical}平移 ${v}$ 个单位长度，"
            f"得到点 $P'$，则点 $P'$ 的坐标是{BLANK}"
        ),
        options=(
            Option(f"$({a + dx},{b + dy})$", True),
            Option(f"$({a - dx},{b + dy})$", False, "左右与上下的加减弄混：左右反了"),
            Option(f"$({a + dx},{b - dy})$", False, "左右与上下的加减弄混：上下反了"),
            Option(f"$({a + dx},{b})$", False, "同时平移时只改了一个坐标"),
        ),
        solution=(
            "左右平移改变横坐标（右加左减），上下平移改变纵坐标（上加下减）",
            f"横坐标 ${a}{signed(dx)}={a + dx}$，纵坐标 ${b}{signed(dy)}={b + dy}$，"
            f"所以 $P'({a + dx},{b + dy})$",
        ),
        params={"a": a, "b": b, "dx": dx, "dy": dy},
    )


# ---------------------------------------------------------------- 三角形的分类（八上 三角形）

TRIANGLE_PARTS = "m8a-triangle.triangle-parts"
_ANGLE_KINDS = {"acute": "锐角三角形", "right": "直角三角形", "obtuse": "钝角三角形"}


def _angle_kind(angles: list[int]) -> str:
    largest = max(angles)
    return "acute" if largest < 90 else "right" if largest == 90 else "obtuse"


def _classify_check(params: Mapping[str, Any], text: str) -> bool:
    return text == _ANGLE_KINDS[_angle_kind(params["angles"])]


@item_model(
    f"{TRIANGLE_PARTS}/by-angles",
    skill=TRIANGLE_PARTS,
    band=1,
    kinds=("choice",),
    check=_classify_check,
)
def _classify_by_angles(rng: random.Random) -> Draft:
    kind = rng.choice(list(_ANGLE_KINDS))
    largest = {"acute": rng.randint(62, 88), "right": 90, "obtuse": rng.randint(95, 140)}[kind]
    rest = 180 - largest
    small = rng.choice([v for v in range(10, rest // 2) if rest - v != v and rest - v < largest])
    angles = [largest, small, rest - small]
    rng.shuffle(angles)
    shown = "、".join(f"${v}^\\circ$" for v in angles)
    return Draft(
        stem=f"一个三角形的三个内角分别是 {shown}，这个三角形是{BLANK}",
        options=tuple(
            Option(name, key == kind, None if key == kind else "按角分类时没有看最大的角")
            for key, name in _ANGLE_KINDS.items()
        ),
        solution=(
            "按角分类看最大的角：小于 $90^\\circ$ 是锐角三角形，等于 $90^\\circ$ 是直角三角形，"
            "大于 $90^\\circ$ 是钝角三角形",
            f"最大的角是 ${largest}^\\circ$，所以是{_ANGLE_KINDS[kind]}",
        ),
        params={"angles": angles},
    )


# ---------------------------------------------------------------- 用逆定理说明垂直（八下 勾股定理）

RIGHT_ANGLE = "m8b-pythagorean.right-angle-from-sides"
_OPPOSITE = {"BC": "A", "AC": "B", "AB": "C"}  # 边 → 对着它的角


def _right_angle_check(params: Mapping[str, Any], text: str) -> bool:
    return text == f"$\\angle {_OPPOSITE[params['hypotenuse']]}=90^\\circ$"


@item_model(
    f"{RIGHT_ANGLE}/which-angle",
    skill=RIGHT_ANGLE,
    band=1,
    kinds=("choice",),
    check=_right_angle_check,
)
def _which_angle(rng: random.Random) -> Draft:
    x, y, z = rng.choice([(3, 4, 5), (6, 8, 10), (5, 12, 13), (8, 15, 17), (9, 12, 15)])
    sides = ["AB", "BC", "AC"]
    rng.shuffle(sides)
    lengths = dict(zip(sides, (x, y, z), strict=True))
    hypotenuse = sides[2]
    given = "，".join(f"${s}={lengths[s]}$" for s in ("AB", "BC", "AC"))
    legs = [s for s in sides if s != hypotenuse]
    return Draft(
        stem=f"在 $\\triangle ABC$ 中，{given}，则下列结论正确的是{BLANK}",
        options=tuple(
            Option(
                f"$\\angle {angle}=90^\\circ$",
                angle == _OPPOSITE[hypotenuse],
                None if angle == _OPPOSITE[hypotenuse] else "直角不是对着最长边的那个角",
            )
            for angle in ("A", "B", "C")
        ),
        solution=(
            f"${legs[0]}^2+{legs[1]}^2={x * x}+{y * y}={z * z}={hypotenuse}^2$，"
            "由勾股定理的逆定理，这个三角形是直角三角形",
            f"直角是最长边 ${hypotenuse}$ 所对的角，即 $\\angle {_OPPOSITE[hypotenuse]}=90^\\circ$",
        ),
        params={"lengths": lengths, "hypotenuse": hypotenuse},
    )
