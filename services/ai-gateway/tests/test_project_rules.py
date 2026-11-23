import ast
import io
import re
import tokenize
from pathlib import Path

import pytest

TESTS = Path(__file__).resolve().parent
SERVICE = TESTS.parent
SRC = SERVICE / "src"
PACKAGE = SRC / "aigateway"
HARNESS = PACKAGE / "harness"
MODEL_ADAPTERS = HARNESS / "models"
HARNESS_MAY_IMPORT = ("aigateway.harness", "aigateway.config", "aigateway.ops")
MODEL_SDKS = ("openai", "anthropic", "zhipuai", "zai", "litellm")

ALLOWED_COMMENTS: dict[str, frozenset[str]] = {}
TOOL_DIRECTIVE = re.compile(
    r"noqa(?::\s*[A-Z0-9]+(?:\s*,\s*[A-Z0-9]+)*)?"
    r"|type:\s*ignore(?:\[[\w, -]+\])?"
    r"|pragma:\s*no\s*cover"
    r"|fmt:\s*(?:off|on|skip)"
    r"|ruff:\s*noqa(?::\s*[A-Z0-9]+(?:\s*,\s*[A-Z0-9]+)*)?"
)
LICENSE_HEADER = re.compile(r"copyright|license|spdx", re.IGNORECASE)
EXCEPT_CLAUSE = re.compile(r"^\s*except\b.*:\s*$")
NOT_CODE = {
    tokenize.COMMENT,
    tokenize.NL,
    tokenize.NEWLINE,
    tokenize.ENCODING,
    tokenize.INDENT,
    tokenize.DEDENT,
    tokenize.ENDMARKER,
}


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


def comment_violations(
    path: Path, source: str, allowed: dict[str, frozenset[str]] = ALLOWED_COMMENTS
) -> list[str]:
    name = path.relative_to(SERVICE).as_posix()
    lines = source.splitlines()
    tokens = list(tokenize.generate_tokens(io.StringIO(source).readline))
    first_code = next((t.start[0] for t in tokens if t.type not in NOT_CODE), len(lines) + 1)
    licensed = any(
        LICENSE_HEADER.search(t.string)
        for t in tokens
        if t.type == tokenize.COMMENT and t.start[0] < first_code
    )
    return [
        f"{name}:{token.start[0]}  {token.string}  ← 注释只留给许可、构建指令和代码里看不出来的"
        "兼容或故障恢复约定：意图用命名和结构表达；故障恢复说明写在 except 块的第一行；"
        "看不出来的兼容约定登记进本文件的 ALLOWED_COMMENTS"
        for token in tokens
        if token.type == tokenize.COMMENT
        and not (
            _is_tool_directive(token.string)
            or (token.start[0] == 1 and token.string.startswith("#!"))
            or (token.start[0] <= 2 and re.search(r"coding[:=]", token.string))
            or (token.start[0] < first_code and licensed)
            or _opens_except_block(lines, token.start[0])
            or token.string in allowed.get(name, frozenset())
        )
    ]


def _is_tool_directive(comment: str) -> bool:
    parts = [part.strip() for part in comment.split("#")[1:] if part.strip()]
    return bool(parts) and all(TOOL_DIRECTIVE.fullmatch(part) for part in parts)


def _opens_except_block(lines: list[str], row: int) -> bool:
    for line in reversed(lines[: row - 1]):
        if line.strip() and not line.strip().startswith("#"):
            return bool(EXCEPT_CLAUSE.match(line))
    return False


def _sources() -> dict[Path, str]:
    return {path: path.read_text(encoding="utf-8") for path in sorted(PACKAGE.rglob("*.py"))}


def _service_sources() -> dict[Path, str]:
    return {
        path: path.read_text(encoding="utf-8")
        for root in (SRC, TESTS)
        for path in sorted(root.rglob("*.py"))
    }


def test_scans_the_package():
    sources = _sources()
    assert len(sources) > 100
    assert sum(path.is_relative_to(HARNESS) for path in sources) > 10
    assert Path(__file__).resolve() in _service_sources()


@pytest.mark.parametrize("rule", [harness_violations, model_sdk_violations])
def test_source_follows_import_rules(rule):
    found = [hit for path, source in _sources().items() for hit in rule(path, source)]
    assert not found, "\n" + "\n".join(found)


def test_comments_are_only_directives_licenses_and_recovery_notes():
    found = [
        hit
        for path, source in _service_sources().items()
        for hit in comment_violations(path, source)
    ]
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


@pytest.mark.parametrize(
    "source",
    [
        "# 讲题入口\nimport os\n",
        "seconds = 1  # 秒\n",
        "def f():\n    # 先取数据\n    return 1\n",
        "try:\n    f()\nexcept OSError:\n    log()\n    # 不在第一行\n",
        "try:\n    f()\nexcept OSError:  # 写在 except 这一行\n    pass\n",
        "x = f(a)  # type: ignore[arg-type]  # 顺手解释一句\n",
        "#\nx = 1\n",
    ],
)
def test_comment_rule_catches_explanations(source):
    found = comment_violations(PACKAGE / "tutor" / "x.py", source)
    assert len(found) == 1
    assert "except 块的第一行" in found[0]


@pytest.mark.parametrize(
    "source",
    [
        "#!/usr/bin/env python3\n# -*- coding: utf-8 -*-\nimport os\n",
        "# Copyright 2026 AIClass\n# 讲题服务\nimport os\n",
        "from .x import y  # noqa: F401\n",
        "x = f(a)  # type: ignore[arg-type]\n",
        "raise ValueError  # pragma: no cover\n",
        "TABLE = [1, 2]  # fmt: skip\n",
        "try:\n    f()\nexcept OSError:\n    # 文件可能已经被清掉，下次再删。\n    pass\n",
        "try:\n    f()\nexcept (OSError, ValueError) as error:\n    # 两行的\n    # 恢复说明\n    log(error)\n",
        'TEXT = """\n# 字符串里的井号不是注释\n"""\n',
        "URL = 'https://example.com/#anchor'\n",
    ],
)
def test_comment_rule_allows_directives_licenses_and_recovery(source):
    assert comment_violations(PACKAGE / "tutor" / "x.py", source) == []


def test_comment_rule_allows_registered_compat_conventions():
    path = PACKAGE / "tutor" / "x.py"
    source = "legacy = True  # 旧版客户端还会发这个字段\n"
    assert len(comment_violations(path, source)) == 1
    allowed = {"src/aigateway/tutor/x.py": frozenset({"# 旧版客户端还会发这个字段"})}
    assert comment_violations(path, source, allowed) == []
