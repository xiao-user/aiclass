# AIClass

- 大屏端：`cd apps/board && npm run check`；涉及原生窗口、截屏或触控的改动，区分自动化与实机结果。
- 学生端：`cd apps/pad && make check`；模型与文案变更后运行 `make gen` / `make l10n`。
- 网关：`cd services/ai-gateway && make check`；密钥放本地 `.env`，测试使用模拟模型。
- 规则写成检查，不写进文档：`apps/board/test/static-rules.test.ts`、`apps/board/eslint.config.mjs`、`apps/pad/test/project_rules_test.dart`、`services/ai-gateway/tests/test_project_rules.py`。
