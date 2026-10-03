"""题库：按题号或题干找到带标准答案、讲题脚本的题目（docs/tech/ai-gateway.md 5.2、question-bank.md）。

本地实现：教研示例题（客户端共用的脚本）+ 导入的开源题库（content/bank/*.jsonl）。
正式题库服务上线后换成检索服务，接口不变。
"""

from .entries import (
    FIGURES_DIR,
    BankEntry,
    BankRecord,
    RecordFigure,
    Reference,
    SourceInfo,
    bank_figure_url,
    dump_records,
    load_bank_dir,
    load_records,
    merge_entries,
    missing_figures,
)
from .search import (
    BankMatch,
    LocalQuestionBank,
    QuestionBank,
    normalize_stem,
    problem_text,
    signature,
)

__all__ = [
    "FIGURES_DIR",
    "BankEntry",
    "BankMatch",
    "BankRecord",
    "LocalQuestionBank",
    "QuestionBank",
    "RecordFigure",
    "Reference",
    "SourceInfo",
    "bank_figure_url",
    "dump_records",
    "load_bank_dir",
    "load_records",
    "merge_entries",
    "missing_figures",
    "normalize_stem",
    "problem_text",
    "signature",
]
