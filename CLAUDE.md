# AIClass 开发入口

- [项目启动和常用命令](README.md)
- [大屏端架构与课堂流程](docs/classroom/README.md)、[大屏端设计](DESIGN.md)
- [学生端架构](docs/tech/architecture.md)、[AI 接口协议](docs/tech/ai-protocol.md)

大屏端运行 `npm run check`。Electron 窗口与 IPC 复用现有安全入口，课堂协议从 AsyncAPI 生成 TypeScript 和 Dart 类型。涉及原生窗口、截屏或触控的改动，区分自动化与实机结果。

学生端运行 `make check`，模型和本地化源码变更后运行 `make gen` 或 `make l10n`。界面优先复用设计系统，文案走本地化。远程与模拟服务使用同一接口。

网关运行 `make check`。模型密钥放本地 `.env`，测试使用模拟模型。学习数据与课堂答案的可见范围以对应协议为准。

用命名和代码结构说明意图。注释留给许可、构建指令和无法从代码看出的兼容或故障恢复约定。

规则写成检查，不写进文档：学生端 `apps/pad/test/design_system/design_rules_test.dart` 和 `apps/pad/test/project_rules_test.dart`，大屏端 `apps/board/test/static-rules.test.ts` 和 `apps/board/eslint.config.mjs`，网关 `services/ai-gateway/pyproject.toml` 的 ruff 和 `services/ai-gateway/tests/test_project_rules.py`。被纠正过的写法补一条检查，带一个会报错的反例。
