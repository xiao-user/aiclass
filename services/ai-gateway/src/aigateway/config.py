"""网关配置：环境变量优先，其次是工作目录下的 .env（样例见 .env.example）。"""

from __future__ import annotations

import hashlib
import os
from dataclasses import dataclass
from functools import cached_property
from pathlib import Path
from typing import Literal

from dotenv import dotenv_values
from pydantic import Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_REPO_ROOT = Path(__file__).resolve().parents[4]
_SERVICE_ROOT = Path(__file__).resolve().parents[2]

PROVIDER_PRESETS: dict[str, str] = {
    "dashscope": "https://dashscope.aliyuncs.com/compatible-mode/v1",
    "deepseek": "https://api.deepseek.com/v1",
    "ark": "https://ark.cn-beijing.volces.com/api/v3",
    "zhipu": "https://open.bigmodel.cn/api/paas/v4",
    "moonshot": "https://api.moonshot.cn/v1",
}


@dataclass(frozen=True)
class ProviderConfig:
    name: str
    base_url: str
    api_key: str


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_env: Literal["dev", "staging", "prod"] = "dev"
    log_level: str = "INFO"
    log_format: Literal["json", "text"] = "json"
    log_file: Path | None = None
    log_keep_days: int = Field(default=14, ge=1)

    auth_mode: Literal["dev", "token"] = "dev"
    auth_tokens: str = ""
    auth_board_tokens: str = ""
    aiclass_jwt_secret: SecretStr = SecretStr("")
    admin_token: str = ""
    trust_proxy: bool = False

    rate_limit_per_min: int = 120
    rate_limit_heavy_per_min: int = 20
    practice_daily_problem_cap: int = 1000
    practice_daily_hint_cap: int = 200
    practice_daily_report_cap: int = 20
    practice_hint_timeout_s: float = 8.0
    practice_policy: Literal["v1", "v2"] = "v1"
    practice_generate_daily: int = 200
    daily_token_budget: int = 0
    daily_token_budget_per_client: int = 0

    model_light: str = ""
    model_reasoning: str = ""
    model_vision: str = ""
    model_reasoning_effort: str = ""
    model_verify: str = ""
    model_verify_effort: str = ""
    model_solve: str = ""
    model_solve_effort: str = ""
    model_image_capable: str = ""
    model_timeout_s: float = 60.0
    model_first_chunk_light_s: float = 8.0
    model_first_chunk_vision_s: float = 45.0
    model_first_chunk_reasoning_s: float = 0.0
    model_first_chunk_verify_s: float = 0.0
    model_first_chunk_solve_s: float = 0.0
    model_breaker_failures: int = 3
    model_breaker_cooldown_s: float = 30.0

    ocr_engine: Literal["paddle", "vlm", "auto", "paddle_first", "fake"] = "auto"
    m1_ocr_url: str = ""
    m1_ocr_token: SecretStr = SecretStr("")
    m1_ocr_token_file: Path | None = None
    m1_voice_enabled: bool = False
    ocr_model_size: Literal["mobile", "server"] = "mobile"
    ocr_refine_boxes: bool = True
    ocr_orient_pages: bool = True
    recognition_stream: bool = True
    recognition_deadline_s: float = 90.0
    recognition_classify_concurrency: int = Field(default=3, ge=1)

    plan_cache_days: int = 30
    task_retention_days: int = 30
    plan_cache_memory_items: int = 500
    prepare_plan_on_recognition: bool = True
    plan_verify_grace_s: float = 6.0
    plan_verify_bank: bool = True
    plan_verify_steps: bool = True

    content_dir: Path = _REPO_ROOT / "apps" / "pad" / "assets" / "data"
    bank_dir: Path = _SERVICE_ROOT / "content" / "bank"
    data_dir: Path = _SERVICE_ROOT / "data"
    backup_dir: Path | None = None
    backup_keep: int = Field(default=30, ge=1)
    backup_interval_hours: float = Field(default=24.0, gt=0)
    files_ttl_days: int = 7

    heartbeat_s: float = 15.0

    model_prices: dict[str, tuple[float, float]] = {}

    @field_validator("log_file", "backup_dir", "m1_ocr_token_file", mode="before")
    @classmethod
    def _optional_path(cls, value: object) -> object:
        """空着就是不开；`~` 展开成家目录。"""
        if isinstance(value, str):
            value = value.strip()
            return Path(value).expanduser() if value else None
        return value

    def m1_ocr_credential(self) -> str:
        if self.m1_ocr_token_file is None:
            return self.m1_ocr_token.get_secret_value()
        try:
            token = self.m1_ocr_token_file.read_text(encoding="utf-8").strip()
        except (OSError, UnicodeError):
            raise ValueError("M1_OCR_TOKEN_FILE is unreadable") from None
        if not token:
            raise ValueError("M1_OCR_TOKEN_FILE is empty")
        return token

    @cached_property
    def providers(self) -> dict[str, ProviderConfig]:
        """从环境变量和 .env 中收集 LLM_<名称>_API_KEY / LLM_<名称>_BASE_URL。"""
        values: dict[str, str] = {
            k: v for k, v in dotenv_values(".env").items() if v is not None
        } | dict(os.environ)
        found: dict[str, ProviderConfig] = {}
        names = {
            key[len("LLM_") : -len("_API_KEY")].lower()
            for key in values
            if key.startswith("LLM_") and key.endswith("_API_KEY")
        }
        for name in names:
            api_key = values.get(f"LLM_{name.upper()}_API_KEY", "").strip()
            base_url = values.get(f"LLM_{name.upper()}_BASE_URL", "").strip() or (
                PROVIDER_PRESETS.get(name, "")
            )
            if api_key and base_url:
                found[name] = ProviderConfig(name=name, base_url=base_url, api_key=api_key)
        return found

    @property
    def tokens(self) -> dict[str, str]:
        """学生令牌 → 标签。没写标签的令牌，标签取令牌哈希的前几位（不暴露令牌）。"""
        return _parse_tokens(self.auth_tokens)

    @property
    def board_tokens(self) -> dict[str, str]:
        """课堂大屏令牌 → 标签（同 tokens 的写法）。"""
        return _parse_tokens(self.auth_board_tokens)

    def serving_problems(self) -> list[str]:
        """对外提供服务前必须解决的配置问题（prod 直接拒绝启动；其他环境只提醒）。"""
        problems: list[str] = []
        tokens = self.tokens
        if self.app_env == "prod" and self.auth_mode != "token":
            problems.append("APP_ENV=prod 必须同时设置 AUTH_MODE=token")
        if self.auth_mode == "token" and not tokens:
            problems.append("AUTH_MODE=token 需要在 AUTH_TOKENS 里至少写一个令牌")
        if any(len(t) < 16 for t in tokens):
            problems.append("AUTH_TOKENS 里有令牌短于 16 个字符（可用 openssl rand -hex 16 生成）")
        if self.admin_token and self.admin_token in tokens:
            problems.append("ADMIN_TOKEN 不能和学生令牌相同")
        boards = self.board_tokens
        if any(len(t) < 16 for t in boards):
            problems.append(
                "AUTH_BOARD_TOKENS 里有令牌短于 16 个字符（可用 openssl rand -hex 16 生成）"
            )
        if set(boards) & set(tokens):
            problems.append("AUTH_BOARD_TOKENS 里的令牌不能和学生令牌相同")
        if self.admin_token and self.admin_token in boards:
            problems.append("ADMIN_TOKEN 不能和大屏令牌相同")
        return problems


def _parse_tokens(raw: str) -> dict[str, str]:
    """「标签:令牌」逗号分隔 → 令牌 → 标签。没写标签的，标签取令牌哈希的前几位（不暴露令牌）。"""
    result: dict[str, str] = {}
    for item in (i.strip() for i in raw.split(",")):
        if not item:
            continue
        label, sep, token = item.partition(":")
        if not sep:
            token, label = item, f"client-{hashlib.sha256(item.encode()).hexdigest()[:6]}"
        result[token.strip()] = label.strip() or "client"
    return result
