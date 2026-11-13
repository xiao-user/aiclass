"""稀缺细则（练习口径主考题 < 5 道，118 个）按出题方式分类，算第一版要出多少题；写出完整的细则缺口表 CSV。

分类是我按 skill_graph.json 的细则名称和定义逐条判断的（推断，没有教研核对）：
A 程序能算：数和式子的计算、坐标、文字条件里的几何计算、统计量、概率枚举——模板 + 程序代入 + SymPy 算答案
B 模型整题出：概念辨析、说法判断——没法由程序算出答案，要模型写整道题再核验
C 要图、作图或证明：题目离不开配图或者要学生画图、写证明；第一版不做
"""

from __future__ import annotations

import csv
import json
import sys

S = sys.argv[1]
OUT_CSV = sys.argv[2]

KIND = {
    # 0 道主考题（30）
    "m7a-rational-ops.approximate-number": "A",
    "m7a-geometry-basic.direction-angle": "C",
    "m7b-coordinate.ordered-pair": "B",
    "m7b-coordinate.translate-shapes": "A",
    "m7b-inequality.inequality-concept": "A",
    "m7b-inequality.number-line-solution": "C",
    "m7b-inequality.system-inequalities": "A",
    "m8a-triangle.triangle-parts": "A",
    "m8a-triangle.polygon-concept": "A",
    "m8a-congruent.congruent-concept": "A",
    "m8a-congruent.auxiliary-congruence": "C",
    "m8a-symmetry.draw-symmetric": "C",
    "m8a-symmetry.isosceles-judge": "A",
    "m8a-fraction.fraction-power": "A",
    "m8a-fraction.integer-exponent": "A",
    "m8b-pythagorean.pythagorean-triples": "A",
    "m8b-pythagorean.right-angle-from-sides": "A",
    "m8b-parallelogram.pgm-concept": "B",
    "m8b-linear-function.variable-constant": "B",
    "m8b-linear-function.function-concept": "B",
    "m8b-linear-function.function-domain": "A",
    "m8b-linear-function.function-graph": "C",
    "m8b-linear-function.linear-function-concept": "A",
    "m8b-linear-function.undetermined-coefficients": "A",
    "m8b-linear-function.linear-app": "A",
    "m8b-data-analysis.quartiles": "A*",  # 要先核对教材的四分位数算法
    "m8b-data-analysis.estimate-population": "A",
    "m9a-quadratic-eq.choose-solution": "B*",  # "最合适的解法"可能不唯一，不建议出
    "m9a-rotation.draw-rotation": "C",
    "m9a-rotation.origin-symmetric": "A",
    # 1～4 道主考题（88）
    "m7a-rational.rational-classify": "A",
    "m7a-rational.rational-context": "A",
    "m7a-rational-ops.subtract-rational": "A",
    "m7a-rational-ops.reciprocal": "A",
    "m7a-rational-ops.divide-rational": "A",
    "m7a-rational-ops.mult-div-mixed": "A",
    "m7a-rational-ops.scientific-notation": "A",
    "m7a-algebraic-expr.letters-for-numbers": "A",
    "m7a-algebraic-expr.polynomial": "A",
    "m7a-algebraic-expr.remove-brackets": "A",
    "m7a-linear-eq.transpose": "A",
    "m7a-linear-eq.solve-brackets": "A",
    "m7a-linear-eq.find-parameter": "A",
    "m7a-linear-eq-app.check-answer": "B",
    "m7a-linear-eq-app.work-problem": "A",
    "m7a-linear-eq-app.scheme-choice": "A",
    "m7a-linear-eq-app.digits-age": "A",
    "m7a-geometry-basic.solid-plane": "C",
    "m7a-geometry-basic.line-ray-segment": "A",
    "m7a-geometry-basic.line-axioms": "B",
    "m7a-geometry-basic.angle-concept": "C",
    "m7a-geometry-basic.angle-measure": "A",
    "m7a-geometry-basic.complementary-supplementary": "A",
    "m7b-parallel-lines.adjacent-vertical": "C",
    "m7b-parallel-lines.perpendicular": "C",
    "m7b-parallel-lines.distance-point-line": "C",
    "m7b-parallel-lines.add-auxiliary": "C",
    "m7b-real-numbers.sqrt-equations": "A",
    "m7b-coordinate.axes-coordinates": "A",
    "m7b-coordinate.quadrants": "A",
    "m7b-coordinate.axis-points": "A",
    "m7b-coordinate.distance-to-axes": "A",
    "m7b-coordinate.area-from-coordinates": "A",
    "m7b-coordinate.translate-points": "A",
    "m7b-coordinate.coordinates-describe": "B",
    "m7b-linear-system.substitution": "A",
    "m7b-linear-system.choose-method": "B*",
    "m7b-linear-system.three-var-system": "A",
    "m7b-inequality.solve-inequality": "A",
    "m7b-statistics.sampling-fair": "B",
    "m7b-statistics.choose-chart": "B",
    "m8a-triangle.median-area": "C",
    "m8a-triangle.exterior-angle": "A",
    "m8a-triangle.polygon-interior": "A",
    "m8a-triangle.polygon-exterior": "A",
    "m8a-congruent.sss": "C",
    "m8a-congruent.hl": "C",
    "m8a-congruent.choose-criterion": "C",
    "m8a-symmetry.symmetric-coordinates": "A",
    "m8a-symmetry.isosceles-properties": "A",
    "m8a-symmetry.equilateral": "C",
    "m8a-polynomial-mult.monomial-multiply": "A",
    "m8a-fraction.common-denominator": "A",
    "m8a-fraction.fraction-multiply-divide": "A",
    "m8a-fraction.fraction-add-subtract": "A",
    "m8a-fraction.extraneous-root": "A",
    "m8a-fraction.fraction-app": "A",
    "m8b-radical.like-radicals": "A",
    "m8b-radical.radical-add-subtract": "A",
    "m8b-pythagorean.shortest-surface": "C",
    "m8b-pythagorean.pythagorean-geometry": "C",
    "m8b-parallelogram.midline": "A",
    "m8b-parallelogram.square": "C",
    "m8b-parallelogram.quadrilateral-relations": "B",
    "m8b-parallelogram.midpoint-quadrilateral": "C",
    "m8b-linear-function.proportional-function": "A",
    "m8b-linear-function.linear-graph-properties": "A",
    "m8b-linear-function.linear-and-equation": "A",
    "m8b-linear-function.linear-and-inequality": "A",
    "m8b-linear-function.linear-translation": "A",
    "m8b-data-analysis.mode": "A",
    "m8b-data-analysis.choose-average": "B",
    "m8b-data-analysis.grouped-data": "A",
    "m9a-quadratic-eq.direct-sqrt": "A",
    "m9a-quadratic-eq.completing-square": "A",
    "m9a-quadratic-eq.quadratic-formula": "A",
    "m9a-quadratic-function.y-a-x-h": "A",
    "m9a-rotation.rotation-concept": "C",
    "m9a-rotation.central-symmetry": "C",
    "m9a-rotation.rotation-in-coordinates": "A",
    "m9a-circle.circle-concept": "B",
    "m9a-circle.cone-surface": "A",
    "m9a-probability.list-method": "A",
    "m9a-probability.probability-app": "A",
    "m9b-inverse-function.inverse-app": "A",
    "m9b-trig.trig-relations": "A",
    "m9b-trig.complementary-trig": "A",
    "m9b-trig.trig-calculator": "C",  # 要计算器，平板作答区没有
}

d = json.load(open(f"{S}/count.json"))
sk, names, raw = d["skill"], d["skill_names"], d["raw_core"]
lt5 = d["lt5"]
assert set(lt5) == set(KIND), (set(lt5) ^ set(KIND))

from collections import Counter

kinds = Counter(KIND[s].rstrip("*") for s in lt5)
print("118 个稀缺细则的分类", dict(kinds), "带 * 的（要先核对 / 不建议）", [s for s in lt5 if KIND[s].endswith("*")])

TARGET = 12  # 每个细则补到 12 道主考题（两组）：每档 4 道，其中至少 4 道是填空 / 解答
need = Counter()
for s in lt5:
    k = KIND[s]
    gap = max(0, TARGET - sk[s]["core"])
    need[k] += gap
print("补到 12 道主考题要出的题数（按分类）", dict(need))
a_skills = [s for s in lt5 if KIND[s] == "A"]
print("A 类（不含 A*）细则数", len(a_skills), "要出", sum(max(0, TARGET - sk[s]["core"]) for s in a_skills))

with open(OUT_CSV, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(
        [
            "细则id", "细则", "章", "主考题", "主考题(原始标签)", "用到它的题",
            "主考d1", "主考d2", "主考d3", "主考非选择",
            "d1选择", "d1填空", "d1解答", "d2选择", "d2填空", "d2解答", "d3选择", "d3填空", "d3解答",
            "出题方式(稀缺细则)",
        ]
    )
    for s, v in sk.items():
        g = v["grid"]
        w.writerow(
            [
                s, names[s], v["kp"], v["core"], raw.get(s, 0), v["uses"],
                v["core_d"]["1"], v["core_d"]["2"], v["core_d"]["3"], v["core_nonchoice"],
                g["d1-choice"], g["d1-fill"], g["d1-solve"], g["d2-choice"], g["d2-fill"], g["d2-solve"],
                g["d3-choice"], g["d3-fill"], g["d3-solve"],
                KIND.get(s, ""),
            ]
        )
print("写出", OUT_CSV)
