"""发现流程：网络/班级隔离、座号冲突、TTL 和角色权限。"""

from uuid import uuid4

import pytest

from aigateway.classroom.discovery import Discovery
from aigateway.harness.models import ModelRouter
from aigateway.main import create_app

from .helpers import client_for
from .test_ops_api import TOKENS, bearer, secured


@pytest.fixture
def directory(tmp_path):
    now = [1000.0]
    return Discovery(tmp_path / "discovery.sqlite3", lambda: now[0]), now


def test_groups_are_network_school_grade_and_class_scoped(directory):
    discovery, _ = directory
    for network, school, grade, group in [
        ("a", "一中", "grade7", "1班"),
        ("b", "一中", "grade7", "1班"),
        ("a", "二中", "grade7", "1班"),
        ("a", "一中", "grade8", "1班"),
        ("a", "一中", "grade7", "2班"),
    ]:
        discovery.presence(network, str(uuid4()), school, grade, group, "同学", "")
    assert len(discovery.classes("a")) == 4
    assert len(discovery.classes("b")) == 1
    discovery.publish("a", "board", "room", "一中", "grade7", "1班", "link", active=True)
    assert len(discovery.presence("a", "mine", "一中", "grade7", "1班", "同学", "")["rooms"]) == 1
    assert not discovery.presence("b", "mine", "一中", "grade7", "1班", "同学", "")["rooms"]
    assert not discovery.presence("a", "other", "一中", "grade7", "2班", "同学", "")["rooms"]


def test_assignments_conflicts_and_expiry(directory):
    discovery, now = directory
    first = discovery.presence("a", "one", "学校", "grade7", "１班", "甲", "")
    again = discovery.presence("a", "one", "学校", "grade7", "1班", "甲", "")
    assert first["seat"] == again["seat"] == "1"
    assert discovery.presence("a", "two", "学校", "grade7", "1班", "乙", "")["seat"] == "2"
    with pytest.raises(ValueError):
        discovery.presence("a", "three", "学校", "grade7", "1班", "丙", "1")
    discovery.publish("a", "board", "r", "学校", "grade7", "1班", "link", active=True)
    now[0] += 91
    assert not discovery.classes("a")
    assert not discovery.presence("a", "one", "学校", "grade7", "1班", "甲", "")["rooms"]


def test_multiple_classrooms_and_explicit_unpublish(directory):
    discovery, _ = directory
    for room in ("one", "two"):
        discovery.publish("a", "dev", room, "学校", "grade7", "1班", room, active=True)
    assert len(discovery.presence("a", "p", "学校", "grade7", "1班", "甲", "")["rooms"]) == 2
    discovery.publish("a", "dev", "one", "学校", "grade7", "1班", "one", active=False)
    assert len(discovery.presence("a", "p", "学校", "grade7", "1班", "甲", "")["rooms"]) == 1


async def test_api_authorization_validation_and_discovery(settings):
    board_token = "board:tok-discovery-cccccccccccc"
    app = create_app(secured(settings, auth_board_tokens=board_token), router=ModelRouter({}))
    student = bearer(TOKENS.split(",")[0].split(":")[1])
    teacher = bearer(board_token.split(":")[1])
    data = {
        "deviceId": str(uuid4()),
        "school": "学校",
        "grade": "grade7",
        "className": "1班",
        "name": "甲",
    }
    async with client_for(app) as client:
        assert (await client.get("/v1/classroom/discovery/classes")).status_code == 401
        assert (
            await client.get("/v1/classroom/discovery/classes", headers=student)
        ).status_code == 403
        assert (
            await client.post("/v1/classroom/discovery/presence", headers=student, json=data)
        ).status_code == 200
        groups = (await client.get("/v1/classroom/discovery/classes", headers=teacher)).json()[
            "classes"
        ]
        assert groups[0]["students"][0]["name"] == "甲"
        room = {
            "roomId": "one",
            "school": "学校",
            "grade": "grade7",
            "className": "1班",
            "link": "aiclass-room://join?v=1",
        }
        assert (
            await client.post("/v1/classroom/discovery/rooms", headers=student, json=room)
        ).status_code == 403
        assert (
            await client.post("/v1/classroom/discovery/rooms", headers=teacher, json=room)
        ).status_code == 200
        assert (
            len(
                (
                    await client.post(
                        "/v1/classroom/discovery/presence", headers=student, json=data
                    )
                ).json()["rooms"]
            )
            == 1
        )
        assert (
            await client.post(
                "/v1/classroom/discovery/presence", headers=student, json={**data, "school": " "}
            )
        ).status_code == 422
