"""课堂在线发现，不调用模型。"""

from __future__ import annotations

from typing import Annotated, Literal
from uuid import UUID

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field, field_validator

from ..ops import client_label
from .deps import _client_ip, get_container, rate_limit, require_auth, require_board
from .errors import ApiError

router = APIRouter(
    prefix="/v1/classroom/discovery", dependencies=[Depends(require_auth), Depends(rate_limit)]
)
Text = Annotated[str, Field(min_length=1, max_length=80)]


class ClassIdentity(BaseModel):
    school: Text
    grade: Literal["grade7", "grade8", "grade9"]
    class_name: Text = Field(alias="className")

    @field_validator("school", "class_name")
    @classmethod
    def nonblank(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("资料不能为空")
        return value.strip()


class Presence(ClassIdentity):
    device_id: UUID = Field(alias="deviceId")
    name: Annotated[str, Field(min_length=1, max_length=20)]

    @field_validator("name")
    @classmethod
    def nonblank_name(cls, value: str) -> str:
        if not value.strip():
            raise ValueError("姓名不能为空")
        return value.strip()

    seat: Annotated[str, Field(pattern=r"^(?:[1-9][0-9]{0,2})?$")] = ""


class Room(ClassIdentity):
    room_id: Annotated[str, Field(min_length=1, max_length=40)] = Field(alias="roomId")
    link: Annotated[str, Field(min_length=1, max_length=2048)]
    active: bool = True

    @field_validator("link")
    @classmethod
    def join_link(cls, value: str) -> str:
        if not value.startswith("aiclass-room://join?"):
            raise ValueError("invalid classroom link")
        return value


def network(request: Request) -> str:
    return _client_ip(request, trust_proxy=get_container(request).settings.trust_proxy)


@router.post("/presence")
def presence(body: Presence, request: Request) -> dict:
    try:
        return get_container(request).discovery.presence(
            network(request),
            str(body.device_id),
            body.school,
            body.grade,
            body.class_name,
            body.name,
            body.seat,
        )
    except ValueError as error:
        raise ApiError(409, "seat_conflict", str(error)) from error


@router.get("/classes", dependencies=[Depends(require_board)])
def classes(request: Request) -> dict:
    return {"classes": get_container(request).discovery.classes(network(request))}


@router.post("/rooms", dependencies=[Depends(require_board)])
def publish(body: Room, request: Request) -> dict:
    get_container(request).discovery.publish(
        network(request),
        client_label.get(),
        body.room_id,
        body.school,
        body.grade,
        body.class_name,
        body.link,
        active=body.active,
    )
    return {"ok": True}
