"""命令行：uv run python -m aigateway.evals --suite solve plan --limit 60

用 .env 里配置的真实模型跑（会花钱：solve 每题约 3 千 token，plan 每题约 1 万 token）。
评测题默认读 evals/cases/*.jsonl；每次的完整结果写到 evals/reports/（不提交）。
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
from datetime import datetime
from pathlib import Path

from ..bank import FIGURES_DIR
from ..config import Settings
from ..content import load_knowledge_points
from ..figures import FigureLibrary
from ..harness import Harness
from ..harness.models import ModelRouter
from ..harness.models.base import Tier
from ..harness.tools import MATH_TOOLS, ToolRegistry
from ..ops import UsageMeter
from ..tutor.authoring import knowledge_catalog_text
from .cases import load_cases, pick
from .runner import CaseResult, evaluate

ROOT = Path(__file__).resolve().parents[3]  # services/ai-gateway


async def main_async(args: argparse.Namespace) -> int:
    settings = Settings()
    meter = UsageMeter()
    router = ModelRouter.from_settings(settings, meter=meter)
    if not router.available(Tier.reasoning):
        print("没有配置 MODEL_REASONING：在 .env 里配置模型和密钥后再跑", file=sys.stderr)
        return 2
    paths = args.cases or sorted((ROOT / "evals" / "cases").glob("*.jsonl"))
    cases = pick(
        load_cases(paths, settings.bank_dir),
        limit=args.limit,
        grade=args.grade,
        seed=args.seed,
        figures=args.figures,
    )
    if not cases:
        print(
            f"没有评测题（找过：{[str(p) for p in paths]}）。先用导入工具生成，见 docs/tech/ai-evals.md",
            file=sys.stderr,
        )
        return 2
    harness = Harness(router, ToolRegistry(MATH_TOOLS))
    catalog = knowledge_catalog_text(load_knowledge_points(settings.content_dir))
    library = None if args.no_images else FigureLibrary(None, settings.bank_dir / FIGURES_DIR)
    with_figures = sum(c.has_figures for c in cases)
    print(
        f"模型：{router.describe()}；{len(cases)} 道题（带配图 {with_figures} 道，"
        f"{'不给模型看图' if args.no_images else '给能看图的模型看图'}）；评测项：{args.suite}"
    )

    done = 0

    def progress(result: CaseResult) -> None:
        nonlocal done
        done += 1
        mark = "·" if result.correct else ("×" if result.correct is False else "!")
        print(
            f"  {mark} {done}/{len(cases) * len(args.suite)} {result.suite} {result.case} {result.seconds:.0f}s",
            flush=True,
        )

    report = await evaluate(
        harness,
        catalog,
        cases,
        suites=args.suite,
        concurrency=args.concurrency,
        timeout_s=args.timeout,
        verify_grace_s=settings.plan_verify_grace_s,
        meter=meter,
        figures=library,
        on_result=progress,
    )
    print()
    print(report.text())
    out = args.out or ROOT / "evals" / "reports"
    out.mkdir(parents=True, exist_ok=True)
    path = out / f"{datetime.now():%Y%m%d-%H%M%S}-{'+'.join(args.suite)}.json"
    path.write_text(
        json.dumps({"models": router.describe(), **report.to_json()}, ensure_ascii=False, indent=1),
        "utf-8",
    )
    print(f"\n完整结果：{path}")
    return 0


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawTextHelpFormatter
    )
    parser.add_argument("--suite", nargs="+", choices=["solve", "plan"], default=["solve"])
    parser.add_argument(
        "--cases", nargs="+", type=Path, help="评测题文件（默认 evals/cases/*.jsonl）"
    )
    parser.add_argument("--limit", type=int, help="最多跑几道（各年级尽量均匀，随机但固定种子）")
    parser.add_argument("--grade", choices=["grade7", "grade8", "grade9"])
    parser.add_argument(
        "--figures",
        choices=["any", "only", "none"],
        default="any",
        help="只评带配图的题（only）、只评不带配图的题（none），默认都评",
    )
    parser.add_argument(
        "--no-images",
        action="store_true",
        help="带配图的题也不给模型看图（对比看图有多大帮助）",
    )
    parser.add_argument("--seed", type=int, default=1)
    parser.add_argument("--concurrency", type=int, default=4)
    parser.add_argument("--timeout", type=float, default=240.0, help="每题最长等多少秒")
    parser.add_argument("--out", type=Path, help="结果目录（默认 evals/reports）")
    sys.exit(asyncio.run(main_async(parser.parse_args(argv))))


if __name__ == "__main__":
    main()
