import ast
from pathlib import Path

import pytest

SRC = Path(__file__).resolve().parents[1] / "src"
PACKAGE = SRC / "aigateway"
HARNESS = PACKAGE / "harness"
MODEL_ADAPTERS = HARNESS / "models"
HARNESS_MAY_IMPORT = ("aigateway.harness", "aigateway.config", "aigateway.ops")
MODEL_SDKS = ("openai", "anthropic", "zhipuai", "zai", "litellm")


def imported_names(path: Path, source: str) -> list[tuple[int, str]]:
    package = list(path.relative_to(SRC).parent.parts)
    names: list[tuple[int, str]] = []
    for node in ast.walk(ast.parse(source)):
        if isinstance(node, ast.Import):
            names += [(node.lineno, alias.name) for alias in node.names]
        elif isinstance(node, ast.ImportFrom):
            base = package[: len(package) - node.level + 1] if node.level else []
            module = ".".join([*base, *([node.module] if node.module else [])])
            names += [(node.lineno, f"{module}.{alias.name}") for alias in node.names]
    return names


def _within(name: str, prefixes: tuple[str, ...]) -> bool:
    return any(name == prefix or name.startswith(f"{prefix}.") for prefix in prefixes)


def harness_violations(path: Path, source: str) -> list[str]:
    if not path.is_relative_to(HARNESS):
        return []
    return [
        f"{path.relative_to(SRC)}:{line}  {name}  ← Harness 是通用运行时，只引 harness、config、ops；"
        "教学策略、TutorBlock 和各业务包不进 Harness，由 Agent / Skill 传进来"
        for line, name in imported_names(path, source)
        if _within(name, ("aigateway",)) and not _within(name, HARNESS_MAY_IMPORT)
    ]


def model_sdk_violations(path: Path, source: str) -> list[str]:
    if path.is_relative_to(MODEL_ADAPTERS):
        return []
    return [
        f"{path.relative_to(SRC)}:{line}  {name}  ← 模型只经 Harness 调：新增 AI 能力写成 Skill，"
        "模型 SDK 只在 harness/models/ 的适配器里用"
        for line, name in imported_names(path, source)
        if _within(name, MODEL_SDKS)
    ]


def _sources() -> dict[Path, str]:
    return {path: path.read_text(encoding="utf-8") for path in sorted(PACKAGE.rglob("*.py"))}


def test_scans_the_package():
    sources = _sources()
    assert len(sources) > 100
    assert sum(path.is_relative_to(HARNESS) for path in sources) > 10


@pytest.mark.parametrize("rule", [harness_violations, model_sdk_violations])
def test_source_follows_import_rules(rule):
    found = [hit for path, source in _sources().items() for hit in rule(path, source)]
    assert not found, "\n" + "\n".join(found)


@pytest.mark.parametrize(
    ("path", "source"),
    [
        (HARNESS / "runtime.py", "from ..tutor.agent import TutorAgent"),
        (HARNESS / "models" / "router.py", "from ...protocol.blocks import TutorBlock"),
        (HARNESS / "skill.py", "from aigateway.education.policy import LEARNING_RULES"),
        (HARNESS / "agent.py", "from .. import practice"),
        (HARNESS / "tools" / "base.py", "import aigateway.ask.agent"),
    ],
)
def test_harness_rule_catches_domain_imports(path, source):
    found = harness_violations(path, source)
    assert len(found) == 1
    assert "Harness 是通用运行时" in found[0]


@pytest.mark.parametrize(
    ("path", "source"),
    [
        (HARNESS / "runtime.py", "from ..ops.context import skill_name"),
        (HARNESS / "models" / "router.py", "from ...config import Settings"),
        (HARNESS / "agent.py", "from .skill import Skill\nfrom aigateway import config"),
        (PACKAGE / "tutor" / "agent.py", "from ..protocol.blocks import TutorBlock"),
    ],
)
def test_harness_rule_allows_runtime_imports(path, source):
    assert harness_violations(path, source) == []


def test_model_sdk_rule_catches_direct_model_clients():
    assert (
        len(model_sdk_violations(PACKAGE / "tutor" / "turn.py", "from openai import AsyncOpenAI"))
        == 1
    )
    assert len(model_sdk_violations(HARNESS / "runtime.py", "import anthropic")) == 1
    assert len(model_sdk_violations(PACKAGE / "ask" / "agent.py", "from zai.types import x")) == 1
    assert (
        model_sdk_violations(
            MODEL_ADAPTERS / "openai_compatible.py", "from openai import AsyncOpenAI"
        )
        == []
    )
    assert (
        model_sdk_violations(
            PACKAGE / "tutor" / "turn.py", "from ..harness.models.base import Tier"
        )
        == []
    )
