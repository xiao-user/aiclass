from __future__ import annotations

import json
from datetime import UTC, datetime, timedelta
from typing import Annotated, Any, Literal

from fastapi import APIRouter, Depends, Query, Request, Response
from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator
from starlette.concurrency import run_in_threadpool

from ..learning.store import GenerationConflict
from ..ops import client_label
from ..ops.learning_identity import learning_owner, student_owner
from .deps import get_container, rate_limit, require_auth, require_student
from .errors import ApiError

router = APIRouter(
    prefix="/v1/learning",
    dependencies=[
        Depends(require_auth),
        Depends(require_student),
        Depends(rate_limit),
    ],
)

MAX_RECORD_BYTES = 512 * 1024
MAX_FUTURE_SKEW = timedelta(minutes=5)
RecordKind = Literal["practiceRecord", "kpMastery", "mistake"]


class RecordChange(BaseModel):
    model_config = ConfigDict(extra="forbid", populate_by_name=True)

    kind: RecordKind
    id: str = Field(min_length=1, max_length=200)
    updated_at: datetime = Field(alias="updatedAt")
    deleted: bool = False
    payload: dict[str, Any] | None = None

    @field_validator("updated_at")
    @classmethod
    def aware_time(cls, value: datetime) -> datetime:
        if value.tzinfo is None or value.utcoffset() is None:
            raise ValueError("updatedAt must include a timezone")
        return value.astimezone(UTC)

    @model_validator(mode="after")
    def valid_payload(self) -> RecordChange:
        if not self.deleted and self.payload is None:
            raise ValueError("payload is required unless deleted")
        if self.deleted and self.payload is not None:
            raise ValueError("deleted records cannot include payload")
        if self.payload is not None:
            encoded = json.dumps(self.payload, ensure_ascii=False, separators=(",", ":")).encode()
            if len(encoded) > MAX_RECORD_BYTES:
                raise ValueError("record payload is too large")
        return self


class SyncRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    account_id: str | None = Field(default=None, alias="accountId")
    generation: int = Field(ge=0)
    records: list[RecordChange] = Field(max_length=100)


class ClearRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    account_id: str = Field(alias="accountId", min_length=1)
    generation: int = Field(ge=0)


def _require_account(account_id: str) -> None:
    if account_id != client_label.get():
        raise ApiError(409, "conflict", "learning account changed")


def _validate_time(records: list[RecordChange]) -> None:
    latest = datetime.now(UTC) + MAX_FUTURE_SKEW
    if any(record.updated_at > latest for record in records):
        raise ApiError(422, "invalid_input", "updatedAt is too far in the future")


@router.post("/records")
async def sync_records(body: SyncRequest, request: Request) -> dict[str, Any]:
    if body.account_id is not None:
        _require_account(body.account_id)
    _validate_time(body.records)
    container = get_container(request)
    records = [record.model_dump(by_alias=True) for record in body.records]
    try:
        stored, accepted, generation = await run_in_threadpool(
            container.learning_records.apply,
            student_owner(),
            body.generation,
            records,
        )
    except GenerationConflict:
        raise ApiError(409, "conflict", "learning data was cleared on another device") from None
    return {
        "accountId": client_label.get(),
        "generation": generation,
        "accepted": accepted,
        "authoritative": [record.to_wire() for record in stored],
        "cursor": max((record.server_seq for record in stored), default=0),
    }


@router.get("/records")
def pull_records(
    request: Request,
    response: Response,
    after: Annotated[int, Query(ge=0)] = 0,
    limit: Annotated[int, Query(ge=1, le=200)] = 200,
) -> dict[str, Any]:
    container = get_container(request)
    generation, records, cursor, has_more = container.learning_records.read(
        student_owner(),
        after=after,
        limit=limit,
    )
    response.headers["Cache-Control"] = "private, no-store"
    return {
        "accountId": client_label.get(),
        "generation": generation,
        "records": [record.to_wire() for record in records],
        "cursor": cursor,
        "hasMore": has_more,
    }


@router.delete("/records", status_code=204)
def erase_records(request: Request) -> Response:
    get_container(request).learning_records.erase(student_owner())
    return Response(status_code=204)


@router.post("/records/clear")
def clear_records(body: ClearRequest, request: Request) -> dict[str, int]:
    _require_account(body.account_id)
    try:
        generation = get_container(request).learning_records.erase(
            student_owner(), expected_generation=body.generation
        )
    except GenerationConflict:
        raise ApiError(409, "conflict", "learning generation changed") from None
    return {"generation": generation}


@router.delete("/memory", status_code=204)
async def forget_memory(request: Request) -> Response:
    owner = learning_owner.get()
    if owner is not None:
        get_container(request).tasks.erase(owner)
    return Response(status_code=204)
