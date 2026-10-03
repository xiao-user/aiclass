# 评测题

`*.jsonl`，和题库同一种格式（`BankRecord`），但这些题**不在运行时题库里**，专门用来量化模型的正确率。
由题库导入工具按 id 哈希固定留出约 5%：

```bash
uv run python -m aigateway.bank.importers.cmm_math train_data.jsonl test_data.jsonl
```

跑评测：`make eval ARGS="--suite solve plan --limit 60"`，说明见 [docs/tech/ai-evals.md](../../../../docs/tech/ai-evals.md)。
