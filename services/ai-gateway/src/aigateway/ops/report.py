"""用量、花费与延迟看板：读 DATA_DIR/usage/*.jsonl（每次模型调用一笔）和 LOG_FILE 里的请求日志，生成一个自包含的 HTML。

    python -m aigateway.ops.report [--days 14] [--out 路径]

花费按 MODEL_PRICES（每百万 token 的输入、输出单价，元）估算；没配单价的模型只数 token，
页面上单独列出，花费合计不含它们。
"""

from __future__ import annotations

import argparse
import html
import json
import math
import re
from collections import Counter, defaultdict
from collections.abc import Callable, Iterable, Sequence
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from pathlib import Path

Prices = dict[str, tuple[float, float]]
_ID_SEGMENT = re.compile(r"(?=.*\d)[A-Za-z0-9_-]{8,}")


@dataclass(frozen=True)
class Call:
    day: date
    client: str
    model: str
    skill: str
    prompt: int
    completion: int
    ms: float
    first_chunk_ms: float | None


@dataclass(frozen=True)
class Request:
    day: date
    path: str
    status: int
    ms: float
    first_byte_ms: float | None
    app: str | None


@dataclass(frozen=True)
class Problem:
    ts: str
    level: str
    logger: str
    msg: str
    request_id: str


@dataclass
class Totals:
    calls: int = 0
    prompt: int = 0
    completion: int = 0
    cost: float = 0.0
    unpriced: int = 0
    ms: list[float] = field(default_factory=list)
    first_chunk_ms: list[float] = field(default_factory=list)

    @property
    def tokens(self) -> int:
        return self.prompt + self.completion

    def add(self, call: Call, cost: float | None) -> None:
        self.calls += 1
        self.prompt += call.prompt
        self.completion += call.completion
        self.ms.append(call.ms)
        if call.first_chunk_ms is not None:
            self.first_chunk_ms.append(call.first_chunk_ms)
        if cost is None:
            self.unpriced += 1
        else:
            self.cost += cost


@dataclass
class RouteTotals:
    requests: int = 0
    client_errors: int = 0
    server_errors: int = 0
    ms: list[float] = field(default_factory=list)
    first_byte_ms: list[float] = field(default_factory=list)

    def add(self, request: Request) -> None:
        self.requests += 1
        self.client_errors += 400 <= request.status < 500
        self.server_errors += request.status >= 500
        self.ms.append(request.ms)
        if request.first_byte_ms is not None:
            self.first_byte_ms.append(request.first_byte_ms)


@dataclass
class Report:
    since: date
    until: date
    generated: datetime
    total: Totals
    days: dict[date, Totals]
    skills: dict[str, Totals]
    models: dict[str, Totals]
    clients: dict[str, Totals]
    prices: Prices
    routes: dict[str, RouteTotals]
    builds: Counter[str]
    problems: list[Problem]
    has_log: bool
    skipped_lines: int


def price_for(prices: Prices, model: str) -> tuple[float, float] | None:
    return prices.get(model) or prices.get(model.split(":", 1)[-1])


def call_cost(call: Call, prices: Prices) -> float | None:
    price = price_for(prices, call.model)
    if price is None:
        return None
    return (call.prompt * price[0] + call.completion * price[1]) / 1_000_000


def percentile(values: Sequence[float], share: float) -> float | None:
    """最近秩法：P95 就是排好序后第 ⌈0.95·n⌉ 个。"""
    if not values:
        return None
    ordered = sorted(values)
    return ordered[max(0, math.ceil(share * len(ordered)) - 1)]


def route_of(path: str) -> str:
    """把路径里的会话号、文件号这类编号换成 {id}，同一个接口才能放在一起数。"""
    return "/".join("{id}" if _ID_SEGMENT.fullmatch(part) else part for part in path.split("/"))


def load_calls(usage_dir: Path, since: date, until: date) -> tuple[list[Call], int]:
    calls: list[Call] = []
    skipped = 0
    for path in sorted(usage_dir.glob("*.jsonl")) if usage_dir.is_dir() else []:
        try:
            day = date.fromisoformat(path.stem)
        except ValueError:
            skipped += 1
            continue
        if not since <= day <= until:
            continue
        for row in _json_lines(path.read_text(encoding="utf-8")):
            if row is None:
                skipped += 1
                continue
            calls.append(
                Call(
                    day=day,
                    client=str(row.get("client", "-")),
                    model=str(row.get("model", "-")),
                    skill=str(row.get("skill", "-")),
                    prompt=int(row.get("in", 0)),
                    completion=int(row.get("out", 0)),
                    ms=float(row.get("ms", 0)),
                    first_chunk_ms=row.get("first_chunk_ms"),
                )
            )
    return calls, skipped


def log_files(log_file: Path | None) -> list[Path]:
    """LOG_FILE 和它按天轮转出来的旧文件（gateway.jsonl.2026-11-22 这种）。"""
    if log_file is None or not log_file.parent.is_dir():
        return []
    return sorted(p for p in log_file.parent.glob(f"{log_file.name}*") if p.is_file())


def load_log(
    files: Iterable[Path], since: date, until: date
) -> tuple[list[Request], list[Problem], int]:
    requests: list[Request] = []
    problems: list[Problem] = []
    skipped = 0
    for path in files:
        for row in _json_lines(path.read_text(encoding="utf-8", errors="replace")):
            if row is None or "ts" not in row:
                skipped += 1
                continue
            stamp = str(row["ts"])
            try:
                day = datetime.fromisoformat(stamp).date()
            except ValueError:
                skipped += 1
                continue
            if not since <= day <= until:
                continue
            if row.get("logger") == "aigateway.request":
                requests.append(
                    Request(
                        day=day,
                        path=route_of(str(row.get("path", "-"))),
                        status=int(row.get("status", 0)),
                        ms=float(row.get("ms", 0)),
                        first_byte_ms=row.get("first_byte_ms"),
                        app=row.get("app"),
                    )
                )
            if row.get("level") in ("WARNING", "ERROR", "CRITICAL"):
                problems.append(
                    Problem(
                        ts=stamp,
                        level=str(row["level"]),
                        logger=str(row.get("logger", "-")),
                        msg=_problem_text(row),
                        request_id=str(row.get("request_id", "")),
                    )
                )
    problems.sort(key=lambda problem: problem.ts)
    return requests, problems, skipped


def _problem_text(row: dict) -> str:
    if row.get("logger") == "aigateway.request":
        return f"{row.get('method', '')} {row.get('path', '')} → {row.get('status', '')}"
    return str(row.get("msg", ""))


def _json_lines(text: str) -> Iterable[dict | None]:
    for line in text.splitlines():
        if not line.strip():
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError:
            yield None
            continue
        yield row if isinstance(row, dict) else None


def _grouped(calls: Iterable[Call], key: Callable[[Call], str], prices: Prices) -> dict:
    groups: dict[str, Totals] = defaultdict(Totals)
    for call in calls:
        groups[key(call)].add(call, call_cost(call, prices))
    return dict(sorted(groups.items(), key=lambda item: (-item[1].cost, -item[1].tokens)))


def build(
    usage_dir: Path,
    logs: Iterable[Path],
    *,
    prices: Prices,
    since: date,
    until: date,
    now: datetime,
) -> Report:
    calls, skipped_usage = load_calls(usage_dir, since, until)
    logs = list(logs)
    requests, problems, skipped_log = load_log(logs, since, until)
    total = Totals()
    days: dict[date, Totals] = {
        since + timedelta(days=offset): Totals() for offset in range((until - since).days + 1)
    }
    for call in calls:
        cost = call_cost(call, prices)
        total.add(call, cost)
        days[call.day].add(call, cost)
    routes: dict[str, RouteTotals] = defaultdict(RouteTotals)
    for request in requests:
        routes[request.path].add(request)
    return Report(
        since=since,
        until=until,
        generated=now,
        total=total,
        days=days,
        skills=_grouped(calls, lambda call: call.skill, prices),
        models=_grouped(calls, lambda call: call.model, prices),
        clients=_grouped(calls, lambda call: call.client, prices),
        prices=prices,
        routes=dict(sorted(routes.items(), key=lambda item: -item[1].requests)),
        builds=Counter(request.app or "（没带版本）" for request in requests),
        problems=problems[-20:],
        has_log=bool(logs),
        skipped_lines=skipped_usage + skipped_log,
    )


def _tokens(value: int) -> str:
    return f"{value / 10_000:.1f} 万" if value >= 10_000 else f"{value:,}"


def _yuan(value: float) -> str:
    if value == 0:
        return "¥0"
    return "<¥0.01" if value < 0.01 else f"¥{value:,.2f}"


def _ms(value: float | None) -> str:
    if value is None:
        return "—"
    return f"{value / 1000:.1f} 秒" if value >= 1000 else f"{value:.0f} 毫秒"


def _cost_cell(totals: Totals) -> str:
    if totals.unpriced == totals.calls:
        return '<span class="muted">未配单价</span>'
    note = (
        f'<span class="muted">（另 {totals.unpriced} 次未配单价）</span>' if totals.unpriced else ""
    )
    return f"{_yuan(totals.cost)}{note}"


def _table(head: Sequence[str], rows: Iterable[Sequence[str]], numeric_from: int = 1) -> str:
    cells = "".join(
        f'<th class="{"num" if i >= numeric_from else ""}">{html.escape(h)}</th>'
        for i, h in enumerate(head)
    )
    body = "".join(
        "<tr>"
        + "".join(
            f'<td class="{"num" if i >= numeric_from else ""}">{cell}</td>'
            for i, cell in enumerate(row)
        )
        + "</tr>"
        for row in rows
    )
    if not body:
        body = f'<tr><td colspan="{len(head)}" class="muted">这段时间没有数据</td></tr>'
    return f'<div class="table"><table><thead><tr>{cells}</tr></thead><tbody>{body}</tbody></table></div>'


def _chart(days: dict[date, Totals]) -> str:
    """每天的 token（输入 + 输出）：一组柱，悬停或聚焦看当天的数。"""
    width, height, left, bottom, top = 960, 240, 56, 28, 12
    plot_w, plot_h = width - left - 8, height - top - bottom
    peak = max((totals.tokens for totals in days.values()), default=0)
    scale = _nice_ceiling(peak)
    band = plot_w / max(1, len(days))
    bar = min(24.0, band * 0.6)
    parts = [
        f'<div class="chart-wrap"><svg viewBox="0 0 {width} {height}" role="img" '
        'aria-label="每天的 token 柱状图" class="chart">'
    ]
    for step in range(5):
        value = scale * step / 4
        y = top + plot_h - plot_h * step / 4
        parts.append(
            f'<line x1="{left}" x2="{width - 8}" y1="{y:.1f}" y2="{y:.1f}" class="{"axis" if step == 0 else "grid"}"/>'
            f'<text x="{left - 8}" y="{y + 4:.1f}" class="tick" text-anchor="end">{html.escape(_tokens(int(value)))}</text>'
        )
    label_every = max(1, math.ceil(len(days) / 10))
    for index, (day, totals) in enumerate(days.items()):
        x = left + band * index + (band - bar) / 2
        bar_h = plot_h * totals.tokens / scale if scale else 0
        label = f"{day.isoformat()}：{_tokens(totals.tokens)} token，{totals.calls} 次调用"
        if bar_h > 0:
            parts.append(
                f'<path d="{_rounded_bar(x, top + plot_h, bar, bar_h)}" class="bar" tabindex="0" '
                f'data-tip="{html.escape(label)}" aria-label="{html.escape(label)}"/>'
            )
        if index % label_every == 0 or index == len(days) - 1:
            parts.append(
                f'<text x="{x + bar / 2:.1f}" y="{height - 8}" class="tick" text-anchor="middle">{day:%m-%d}</text>'
            )
    parts.append("</svg></div>")
    return "".join(parts)


def _rounded_bar(x: float, base: float, width: float, height: float) -> str:
    radius = min(4.0, width / 2, height)
    top = base - height
    return (
        f"M{x:.1f},{base:.1f} V{top + radius:.1f} "
        f"Q{x:.1f},{top:.1f} {x + radius:.1f},{top:.1f} "
        f"H{x + width - radius:.1f} Q{x + width:.1f},{top:.1f} {x + width:.1f},{top + radius:.1f} "
        f"V{base:.1f} Z"
    )


def _nice_ceiling(value: float) -> float:
    if value <= 0:
        return 1.0
    magnitude = 10 ** math.floor(math.log10(value))
    return next(step * magnitude for step in (1, 2, 2.5, 5, 10) if step * magnitude >= value)


def render(report: Report) -> str:
    total = report.total
    unpriced = {model: t for model, t in report.models.items() if t.unpriced}
    tiles = [
        (
            "模型调用",
            f"{total.calls:,} 次",
            f"输入 {_tokens(total.prompt)} · 输出 {_tokens(total.completion)} token",
        ),
        (
            "估算花费",
            _yuan(total.cost),
            f"不含 {len(unpriced)} 个没配单价的模型" if unpriced else "全部模型都有单价",
        ),
        (
            "模型耗时",
            f"P50 {_ms(percentile(total.ms, 0.5))}",
            f"P95 {_ms(percentile(total.ms, 0.95))} · 首字 P50 {_ms(percentile(total.first_chunk_ms, 0.5))}",
        ),
    ]
    if report.has_log:
        requests = sum(route.requests for route in report.routes.values())
        errors = sum(route.server_errors for route in report.routes.values())
        tiles.append(("请求出错（5xx）", f"{errors:,} 次", f"共 {requests:,} 个请求"))
    tile_html = "".join(
        f'<div class="tile"><div class="label">{html.escape(a)}</div><div class="value">{html.escape(b)}</div>'
        f'<div class="muted">{html.escape(c)}</div></div>'
        for a, b, c in tiles
    )
    warning = ""
    if unpriced:
        names = "、".join(
            f"{html.escape(model)}（{t.unpriced} 次，{_tokens(t.tokens)} token）"
            for model, t in unpriced.items()
        )
        warning = f'<p class="note">花费合计没算这些模型（在 .env 的 MODEL_PRICES 里补上单价就会算进来）：{names}</p>'
    sections = [
        f"<h1>网关用量、花费与延迟</h1><p class='muted'>{report.since} 到 {report.until} · "
        f"生成于 {report.generated:%Y-%m-%d %H:%M}"
        + (f" · 跳过 {report.skipped_lines} 行读不懂的记录" if report.skipped_lines else "")
        + "</p>",
        f'<div class="tiles">{tile_html}</div>',
        warning,
        "<h2>每天的 token</h2>",
        _chart(report.days),
        _table(
            ["日期", "调用", "token", "估算花费"],
            (
                [
                    day.isoformat(),
                    f"{t.calls:,}",
                    _tokens(t.tokens),
                    _cost_cell(t) if t.calls else "—",
                ]
                for day, t in reversed(report.days.items())
                if t.calls
            ),
        ),
        "<h2>按技能</h2>",
        _table(
            ["技能", "调用", "输入", "输出", "耗时 P50", "耗时 P95", "首字 P50", "估算花费"],
            (
                [
                    html.escape(name),
                    f"{t.calls:,}",
                    _tokens(t.prompt),
                    _tokens(t.completion),
                    _ms(percentile(t.ms, 0.5)),
                    _ms(percentile(t.ms, 0.95)),
                    _ms(percentile(t.first_chunk_ms, 0.5)),
                    _cost_cell(t),
                ]
                for name, t in report.skills.items()
            ),
        ),
        "<h2>按模型</h2>",
        _table(
            ["模型", "调用", "输入", "输出", "单价（元 / 百万 token，入 / 出）", "估算花费"],
            (
                [
                    html.escape(name),
                    f"{t.calls:,}",
                    _tokens(t.prompt),
                    _tokens(t.completion),
                    (
                        "{:g} / {:g}".format(*price)
                        if (price := price_for(report.prices, name))
                        else '<span class="muted">未配置</span>'
                    ),
                    _cost_cell(t),
                ]
                for name, t in report.models.items()
            ),
        ),
        "<h2>按客户端</h2>",
        _table(
            ["客户端", "调用", "token", "估算花费"],
            (
                [html.escape(name), f"{t.calls:,}", _tokens(t.tokens), _cost_cell(t)]
                for name, t in report.clients.items()
            ),
        ),
    ]
    if report.has_log:
        sections += [
            "<h2>接口</h2>",
            _table(
                ["接口", "请求", "4xx", "5xx", "首字节 P50", "总耗时 P50", "总耗时 P95"],
                (
                    [
                        html.escape(path),
                        f"{r.requests:,}",
                        f"{r.client_errors:,}",
                        f"{r.server_errors:,}",
                        _ms(percentile(r.first_byte_ms, 0.5)),
                        _ms(percentile(r.ms, 0.5)),
                        _ms(percentile(r.ms, 0.95)),
                    ]
                    for path, r in report.routes.items()
                ),
            ),
            "<h2>客户端版本</h2>",
            _table(
                ["版本（X-App-Version）", "请求"],
                (
                    [html.escape(build), f"{count:,}"]
                    for build, count in report.builds.most_common()
                ),
            ),
            "<h2>最近的告警和错误</h2>",
            _table(
                ["时间", "级别", "来源", "内容", "请求号"],
                (
                    [
                        html.escape(p.ts),
                        html.escape(p.level),
                        html.escape(p.logger),
                        html.escape(p.msg[:300]),
                        html.escape(p.request_id),
                    ]
                    for p in reversed(report.problems)
                ),
                numeric_from=99,
            ),
        ]
    else:
        sections.append(
            '<p class="note">没有配置 LOG_FILE，接口、客户端版本、错误这几块没有数据。</p>'
        )
    return PAGE.replace("{{body}}", "\n".join(sections))


PAGE = """<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>网关用量看板</title>
<style>
:root { color-scheme: light; --page: #f9f9f7; --surface: #fcfcfb; --ink: #0b0b0b; --ink-2: #52514e;
  --muted: #898781; --grid: #e1e0d9; --axis: #c3c2b7; --bar: #2a78d6; --bar-hover: #3987e5;
  --ring: rgba(11,11,11,0.10); --note: #fff6e0; }
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) { color-scheme: dark; --page: #0d0d0d;
  --surface: #1a1a19; --ink: #f0efec; --ink-2: #c3c2b7; --grid: #2c2c2a; --axis: #383835;
  --bar: #3987e5; --bar-hover: #5598e7; --ring: rgba(255,255,255,0.10); --note: #2a2414; } }
:root[data-theme="dark"] { color-scheme: dark; --page: #0d0d0d; --surface: #1a1a19; --ink: #f0efec;
  --ink-2: #c3c2b7; --grid: #2c2c2a; --axis: #383835; --bar: #3987e5; --bar-hover: #5598e7;
  --ring: rgba(255,255,255,0.10); --note: #2a2414; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--page); color: var(--ink);
  font: 14px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }
main { max-width: 1100px; margin: 0 auto; padding: 24px 16px 48px; }
h1 { font-size: 22px; margin: 0 0 4px; } h2 { font-size: 16px; margin: 32px 0 8px; }
.muted { color: var(--muted); } .note { background: var(--note); padding: 8px 12px; border-radius: 8px; }
.tiles { display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 12px; margin-top: 16px; }
.tile { background: var(--surface); border-radius: 12px; padding: 12px 16px; box-shadow: 0 0 0 1px var(--ring); }
.tile .label { color: var(--ink-2); } .tile .value { font-size: 24px; font-weight: 600; margin: 2px 0; }
.chart-wrap { overflow-x: auto; background: var(--surface); border-radius: 12px; box-shadow: 0 0 0 1px var(--ring); }
.chart { display: block; width: 100%; min-width: 640px; height: auto; }
.chart .grid { stroke: var(--grid); stroke-width: 1; } .chart .axis { stroke: var(--axis); stroke-width: 1; }
.chart .tick { fill: var(--muted); font-size: 12px; font-variant-numeric: tabular-nums; }
.chart .bar { fill: var(--bar); cursor: default; outline: none; }
.chart .bar:hover, .chart .bar:focus { fill: var(--bar-hover); }
.table { overflow-x: auto; margin-top: 8px; background: var(--surface); border-radius: 12px; box-shadow: 0 0 0 1px var(--ring); }
table { border-collapse: collapse; width: 100%; }
th, td { padding: 6px 12px; text-align: left; white-space: nowrap; border-bottom: 1px solid var(--grid); }
th { color: var(--ink-2); font-weight: 500; } tr:last-child td { border-bottom: none; }
.num { text-align: right; font-variant-numeric: tabular-nums; }
#tip { position: fixed; pointer-events: none; background: var(--ink); color: var(--page); padding: 4px 8px;
  border-radius: 6px; font-size: 12px; display: none; }
</style></head>
<body><main>
{{body}}
</main><div id="tip" role="status"></div>
<script>
const tip = document.getElementById("tip");
function show(el, x, y) { tip.textContent = el.dataset.tip; tip.style.display = "block";
  tip.style.left = Math.min(x + 12, innerWidth - tip.offsetWidth - 8) + "px"; tip.style.top = (y - 36) + "px"; }
for (const bar of document.querySelectorAll(".bar")) {
  bar.addEventListener("pointermove", e => show(bar, e.clientX, e.clientY));
  bar.addEventListener("pointerleave", () => { tip.style.display = "none"; });
  bar.addEventListener("focus", () => { const r = bar.getBoundingClientRect(); show(bar, r.left, r.top); });
  bar.addEventListener("blur", () => { tip.style.display = "none"; });
}
</script>
</body></html>
"""


def main(argv: list[str] | None = None) -> int:
    from ..config import Settings

    parser = argparse.ArgumentParser(prog="python -m aigateway.ops.report")
    parser.add_argument("--days", type=int, default=14, help="看最近几天（含今天），默认 14")
    parser.add_argument("--out", type=Path, help="写到哪里，默认 DATA_DIR/reports/usage.html")
    args = parser.parse_args(argv)
    settings = Settings()
    today = date.today()
    report = build(
        settings.data_dir / "usage",
        log_files(settings.log_file),
        prices=settings.model_prices,
        since=today - timedelta(days=max(1, args.days) - 1),
        until=today,
        now=datetime.now(),
    )
    out = args.out or settings.data_dir / "reports" / "usage.html"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(render(report), encoding="utf-8")
    print(out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
