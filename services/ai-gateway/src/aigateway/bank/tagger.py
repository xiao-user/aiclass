"""给题库里的题标知识点：用 light 档模型的 `problem.classify` 技能，一批 10 题。

导入的题没有我们的知识点编号。这一步是离线跑的（要用 .env 里配置的模型，花几毛钱），结果直接写回题库文件，
网关运行时不再需要分类。可以重复跑：已经有知识点的题跳过；--force 全部重标。

用法（在 services/ai-gateway 下，.env 里要配置好 MODEL_LIGHT 和密钥）：
    uv run python -m aigateway.bank.tagger content/bank/cmm_math_junior.jsonl
"""

from __future__ import annotations

import argparse
import asyncio
import sys
from collections import Counter
from pathlib import Path

from ..config import Settings
from ..content import load_knowledge_points
from ..harness import Harness
from ..harness.models import ModelRouter
from ..harness.models.base import Tier
from ..harness.tools import MATH_TOOLS, ToolRegistry
from ..recognition.service import CLASSIFY_SKILL, ClassifyInput
from .entries import BankRecord, dump_records, load_records

BATCH = 10
CONCURRENCY = 4


def _text(record: BankRecord) -> str:
    options = "\n".join(f"{o.key.upper()}. {o.text}" for o in record.options)
    return record.stem + (f"\n{options}" if options else "")


async def tag(
    records: list[BankRecord], harness: Harness, catalog: str, valid: set[str], *, force: bool
) -> int:
    """给 records 标知识点（原地修改），返回这次新标上的题数。"""
    todo = [r for r in records if force or not r.kp]
    gate = asyncio.Semaphore(CONCURRENCY)
    tagged = 0

    async def one(batch: list[BankRecord]) -> None:
        nonlocal tagged
        async with gate:
            try:
                result = await harness.run(
                    CLASSIFY_SKILL, ClassifyInput([_text(r) for r in batch], catalog)
                )
            except Exception as error:
                print(f"  这一批 {len(batch)} 题没标上：{error!r}"[:200], file=sys.stderr)
                return
        if len(result.items) != len(batch):
            print("  这一批返回的数量对不上，丢弃", file=sys.stderr)
            return
        for record, ids in zip(batch, result.items, strict=True):
            kept = [k for k in ids if k in valid][:3]
            if kept:
                record.kp = kept
                tagged += 1

    await asyncio.gather(*(one(todo[i : i + BATCH]) for i in range(0, len(todo), BATCH)))
    return tagged


async def main_async(path: Path, force: bool) -> None:
    settings = Settings()
    router = ModelRouter.from_settings(settings)
    if not router.available(Tier.light):
        raise SystemExit("没有配置 MODEL_LIGHT：在 .env 里配置模型和密钥后再跑")
    harness = Harness(router, ToolRegistry(MATH_TOOLS))
    points = load_knowledge_points(settings.content_dir)
    catalog = "\n".join(f"{p.id}：{p.name}" for p in points)
    records = load_records(path)
    before = sum(bool(r.kp) for r in records)
    tagged = await tag(records, harness, catalog, {p.id for p in points}, force=force)
    dump_records(records, path)
    counts = Counter(k for r in records for k in r.kp)
    print(
        f"{len(records)} 题，原来有知识点 {before} 题，这次新标 {tagged} 题，现在共 {sum(bool(r.kp) for r in records)} 题"
    )
    for kp, count in counts.most_common(8):
        print(f"  {count:>4}  {kp}")


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawTextHelpFormatter
    )
    parser.add_argument("path", type=Path, help="题库文件（*.jsonl）")
    parser.add_argument("--force", action="store_true", help="已有知识点的题也重新标")
    args = parser.parse_args(argv)
    asyncio.run(main_async(args.path, args.force))


if __name__ == "__main__":
    main()
