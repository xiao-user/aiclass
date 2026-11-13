"""AI 补题：模板出题、核验、写进题池（docs/tech/ai-item-generation.md）。

离线运行，不在网关的请求路径上：`python -m aigateway.practice.generation`（见 __main__.py）。
"""

from . import templates  # noqa: F401  注册模板
from .checks import Candidate, render
from .models import REGISTRY, Draft, ItemModel, Option

__all__ = ["REGISTRY", "Candidate", "Draft", "ItemModel", "Option", "render"]
