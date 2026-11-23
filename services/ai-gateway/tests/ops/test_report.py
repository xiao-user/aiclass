"""用量看板：按天 / 技能 / 模型 / 客户端汇总、按单价估花费、没配单价的单独列出、请求日志、页面转义。"""

import json
from datetime import date, datetime

import pytest

from aigateway.ops.report import build, log_files, main, percentile, render, route_of

PRICES = {"zhipu:glm-5.3-flash": (0.8, 2.8)}
SINCE, UNTIL = date(2026, 11, 21), date(2026, 11, 23)


def call(model="zhipu:glm-5.3-flash", skill="tutor.decide", client="ipad-liu", ms=1000, **more):
    return {"client": client, "tier": "light", "model": model, "in": 1_000_000, "out": 100_000,
            "ms": ms, "skill": skill, **more}  # fmt: skip


def write_usage(directory, day, rows, tail=""):
    directory.mkdir(parents=True, exist_ok=True)
    text = "".join(json.dumps(row) + "\n" for row in rows) + tail
    (directory / f"{day}.jsonl").write_text(text, encoding="utf-8")


def log_line(**fields):
    return json.dumps({"ts": "2026-11-23T10:00:00.000", "level": "INFO", **fields}) + "\n"


def test_usage_is_summed_by_day_skill_model_and_client_with_estimated_cost(tmp_path):
    usage = tmp_path / "usage"
    write_usage(usage, "2026-11-20", [call()])
    write_usage(usage, "2026-11-22", [call(ms=1000, first_chunk_ms=400), call(ms=3000)])
    write_usage(usage, "2026-11-23", [call(model="zhipu:glm-5.3", skill="plan")], tail="{half")

    report = build(usage, [], prices=PRICES, since=SINCE, until=UNTIL, now=datetime(2026, 11, 23))

    assert report.total.calls == 3
    assert report.total.cost == pytest.approx(2 * (0.8 + 0.28))
    assert report.total.unpriced == 1
    assert [t.calls for t in report.days.values()] == [0, 2, 1]
    assert report.skills["tutor.decide"].calls == 2
    assert report.skills["tutor.decide"].first_chunk_ms == [400]
    assert report.models["zhipu:glm-5.3"].unpriced == 1
    assert report.clients["ipad-liu"].tokens == 3 * 1_100_000
    assert report.skipped_lines == 1


def test_a_price_without_the_provider_prefix_also_counts(tmp_path):
    write_usage(tmp_path / "usage", "2026-11-23", [call()])
    report = build(
        tmp_path / "usage",
        [],
        prices={"glm-5.3-flash": (0.8, 2.8)},
        since=SINCE,
        until=UNTIL,
        now=datetime(2026, 11, 23),
    )
    assert report.total.unpriced == 0


def test_percentiles_use_the_nearest_rank():
    values = list(range(1, 101))
    assert (percentile(values, 0.5), percentile(values, 0.95)) == (50, 95)
    assert percentile([], 0.5) is None
    assert percentile([7], 0.95) == 7


def test_ids_in_paths_are_folded_so_one_endpoint_is_one_row():
    assert route_of("/v1/tutor/sessions/3f9a1c2b7d4e/turns") == "/v1/tutor/sessions/{id}/turns"
    assert route_of("/v1/files/a1b2c3d4e5f6.png") == "/v1/files/a1b2c3d4e5f6.png"
    assert route_of("/v1/practice/recommend") == "/v1/practice/recommend"


def test_request_lines_errors_and_app_builds_come_from_the_log(tmp_path):
    log = tmp_path / "logs" / "gateway.jsonl"
    log.parent.mkdir()
    log.write_text(
        log_line(logger="aigateway.request", path="/v1/tutor/sessions/3f9a1c2b7d4e/turns",
                 status=200, ms=900, first_byte_ms=120, app="0.1.0+412.ab12cd34")
        + log_line(logger="aigateway.request", method="POST", path="/v1/tutor/sessions/9b8a7c6d5e4f/turns",
                   status=502, ms=50, first_byte_ms=50, level="WARNING", request_id="r9")
        + log_line(logger="aigateway.ops.backup", level="ERROR", msg="backup failed")
        + "not json\n",
        encoding="utf-8",
    )  # fmt: skip
    (tmp_path / "logs" / "gateway.jsonl.2026-11-22").write_text(
        log_line(logger="aigateway.request", path="/healthz", status=200, ms=2, first_byte_ms=2)
        .replace("2026-11-23", "2026-11-22"),
        encoding="utf-8",
    )  # fmt: skip

    report = build(
        tmp_path / "usage",
        log_files(log),
        prices=PRICES,
        since=SINCE,
        until=UNTIL,
        now=datetime(2026, 11, 23),
    )

    turns = report.routes["/v1/tutor/sessions/{id}/turns"]
    assert (turns.requests, turns.server_errors) == (2, 1)
    assert report.routes["/healthz"].requests == 1
    assert report.builds["0.1.0+412.ab12cd34"] == 1
    assert [p.msg for p in report.problems] == [
        "POST /v1/tutor/sessions/9b8a7c6d5e4f/turns → 502",
        "backup failed",
    ]
    assert report.problems[0].request_id == "r9"
    assert report.skipped_lines == 1


def test_the_page_escapes_labels_and_names_the_unpriced_models(tmp_path):
    write_usage(
        tmp_path / "usage",
        "2026-11-23",
        [call(client="<script>alert(1)</script>"), call(model="zhipu:glm-5.3")],
    )
    page = render(
        build(
            tmp_path / "usage",
            [],
            prices=PRICES,
            since=SINCE,
            until=UNTIL,
            now=datetime(2026, 11, 23, 9, 30),
        )
    )

    assert "<script>alert(1)</script>" not in page
    assert "&lt;script&gt;alert(1)&lt;/script&gt;" in page
    assert "花费合计没算这些模型" in page and "zhipu:glm-5.3（1 次" in page
    assert "没有配置 LOG_FILE" in page
    assert page.count('class="bar"') == 1


def test_the_command_line_writes_the_page(tmp_path, monkeypatch, capsys):
    data = tmp_path / "data"
    write_usage(data / "usage", date.today().isoformat(), [call()])
    monkeypatch.chdir(tmp_path)
    monkeypatch.setenv("DATA_DIR", str(data))
    monkeypatch.setenv("MODEL_PRICES", json.dumps(PRICES))

    assert main(["--days", "3"]) == 0

    out = data / "reports" / "usage.html"
    assert capsys.readouterr().out.strip() == str(out)
    assert "¥1.08" in out.read_text(encoding="utf-8")
