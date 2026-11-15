"""网关配置：环境变量优先，其次是工作目录下的 .env（样例见 .env.example）。"""

from __future__ import annotations

import hashlib
import os
from dataclasses import dataclass
from functools import cached_property
from pathlib import Path
from typing import Literal

from dotenv import dotenv_values
from pydantic import Field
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
    log_level: str = "INFO"

    # dev：不校验令牌；token：只接受 AUTH_TOKENS 中的令牌（内测用）。
    # AUTH_TOKENS 逗号分隔，每项写成「标签:令牌」（例如 ipad-liu:K3x...）或只写令牌；
    # 标签用于限流、用量统计和日志，不会出现令牌本身。prod 环境必须是 token 模式
    auth_mode: Literal["dev", "token"] = "dev"
    auth_tokens: str = ""
    # 课堂大屏（老师端 apps/board）的令牌，格式同 AUTH_TOKENS。只有这些令牌能取答案键
    # （/v1/classroom/keys，ai-protocol.md 4.14），也能调练习的取题接口；学生令牌取答案键返回 403
    auth_board_tokens: str = ""
    # 管理接口（/v1/admin/*：用量、复核队列）的令牌；空着就不开放这些接口
    admin_token: str = ""
    # 网关前面有反向代理（docker compose 里的 Caddy）时设为 true：按 X-Forwarded-For 认客户端地址
    trust_proxy: bool = False

    # 限流：每个客户端每分钟的请求数，0 表示不限。heavy 指识题、开始讲题、备课预热这类要调用模型的接口
    rate_limit_per_min: int = 120
    rate_limit_heavy_per_min: int = 20
    # 练习：每个客户端每天最多取多少道题的正文（0 = 不限）：防止整个题库被翻走
    practice_daily_problem_cap: int = 1000
    # 练习里「给我一个提示」：每个客户端每天最多让模型生成多少条（0 = 不限），超过后给通用提示，不报错；
    # 生成一条提示最多等多少秒，超时也给通用提示
    practice_daily_hint_cap: int = 200
    # 每个客户端每天最多举报几道题（POST /v1/practice/report，ai-protocol.md 4.11）；0 = 不限
    practice_daily_report_cap: int = 20
    practice_hint_timeout_s: float = 8.0
    # 推题策略：v1 一组开头排好（recommend）；v2 再打开逐题推题（POST /v1/practice/next，AI 精准学第一版，
    # docs/tech/adaptive-practice.md 第 12 节）。v1 时 next 返回 404，客户端照旧用 recommend
    practice_policy: Literal["v1", "v2"] = "v1"
    # 别的科目没题时按需出题（POST /v1/practice/generate，docs/tech/multi-subject.md 6.3）：每天最多收多少道
    # （按服务器本地时间的自然日），出题次数最多是它的 2 倍；0 = 关掉按需出题
    practice_generate_daily: int = 200
    # 每日 token 预算（提示 + 输出，按服务器本地时间的自然日算），超了拒绝新的识题和讲题。0 表示不限
    daily_token_budget: int = 0
    daily_token_budget_per_client: int = 0

    # 各档位的模型，写成「服务商:模型名」，多个用逗号分隔，依次作为备用
    model_light: str = ""
    model_reasoning: str = ""
    model_vision: str = ""
    # reasoning 档的推理程度（智谱的 reasoning_effort：max / high / low），空着按模型默认。
    # 智谱 GLM-5.3 默认 max：备课时 4000 个 token 全用来"想"，讲题脚本一个字没写出来
    model_reasoning_effort: str = ""
    # verify 档：备课之外再独立解一遍题，两个答案对不上就提醒学生"没把握"。要比备课更仔细（评测：
    # 难题上推理程度 high 比 low 正确率高得多），所以可以单独配模型和推理程度；不配就用 reasoning 档
    model_verify: str = ""
    model_verify_effort: str = ""
    # solve 档：别的科目按需出题时独立做题核对答案（docs/tech/multi-subject.md 6.3），比出题的模型强一档；
    # 不配就用 verify 档，再不配用 reasoning 档。讲题不用它
    model_solve: str = ""
    model_solve_effort: str = ""
    # 能看图的模型（服务商:模型名，逗号分隔）。出现在 MODEL_VISION 里的模型本来就能看图，不用重复写；
    # 这里补充"主要当文字模型用、但也支持图片输入"的模型。带配图的题备课、解题时，图片只发给能看图的模型
    model_image_capable: str = ""
    model_timeout_s: float = 60.0
    # 首字超时：主模型这么久还没吐出第一个字，就换备用模型（0 = 只受 model_timeout_s 约束）。
    # light 档回应学生要快（实测过 glm-4.7-flashx 偶尔 44 秒才回）；reasoning 档要先"想"，不设
    model_first_chunk_light_s: float = 8.0
    model_first_chunk_vision_s: float = 45.0
    model_first_chunk_reasoning_s: float = 0.0
    model_first_chunk_verify_s: float = 0.0
    model_first_chunk_solve_s: float = 0.0
    # 熔断：一个模型连续失败这么多次，冷却一段时间内先不用它，免得每个请求都等一遍超时
    model_breaker_failures: int = 3
    model_breaker_cooldown_s: float = 30.0

    # 识题引擎：vlm 视觉大模型；paddle 本地 PaddleOCR；auto 视觉大模型为主、paddle（已安装时）备用；
    # paddle_first 旧行为（paddle 为主、vlm 兜底）；fake 测试用
    ocr_engine: Literal["paddle", "vlm", "auto", "paddle_first", "fake"] = "auto"
    # paddle 引擎的模型规格：mobile 快，server 准（适合 GPU 或 x86 服务器）
    ocr_model_size: Literal["mobile", "server"] = "mobile"
    # 整页识题时用本地文字识别（PaddleOCR，装了才有）校准视觉大模型给的切题框：
    # 模型的框常常偏一两行，文字行的位置是准的（ai-gateway.md 6.5）
    ocr_refine_boxes: bool = True
    # 整页被拍成侧着、倒着的，读题之前先转正（PaddleOCR 的文档方向分类，装了才有）：
    # 模型估的切题框在侧着的页上完全不可信（ai-gateway.md 6.5）
    ocr_orient_pages: bool = True
    recognition_stream: bool = True
    recognition_deadline_s: float = 90.0
    recognition_classify_concurrency: int = Field(default=3, ge=1)

    # 备课：同一道题备过课就存起来（内存 + DATA_DIR/plans），别的学生拍到同一题直接用
    plan_cache_days: int = 30
    # 带练任务（检查点与对话、运行记录、判题缓存）自最后活动起保留这么多天，过期物理删除；
    # 清除学习数据时立即删除该学习作用域的全部任务（ai-protocol.md 设备档案学习作用域）
    task_retention_days: int = 30
    plan_cache_memory_items: int = 500
    # 识题得到单独一道题时，立刻在后台备课（学生确认题目、做完"读懂题意"的时间里就备好了）
    prepare_plan_on_recognition: bool = True
    # 备课完成后，最多再等第二意见这么多秒；还没来就先用备课结果，第二意见回来后再更新缓存和复核队列。
    # 2026-10-18 从 20 降到 6：备课不挂工具后通常 12～17 秒就完成，独立求解约 13 秒，宽限再给 20 秒
    # 会把省下的时间又等回去（做题慢的题最坏 37 秒）；6 秒能接住大多数只差一点的第二意见。
    plan_verify_grace_s: float = 6.0
    # 题库题的标准答案再独立核对一次：备课交出去之后另起一次不带标准答案的求解，对不上记入复核队列
    # （不提醒学生、不拖慢讲题）；每道题多花一次求解的 token（约 1～2 分钱），备课有缓存所以只花一次
    plan_verify_bank: bool = True
    # 教学检查点（备课的中间步骤）的答案键：备课交出去之后在后台逐个独立作答一次（不给答案键），一致的恢复
    # 对错反馈、冲突的不再出（ai-gateway.md 5.6）。每份备课多 1～5 次 verify 档调用，备课有缓存所以只花一次
    plan_verify_steps: bool = True

    content_dir: Path = _REPO_ROOT / "apps" / "pad" / "assets" / "data"
    # 题库（导入的题目 JSONL）；evals 里的评测题不在其中
    bank_dir: Path = _SERVICE_ROOT / "content" / "bank"
    data_dir: Path = _SERVICE_ROOT / "data"
    files_ttl_days: int = 7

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
