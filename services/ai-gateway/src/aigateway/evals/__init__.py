"""AI 质量评测：用带标准答案的题跑真实模型，量化"讲得对不对、够不够快"（docs/tech/ai-evals.md）。"""

from .cases import EvalCase, load_cases
from .runner import CaseResult, Report, evaluate

__all__ = ["CaseResult", "EvalCase", "Report", "evaluate", "load_cases"]
