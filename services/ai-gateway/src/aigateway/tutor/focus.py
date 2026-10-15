"""The current learning target. This is Tutor domain state, not a runtime phase."""

from dataclasses import dataclass
from typing import Literal

from ..protocol.problem import Problem
from ..protocol.tutor import ConversationMessage
from .script import ScriptStep


@dataclass(frozen=True)
class TutorFocus:
    kind: Literal["original", "variant"]
    problem: Problem
    step: ScriptStep
    conversation: tuple[ConversationMessage, ...]

    @property
    def id(self) -> str:
        return f"{self.kind}:{self.problem.id}"

    @property
    def stem(self) -> str:
        options = "\n".join(f"{o.key.upper()}. {o.text}" for o in self.problem.options)
        return self.problem.stem + ("\n" + options if options else "")

    @property
    def question(self) -> str:
        body = "\n".join(str(b.get("markdown", "")) for b in self.step.ask)
        choices = "\n".join(f"{c.key.upper()}. {c.text}" for c in self.step.awaiting.choices)
        return body + ("\n" + choices if choices else "")

    @property
    def objective(self) -> str:
        return (
            "独立完成当前同类题，验证迁移理解" if self.kind == "variant" else "完成当前原题中的提问"
        )
