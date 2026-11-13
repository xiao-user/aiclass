# AI 补题：证据和材料

[ai-item-generation.md](../ai-item-generation.md) 用到的原始结果。

| 文件 | 是什么 |
|---|---|
| `skill-gaps.csv` | 2026-11-12 三件修补之前的数（修补以后的汇总见主文档 1.8，要逐行的表就重跑脚本）。285 个细则的题量：主考题（练习口径、原始标签口径）、用到它的题、三档难度 × 三种题型，最后一列是稀缺细则的出题方式（A 程序能算 / B 模型整题 / C 要图或证明，带 `*` 的要先核对或不建议） |
| `stored-variants-review.md` | 网关存档里 52 份备课的同类题，42 道数学题逐条手算的结论 |
| `blind-review-sheet.csv` | 盲评打分表（第 6.3 节）：题目几列由脚本填，评分人填后面五列 |
| `scripts/` | 统计和模拟脚本，只读题库，不调模型 |

## 重跑统计

在 `services/ai-gateway` 下（`S` 是脚本目录，`O` 是放结果的目录）：

```bash
S=../../docs/tech/ai-item-generation/scripts O=/tmp/ai-item-gaps && mkdir -p $O
PYTHONPATH=$S uv run --no-sync python $S/count.py $O/count.json      # 细则 × 难度 × 题型
PYTHONPATH=$S uv run --no-sync python $S/simulate.py $O/sim.json     # 模拟学生（约 1 分钟），另写 sim_skill_raw.json、sim_chapter_raw.json
PYTHONPATH=$S uv run --no-sync python $S/extra.py $O                 # 原始标签口径、kp 归章、预计答对率
python3 $S/classify.py $O $O/skill-gaps.csv                         # 分类 + 缺口表
```

`simulate.py` 加第二个参数 `mixed` 只跑"每天一组为你推荐"。题库或 `policy.py` 改了以后重跑，数字会变。

## 盲评怎么做（第 6.3 节）

1. 脚本从题库和题池里按 6.3 的规则抽 120 道，填 `编号`、`细则`、`年级`、`题目`、`给出的答案` 五列，**来源另存一份对照表，不给评分人**
2. 两位老师各拿一份，独立填后五列：先自己做题，再看"给出的答案"判对错；难度按这个年级的学生打
3. 收回后用对照表还原来源，算两组平均分、bootstrap 区间和 Cohen's κ
