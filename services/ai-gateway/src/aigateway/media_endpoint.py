from ipaddress import ip_address
from urllib.parse import urlsplit


def _private_http_host(host: str | None) -> bool:
    if host in {"localhost", "host.docker.internal"}:
        return True
    try:
        address = ip_address(host or "")
    except ValueError:
        return False
    if address.is_loopback:
        return True
    if address.version != 4:
        return False
    first, second, *_ = address.packed
    return first == 10 or (first == 192 and second == 168) or (first == 172 and 16 <= second <= 31)


def media_origin(base_url: str) -> str:
    try:
        url = urlsplit(base_url.strip())
        port = url.port
    except ValueError:
        raise ValueError("M1_OCR_URL is invalid") from None
    if (
        not url.hostname
        or url.username is not None
        or url.password is not None
        or url.path not in {"", "/"}
        or url.query
        or url.fragment
        or port == 0
        or (
            url.scheme != "https"
            and not (url.scheme == "http" and _private_http_host(url.hostname))
        )
    ):
        raise ValueError("M1_OCR_URL requires HTTPS or a private HTTP endpoint")
    return base_url.strip().rstrip("/")
