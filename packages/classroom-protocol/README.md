# 课堂协议 classroom/1

大屏端中枢和学生端之间的课堂事件协议。规则（序号、确认、幂等、状态机、和学情的对接）在 [docs/classroom/F-protocol.md](../../docs/classroom/F-protocol.md)；这个包放机器可读的定义、两种语言的模型和契约样例。

| 目录 | 内容 |
|---|---|
| `spec/classroom-v1.asyncapi.yaml` | **唯一来源**：AsyncAPI 3.0，载荷是 JSON Schema（draft-07） |
| `contract/contract-samples.json` | 契约样例：场景（帧序列 + 期望结果）、反例、判分对齐用例。两端的测试都读它 |
| `ts/` | `@aiclass/classroom-protocol`：生成的 TypeScript 类型和 JSON Schema（大屏端用）；生成器 `ts/scripts/generate.ts` |
| `dart/` | `classroom_protocol`：生成的 Dart 模型（学生端用，阶段 3 由 `apps/pad` 按路径依赖引入） |

## 改协议

1. 先改 F-protocol.md 里的规则，再改 `spec/classroom-v1.asyncapi.yaml`，不兼容的改动要升 `info.version`
2. 在 `ts/` 下运行 `npm run gen`，重新生成 `ts/src/generated/` 和 `dart/lib/src/generated/`（生成的文件要提交，不要手改）
3. 改了帧的形状，就同步改契约样例，两边的测试都要过：

```bash
cd packages/classroom-protocol/ts && npm ci && npm run check
```

```bash
cd packages/classroom-protocol/dart && dart pub get && dart analyze --fatal-infos && dart test
```

CI 里是根目录的 `make ci-protocol`。`npm run check` 里的 `gen:check` 会重新生成一遍，和仓库里的文件比较，不一致就失败。

## 生成器认什么

只认 schema 的一个子集，遇到别的写法直接报错，免得两种语言各自猜出不一样的模型：

- **对象**：`type: object` + `properties`，必须写 `additionalProperties: false`；对象级的 `oneOf` 只能是"这几个可选字段恰好带一个"
- **枚举**：字符串枚举，值用 snake_case
- **字符串别名**：`type: string`（如 `LessonId`），两种语言里都是字符串
- **联合**：`oneOf` 一组 `$ref`，每个变体有同一个常量字段（区分字段，如 `kind`、`op`）
- **帧**：`allOf: [信封, {type 常量, body}]`；信封的三种（学生端 / 中枢事件 / 中枢回复）写死在生成器里
- 对象和枚举都要在 `components.schemas` 里起名字，不写内联的；字段可以是可选，或者必有但可为 `null`，不能既可选又可为 `null`

## 两端怎么用

- **大屏端（TypeScript）**：类型只管编译期。收到的每一帧用 `classroomSchema` 交给 Ajv 全量校验（`allErrors` 并校验格式）。`additionalProperties: false` 保证揭晓前的题目里没有答案字段，契约测试和中枢发出前的自检都靠它。收到学生端多出来的字段怎么办（F 第 9 节要求忽略，建议剥掉再处理），阶段 2 写中枢时定
- **学生端（Dart）**：`HubFrame.fromJson` 按 `type` 分派，不认识的 `type` 返回 `null`；必有字段、类型、枚举、常量不对时抛 `FormatException`；不认识的字段忽略。格式约束（正则、长度）不在学生端查，由中枢保证
