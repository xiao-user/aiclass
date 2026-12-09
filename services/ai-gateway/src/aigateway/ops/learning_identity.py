"""Student account and device-profile learning scopes."""

import hashlib
import re
from contextvars import ContextVar

from .context import client_label

learning_owner: ContextVar[str | None] = ContextVar("learning_owner", default=None)
_KEY = re.compile(r"[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}")


def bind_learning_key(key: str | None) -> None:
    learning_owner.set(None)
    if key is None:
        return
    if not _KEY.fullmatch(key):
        raise ValueError("invalid learning credential")
    digest = hashlib.sha256(f"{client_label.get()}\0{key}".encode()).hexdigest()
    learning_owner.set("learning/" + digest)


def task_owner() -> str:
    return learning_owner.get() or client_label.get()


def student_owner() -> str:
    label = client_label.get()
    digest = hashlib.sha256(label.encode()).hexdigest()
    return "student/" + digest
