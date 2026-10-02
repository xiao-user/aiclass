"""网关配置：环境变量优先，其次是工作目录下的 .env（样例见 .env.example）。"""

from __future__ import annotations

import os
from dataclasses import dataclass
from functools import cached_property
from pathlib import Path
from typing import Literal

from dotenv import dotenv_values
from pydantic_settings import BaseSettings, SettingsConfigDict

_REPO_ROOT = Path(__file__).resolve().parents[4]
_SERVICE_ROOT = Path(__file__).resolve().parents[2]

# 常见国产模型服务商的 OpenAI 兼容地址。只需配置密钥：LLM_<名称>_API_KEY
PROVIDER_PRESETS: dict[str, str] = {
    "dashscope": "https://dashscope.aliyuncs.com/compatible-mode/v1",  # 阿里云百炼（通义千问）
    "deepseek": "https://api.deepseek.com/v1",
    "ark": "https://ark.cn-beijing.volces.com/api/v3",  # 火山方舟（豆包）
    "zhipu": "https://open.bigmodel.cn/api/paas/v4",  # 智谱（GLM）
    "moonshot": "https://api.moonshot.cn/v1",  # 月之暗面（Kimi）
}


@dataclass(frozen=True)
class ProviderConfig:
    name: str
    base_url: str
    api_key: str


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_env: Literal["dev", "staging", "prod"] = "dev"

    # dev：不校验令牌；token：只接受 AUTH_TOKENS 中的令牌（内测用，逗号分隔）
    auth_mode: Literal["dev", "token"] = "dev"
    auth_tokens: str = ""

    # 各档位的模型，写成「服务商:模型名」，多个用逗号分隔，依次作为备用
    model_light: str = ""
    model_reasoning: str = ""
    model_vision: str = ""
    # reasoning 档的推理程度（智谱的 reasoning_effort：max / high / low），空着按模型默认。
    # 智谱 GLM-5.3 默认 max：备课时 4000 个 token 全用来"想"，讲题脚本一个字没写出来
    model_reasoning_effort: str = ""
    model_timeout_s: float = 60.0

    # 识题引擎：paddle / vlm / auto（paddle 为主、vlm 兜底）/ fake（测试）
    ocr_engine: Literal["paddle", "vlm", "auto", "fake"] = "auto"
    # paddle 引擎的模型规格：mobile 快，server 准（适合 GPU 或 x86 服务器）
    ocr_model_size: Literal["mobile", "server"] = "mobile"

    content_dir: Path = _REPO_ROOT / "apps" / "pad" / "assets" / "data"
    data_dir: Path = _SERVICE_ROOT / "data"
    files_ttl_days: int = 7

    # 题库脚本逐字输出的节奏（与学生看到的"打字"效果有关），测试时设为 0
    typing_chars_per_tick: int = 3
    typing_tick_ms: int = 28

    heartbeat_s: float = 15.0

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
    def token_set(self) -> frozenset[str]:
        return frozenset(t.strip() for t in self.auth_tokens.split(",") if t.strip())
