# 题库文件

这个目录里的 `*.jsonl` 是网关运行时读取的题库，镜像里也带着。格式、来源评估、导入步骤见
[docs/tech/question-bank.md](../../../../docs/tech/question-bank.md)。

| 文件 | 来源 | 许可证 |
|---|---|---|
| `cmm_math_junior.jsonl` | [CMM-Math](https://huggingface.co/datasets/ecnu-icalk/cmm-math)（华东师范大学 ICALK） | BSD-3-Clause |
| `figures/cmm-*.jpg` | 同上，题目配图（数据集 `images.zip` 里的 1,492 张，小图原样，超过 900 像素的缩小） | BSD-3-Clause |
| `tags/skill_tags.jsonl`、`tags/skill_tags_skipped.jsonl` | 题库题的细分知识点标签（AI 逐题标注，没有教研审核），格式和规则见 question-bank.md 的"细分知识点标签" | 本项目 |

文件由 `python -m aigateway.bank.importers.cmm_math` 生成（配图用 `--images images.zip`，见 question-bank.md 第 4 节），
一行一道题（**这一层的每个 `*.jsonl` 网关都当题库读**，别的数据放子目录，标签就在 `tags/`），`figures` 字段写它用到的配图文件名；`figures/` 里的文件不要手改：重新导入会清理不再用到的图。每道题的 `source` 字段带着数据集、许可证、
原编号和题目原来的出处。

## CMM-Math

> Liu, Wentao; Pan, Qianjun; Zhang, Yi; Liu, Zhuo; Wu, Ji; Zhou, Jie; Zhou, Aimin; Chen, Qin; Jiang, Bo; He, Liang.
> *CMM-Math: A Chinese Multimodal Math Dataset To Evaluate and Enhance the Mathematics Reasoning of Large
> Multimodal Models.* arXiv:2409.02834, 2024.

数据集卡片声明的许可证是 BSD-3-Clause，没有给出单独的版权行。BSD-3-Clause 的条件（再分发时保留）：

```
Copyright (c) CMM-Math authors (ECNU-ICALK)
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted
provided that the following conditions are met:

1. Redistributions of source code must retain the above copyright notice, this list of conditions and
   the following disclaimer.
2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and
   the following disclaimer in the documentation and/or other materials provided with the distribution.
3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or
   promote products derived from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED
WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A
PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR
ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED
TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING
NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
POSSIBILITY OF SUCH DAMAGE.
```

题目本身来自各地公开的试卷和练习，题目原作者的权利不因数据集的许可证而消失；**正式商用前请法务确认**（见
docs/tech/question-bank.md 第 6 节）。
