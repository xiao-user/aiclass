# Synthetic multi-turn tutoring

All questions, student messages, reference solutions and `figures/self-triangle.png`
are authored for this project. They contain no student records or external question-bank data.

```bash
make eval-tutor ARGS="--concurrency 2 --out /tmp/aiclass-tutor-report"
make eval-tutor ARGS="--ids equation --warm --out /tmp/aiclass-tutor-warm"
```

The command calls the configured model provider and consumes API quota. Pytest uses
`ScriptedModel` and does not call external models. Runtime content, bank, images,
checkpoints and usage logs live in a fresh temporary directory; no running gateway
or device is modified. Explicit `--out` creates `tutor.json` and `tutor.md` there.
Without it, reports stay in that isolated temporary directory.

Inputs are fixed in `scenarios.jsonl`. The evaluator never reads expected engine
answers to manufacture successful student inputs. After a wrong final response it
explicitly requests original-answer verification again, because the teaching Agent
may legitimately switch to a diagnostic micro-question.

Automatic checks cover original completion, wrong/partial final responses, valid
complete responses, event replay and restart without models. Fallbacks are reported
as failures of the model run. Repeated questions and heuristic leakage candidates
need human review. PASS does not mean a measured teaching success rate. First-content
timing excludes status messages; `--warm` reports preparation time separately.

When the teacher asks for a full process, the driver uses `final_explanation` authored
in advance. When visible options represent a numeric answer, only a unique visible
mathematical match can be selected. Neither path reads the hidden correct key.
