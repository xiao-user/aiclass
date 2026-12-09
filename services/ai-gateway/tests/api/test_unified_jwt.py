import base64
import hashlib
import hmac
import json
import time

from aigateway.api.deps import _verify_unified_jwt


def _make_jwt(payload: dict, secret: str) -> str:
    header = base64.urlsafe_b64encode(b'{"alg":"HS256","typ":"JWT"}').rstrip(b"=").decode()
    body = (
        base64.urlsafe_b64encode(json.dumps(payload, separators=(",", ":")).encode())
        .rstrip(b"=")
        .decode()
    )
    sig = (
        base64.urlsafe_b64encode(
            hmac.new(secret.encode(), f"{header}.{body}".encode(), hashlib.sha256).digest()
        )
        .rstrip(b"=")
        .decode()
    )
    return f"{header}.{body}.{sig}"


def test_unified_jwt_maps_teacher_to_board_and_student_to_student():
    secret = "shared-unified-jwt-secret-at-least-32-chars"
    now = int(time.time())
    teacher_tok = _make_jwt({"sub": "usr_t1", "role": "teacher", "exp": now + 600}, secret)
    student_tok = _make_jwt({"sub": "usr_s1", "role": "student", "exp": now + 600}, secret)
    expired_tok = _make_jwt({"sub": "usr_s1", "role": "student", "exp": now - 10}, secret)

    assert _verify_unified_jwt(teacher_tok, secret) == ("jwt:usr_t1", "board")
    assert _verify_unified_jwt(student_tok, secret) == ("jwt:usr_s1", "student")
    assert _verify_unified_jwt(expired_tok, secret) is None
    assert _verify_unified_jwt(teacher_tok + "x", secret) is None
    assert _verify_unified_jwt(teacher_tok, "short") is None
