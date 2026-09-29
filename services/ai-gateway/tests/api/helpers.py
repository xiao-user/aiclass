import json

from httpx import ASGITransport, AsyncClient


def client_for(app) -> AsyncClient:
    return AsyncClient(transport=ASGITransport(app=app), base_url="http://gateway")


def parse_sse(text: str) -> list[tuple[str, dict]]:
    """把 SSE 文本拆成 (事件名, data)；忽略心跳注释。"""
    events = []
    for chunk in text.split("\n\n"):
        name, data = None, None
        for line in chunk.split("\n"):
            if line.startswith("event: "):
                name = line[len("event: ") :]
            elif line.startswith("data: "):
                data = json.loads(line[len("data: ") :])
        if name:
            events.append((name, data))
    return events


def completed(events: list[tuple[str, dict]]) -> dict:
    return next(data for name, data in events if name == "turn_completed")


def blocks(events: list[tuple[str, dict]]) -> list[dict]:
    return [data["block"] for name, data in events if name == "block_completed"]
