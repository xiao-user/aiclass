"""出题命令（在 services/ai-gateway 下）：

    uv run --no-sync python -m aigateway.practice.generation list
    uv run --no-sync python -m aigateway.practice.generation preview --out <文件>          # 不调模型
    uv run --no-sync python -m aigateway.practice.generation run --per-template 5 [--template 关键词 ...]

- list：列出模板（细则、难度档、能出的题型）
- preview：每个模板按前几个种子排好的题写成 JSONL（题干、选项、答案、解析），不调模型、不进题池。
  客户端的测试读它，检查每个模板写出的公式都能被客户端解析（核验链 L2）
- run：**会调用真实模型（要花钱）**：.env 里配置的 light 档改写措辞、verify 档独立求解。
  通过的题追加进题池（content/bank/generated/items.jsonl），每一次模型调用和被拒的原因写进
  data/practice/generation/<批次>/（calls.jsonl、report.json），先读这两个文件再决定要不要用这批题
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
from datetime import datetime
from pathlib import Path

from ...bank import load_bank_dir
from ...bank.search import LocalQuestionBank
from ...config import Settings
from ...content import load_knowledge_points
from ...harness import Harness
from ...harness.models import ModelRouter
from ...harness.tools import MATH_TOOLS, ToolRegistry
from ...ops import UsageMeter
from ..pool import POOL_FILE, dump_pool, load_pool
from . import REGISTRY, render
from .pipeline import Generator


def _skill_names(settings: Settings) -> dict[str, str]:
    data = json.loads((Path(settings.content_dir) / "skill_graph.json").read_text("utf-8"))
    return {s["id"]: s["name"] for s in data["skills"]}


def _pick(patterns: list[str] | None) -> list:
    models = list(REGISTRY.values())
    if patterns:
        models = [m for m in models if any(p in m.id for p in patterns)]
    return models


def _list() -> None:
    for model in REGISTRY.values():
        print(f"{model.id}\tband {model.band}\t{'/'.join(model.kinds)}")


def _preview(out: Path, seeds: int) -> None:
    rows = []
    for model in REGISTRY.values():
        for seed in range(seeds):
            for kind in model.kinds:
                c = render(model, seed, kind)
                if c is None:
                    continue
                rows.append(
                    {
                        "template": model.id,
                        "seed": seed,
                        "kind": kind,
                        "stem": c.stem,
                        "options": [{"key": k, "text": t} for k, t in c.options],
                        "answer": {"kind": c.answer_kind, "value": c.answer_value},
                        "analysis": c.analysis,
                    }
                )
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows), "utf-8")
    print(f"wrote {len(rows)} renderings to {out}")


async def _run(args: argparse.Namespace) -> None:
    settings = Settings()
    meter = UsageMeter()
    harness = Harness(ModelRouter.from_settings(settings, meter=meter), ToolRegistry(MATH_TOOLS))
    pool_path = Path(args.pool) if args.pool else settings.bank_dir / POOL_FILE
    existing = load_pool(pool_path)
    run = datetime.now().strftime("%Y%m%d-%H%M%S")
    run_dir = (
        Path(args.run_dir) if args.run_dir else settings.data_dir / "practice" / "generation" / run
    )
    generator = Generator(
        harness,
        points=load_knowledge_points(settings.content_dir),
        skill_names=_skill_names(settings),
        bank=LocalQuestionBank(load_bank_dir(settings.bank_dir)),
        existing=existing,
        run=run,
        run_dir=run_dir,
        solver_runs=args.solver_runs,
        wording=not args.no_wording,
    )
    report = await generator.generate(_pick(args.template), args.per_template)
    if report.accepted and not args.dry_run:
        dump_pool([*existing, *report.accepted], pool_path)
    print(json.dumps(report.summary(), ensure_ascii=False, indent=1))
    print(f"calls and rejections: {run_dir}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="python -m aigateway.practice.generation")
    sub = parser.add_subparsers(dest="command", required=True)
    sub.add_parser("list")
    preview = sub.add_parser("preview")
    preview.add_argument("--out", required=True)
    preview.add_argument("--seeds", type=int, default=20)
    run = sub.add_parser("run")
    run.add_argument("--template", action="append", help="只跑 id 里含这个关键词的模板，可以写几次")
    run.add_argument("--per-template", type=int, default=5)
    run.add_argument("--solver-runs", type=int, default=3)
    run.add_argument("--no-wording", action="store_true")
    run.add_argument("--pool", help="题池文件，默认 content/bank/generated/items.jsonl")
    run.add_argument(
        "--run-dir", help="写调用记录和报告的目录，默认 data/practice/generation/<批次>"
    )
    run.add_argument("--dry-run", action="store_true", help="只出报告，不写进题池")
    args = parser.parse_args(argv)
    if args.command == "list":
        _list()
    elif args.command == "preview":
        _preview(Path(args.out), args.seeds)
    else:
        asyncio.run(_run(args))
    return 0


if __name__ == "__main__":
    sys.exit(main())
