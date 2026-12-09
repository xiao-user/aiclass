# F. 课堂事件协议草案（classroom/1）

- 机器可读的定义：[classroom-v1.asyncapi.yaml](../../packages/classroom-protocol/spec/classroom-v1.asyncapi.yaml)（AsyncAPI 3.0，载荷是 JSON Schema，版本 `0.3.0-draft`，帧里的协议大版本 `v: 1`）。2026-11-12 起放在协议包 `packages/classroom-protocol` 里，TypeScript 类型和 Dart 模型都由它生成（见协议包的 README）
- 契约样例：[contract-samples.json](../../packages/classroom-protocol/contract/contract-samples.json)（12 个场景 51 帧、12 个反例、21 条判分对齐用例）
- **0.2.0-draft 的改动**（阶段 1，为了两种语言能生成同样的模型）：作答和答案键改成按 `kind` 区分的联合（单选 `option`、多选 `options`、判断 `value`、数值和式子 `text`、手写 `ink`；答案键另有 `none`）；绑定状态改成 `existing` / `created`；`seat` 和 `bindingProof` 恰好带一个；内联的枚举和对象都起了名字，`Key`、`Result`、`Focus`、`Timer` 改名 `AnswerKey`、`StudentResult`、`FocusSetting`、`LessonTimer`（避开 Flutter 和 Dart 自带的类名）；配图说明不再允许 `null`
- **0.3.0-draft 的改动**（2026-11-12，本期扩到画布和抢答）：新增抢答三帧 `buzz.opened` / `buzz.press` / `buzz.closed`；随堂练是一组题同时开，`item.opened` 带 `setId`、`position`，快照的 `openItem` 改成数组 `openItems`；`ItemKind.ink` 改名 `subjective`（主观题，手写 `ink` 或拍照 `photo` 提交，只展示不判分）；`join.accepted` 带 `httpToken`，取配图、传照片走中枢的 HTTPS 接口（第 2 节）
- 证据编号见 [A-sources.md](A-sources.md)；架构取舍见 [E](E-adr.md) 的 ADR-1、5
- 两端语言不同：大屏端（中枢）是 Electron + TypeScript（ADR-8），学生端是 Flutter / Dart。**这份 schema 是唯一来源**，两边的类型都由它生成，再用同一份契约样例测试

## 1. 原则

- **中枢是唯一权威**：会话状态、事件日志、判分都在大屏端的中枢里；学生端和（M2 的）云端中转都不做权威（ADR-1）
- **一套帧走两条路**：局域网直连和云端中转的帧完全相同
- **收卷前没有答案**：发给学生的题目对象不许有任何答案字段，schema 用 `additionalProperties: false` 强制，契约测试里有反例（第 8 节）
- **名字不上网**：网络上只有本节的匿名代号 `studentRef`，名字只在大屏上由名册换算（ADR-7）
- 命名沿用 `ai-protocol.md`：字段 camelCase、枚举 snake_case（R2 §1）

## 2. 连接和加入

**二维码**内容（`aiclass-room://join?…`）：大屏的所有本机地址和端口、`lessonId`、本节口令 `joinToken`（≥ 128 位随机数）、证书 SHA-256 指纹。学生端依次尝试地址，用 `wss` 连接，只认这个指纹（ADR-5）。

独立云中枢使用 `aiclass-room://join?v=2&o=<HTTPS origin>&l=<lessonId>&t=<joinToken>`。平板通过系统可信证书连接同一 origin 下的 `/classroom/v1`，设备绑定按 origin 隔离。已有 v1 入班链接沿用证书指纹校验。两种入班链接使用同一套课堂帧。

```
学生端                                   中枢
  │ join.request（座号 seat 或 bindingProof）│
  │ ───────────────────────────────────────▶ │
  │          join.pending（等老师确认座号）    │  ← 只在第一次绑定时
  │ ◀─────────────────────────────────────── │
  │   join.accepted（studentRef + 快照）       │  ← 第一次绑定时额外带 bindingKey，只此一次
  │ ◀─────────────────────────────────────── │
  │        之后：状态事件（rev 1, 2, 3…）       │
```

- **第一次**：学生输入座号，老师在私密区确认，中枢回 `bindingKey`；学生端存进钥匙串。名册不下发给学生端
- **以后**：学生端发 `bindingProof = HMAC-SHA256(bindingKey, lessonId)`，自动加入
- **每次（重新）连接都会拿到完整快照**：学生端按快照对账，不依赖"补发漏掉的事件"也能恢复（第 4 节）
- **同一个端口的 HTTPS 接口**（同样只认证书指纹，带 `Authorization: Bearer <httpToken>`）：`GET /files/<sha256>.<png|jpg|webp>` 取配图和画布截图；`POST /upload` 传主观题照片（JPEG ≤ 2 MB，中枢按内容的 SHA-256 存，回 `/files/…` 地址，学生再用 `answer.submit` 提交这个地址）。`httpToken` 跟着连接走，断线重连换新的

## 3. 帧格式

| 字段 | 必有 | 说明 |
|---|---|---|
| `v` | 是 | 协议大版本，现在是 1 |
| `type` | 是 | 事件类型，如 `item.opened` |
| `id` | 是 | 帧 ID（ULID）；收到重复的 ID 直接丢弃 |
| `lessonId` | 是 | 本节课 |
| `rev` | 中枢的状态事件 | **发给这个学生的事件流序号**，本节内从 1 起连续递增；每个学生一条流，点名、"老师在看"这类只发给一个人的事件不会让别人看到序号跳号 |
| `seq` | 学生端发的帧 | 学生端的帧序号，本节内从 1 起连续递增，重连不清零 |
| `ack` | 否 | 已连续收到的对方最大序号（学生端填 `rev`，中枢填 `seq`） |
| `sentAt` | 是 | 发送方本机时间，只做诊断，**不参与任何判定**（设备时间不可信） |
| `body` | 是 | 各事件的内容 |

直接回复（`join.*`、`answer.ack`、`snapshot`、`error`）不带 `rev`。

## 4. 可靠性：序号、确认、幂等、续传

| 情况 | 规则 |
|---|---|
| 中枢发事件 | **先写进本地日志再发出**；每个学生的流按 `rev` 连续编号 |
| 学生端收事件 | 只接受 `rev = 上一个 + 1`；发现跳号就发 `resume { lastRev }`，中枢回 `snapshot` |
| 学生端发帧 | 每帧带 `seq`；没收到 `ack` 的帧留在本机发件箱，重连后原样重发（`id`、`seq` 都不变） |
| 中枢收到重复帧 | 同一个 `id` 或已处理过的 `seq`：不改状态，只重发上次的回复 |
| 作答幂等 | `submissionId` 由学生端在点提交时生成，重发不变；中枢按 `(lessonId, itemId, studentRef)` 只保留一份有效作答：`allowChange = true` 时收卷前以最后一份为准，否则以第一份为准、后来的回 `rejected_locked`；同一个 `submissionId` 再来回 `duplicate` |
| 重连 | 重新 `join.request`，`join.accepted` 里带快照；快照里有已揭晓题目的"你的结果"，学生端按快照补做揭晓的效果——**记录 ID 固定**，重复写入只算一次（第 6 节） |
| 收卷后才到的离线作答 | 揭晓前到：接受，`lateAfterClose: true`，老师决定算不算（不算就在揭晓里给 `correct: null`）；揭晓后到：一律 `rejected_closed`（答案已经发给全班） |
| 心跳 | 局域网每 2 秒一次 ping，6 秒没有任何数据判定断开，立即重连（D 的断线重连目标 3 秒） |
| 计时 | 倒计时只发"剩余毫秒"，学生端按本机单调时钟往下数，不用设备的钟表时间 |

## 5. 事件一览

| type | 方向 | 里程碑 | 说明 |
|---|---|---|---|
| `join.request` | 学生 → 中枢 | M1 | 加入；带座号或 `bindingProof`、设备能做到的专注方式、支持的协议版本 |
| `join.pending` / `join.accepted` / `join.rejected` | 中枢 → 学生 | M1 | 加入的结果；`accepted` 带快照 |
| `resume` / `snapshot` | 双向 | M1 | 跳号时要快照 |
| `focus.set` | 中枢 → 学生 | M1 | `locked`（请看大屏）/ `answering`（只能答当前题）/ `free` |
| `item.opened` | 中枢 → 学生 | M1 | 发题（`ItemPublic`，不含答案）、能否改答案、倒计时；随堂练时一组题各发一帧，带 `setId`、`position`（M2） |
| `item.shown` | 学生 → 中枢 | M1 | 题目已显示（北极星的 t2，C 第 4 节） |
| `answer.submit` / `answer.ack` | 双向 | M1 | 提交和确认 |
| `item.closed` | 中枢 → 学生 | M1 | 收卷 |
| `item.revealed` | 中枢 → 学生 | M1 | 揭晓：答案键、键的核验状态、**只含这个学生自己的结果**、证据类型 |
| `item.corrected` / `item.voided` | 中枢 → 学生 | M1 | 揭晓后改判 / 作废；作废的题学生端不再保留结果，错题本里那条删掉（已计入的掌握度不回滚） |
| `timer.set` | 中枢 → 学生 | M1 | 倒计时 |
| `pick.you` | 中枢 → 学生 | M1 | 随机点名点到你 |
| `signal.set` | 学生 → 中枢 | M1 / M2 | 举手（M1）、我卡住了（M2） |
| `presence.update` | 学生 → 中枢 | M1 | 前台 / 后台 / 离开课堂页面 / 熄屏 |
| `lesson.ended` | 中枢 → 学生 | M1 | 下课 |
| `view.started` / `view.stopped` | 中枢 → 学生 | M2 | 老师开始 / 停止看你的作答；学生端据此显示提示 |
| `view.frame` | 学生 → 中枢 | M2 | 被看期间上报当前题、草稿和矢量笔迹（不是截图，ADR-3） |
| `share.started` / `share.stopped` | 中枢 → 学生 | M2 | 你的作答正在大屏上展示（是否匿名） |
| `practice.suggested` | 中枢 → 学生 | M2 | 推荐课后练某个知识点 |
| `scene.changed` / `ink.ops` | 中枢 → 学生 | M3 | 投屏：换页、画布笔迹（笔迹格式同 `native_ink`，R9）。本期只发 `kind = image`（画布截图；`width` / `height` 是图片像素，学生端只用来定比例）和 `kind = blank`（停止投屏）；`ink.ops` 还没用 |
| `buzz.opened` | 中枢 → 学生 | 本期 | 开始抢答：`armInMs` 后亮起「抢」按钮；`eligible = false` 表示这次不参加 |
| `buzz.press` | 学生 → 中枢 | 本期 | 按下抢答；中枢按收到的先后判，亮起前收到的无效 |
| `buzz.closed` | 中枢 → 学生 | 本期 | 这个学生自己的结果：`won` / `lost` / `none`（没人抢）/ `cancelled`；不发名次 |
| `error` | 中枢 → 学生 | M1 | 协议错误 |

未知的 `type` 和字段：学生端忽略，不崩溃（同讲题协议对未知内容块的处理，R3 §7）。

## 6. 状态机和不变量

**题目（中枢）**：`opened → closed → revealed →（corrected）*`；任何状态都可以 `voided`。

**抢答（中枢）**：`armed（等 armInMs）→ open → closed（won / none / cancelled）`；老师随时可以取消。

**题目（学生端）**：`未显示 → 已显示 → 作答中 → 已提交（等确认）→ 已确认 → 已收卷 → 已揭晓`。

**不变量**（性质测试逐条验证，H 第 2.2 节）：

| # | 不变量 |
|---|---|
| I1 | `item.revealed` 只能出现在同一题的 `item.closed` 之后（反例见契约样例 `reveal_before_close_is_protocol_error`） |
| I2 | 揭晓之前，任何发给学生的帧里都没有这道题的答案字段 |
| I3 | 每个 `(lessonId, itemId, studentRef)` 最多一份有效作答 |
| I4 | 每个学生的 `rev` 从 1 起连续；"快照（rev = n）+ 事件 n+1…m" 与"快照（rev = m）"等价 |
| I5 | 重复帧、重复 `submissionId` 不改变状态 |
| I6 | `lesson.ended` 之后没有新的状态事件 |
| I7 | 学生端对同一题的学情记录最多写一次（记录 ID 固定） |
| I8 | 每次抢答最多一个 `won`；亮起时刻之前中枢收到的 `buzz.press` 不算 |
| I9 | 有题开着时不开抢答，抢答进行中不发题 |

## 7. 接入现有接口和学情

### 7.1 课前取题（大屏端联网时，已有接口）

| 步骤 | 接口（R2 §4.11） |
|---|---|
| 选知识点 | `GET /v1/practice/kps` |
| 翻题 | `GET /v1/practice/problems?kp=…&type=…&difficulty=…` |
| 取完整题目（不含答案） | `POST /v1/practice/problems`（每次 ≤ 20 道） |

中枢把题目和配图缓存在本机，上课时配图从中枢本机地址 `/files/<sha256>.png` 下发（`ProblemPublic.figures[].url`），学生端不需要外网。

### 7.2 老师取答案键（2026-11-12 批准并实现，见 ai-protocol.md 4.14）

```
POST /v1/classroom/keys            （只接受大屏端的设备令牌；学生令牌返回 403）
{ "ids": ["cmm-718", "cmm-2301"] }
→ { "keys": [ { "problemId": "cmm-718", "kind": "choice", "option": "b", "answerLabel": "B. $4$",
                "solution": "…（可能没有）", "answerStatus": "corroborated" } ] }
```

- `answerStatus`：`corroborated`（题库解析印证）/ `verified`（网关独立核验）/ `reference`（两者都没有，要老师确认，R11）
- 网关要给令牌加"大屏"角色（现在每个令牌只有标签，R13）；每次取用记日志
- 这是对 `ai-protocol.md` 的改动：先改那份文档，再改网关（R1）
- **实现（2026-11-12）**：大屏令牌写在网关的 `AUTH_BOARD_TOKENS`；`answerStatus` 先只给 `corroborated`（数据集的解析写了同样的结论）和 `reference`，`verified` 以后接上运行时核验。大屏端在开课页「题库」里填网关地址和大屏令牌（令牌加密存在本机），出题时「从题库选」：按知识点翻选择题、填空题，勾几道，主进程取题、答案键和配图（配图存进中枢），`reference` 的答案标"没核验"，老师勾"核对过"才算客观证据，否则只记活动

### 7.3 式子题判分

联网时，中枢把同一道题里写法相同的作答合并后，调用已有的 `POST /v1/practice/check`（SymPy 判等价，R7）。断网时不自动判，老师看汇总后确认或作废（D 第 6 节）。

### 7.4 揭晓时写进学生端的学情（复用 `LearningService.record`）

学生端收到 `item.revealed`（或快照里的已揭晓题目）后：

```dart
PracticeRecord(
  id: 'classroom:<lessonId>:<itemId>',        // 固定：重复写入只算一次（R4）
  problemId: item.problem.id,                 // 题库题是 'cmm-…'；截屏题、现场题是 'cls:<lessonId>:<itemId>'
  kpIds: item.kp,                             // 空数组 → LearningService 只记活动（R4）
  outcome: correct == true ? independent      // 测验期间没有提示和 AI，所以只有独立答对或答错
         : correct == false ? wrong
         : skipped,                           // 没交、或老师不算：不是证据
  difficulty: item.difficulty,
  type: choice | fill | solve,                // multi_choice / true_false → choice；number / expression → fill
  source: PracticeSource.classroom,           // 新增枚举值（R5），协议改动
  at: 学生点提交的本机时间,
  setId: lessonId,
  evidenceKind: evidence == objective ? objective : activityOnly,
  durationMs: elapsedMs,
  hintLevel: 0,
)
```

- **24 小时规则**照旧：这道题 24 小时内已经有过证据（比如前一天作业刚做过），这次只记活动（R4）
- **错题本**：`correct == false` 时加进错题本，来源记"课堂"；同一道题已在本子里就不重复加（和练习一致，R6）。练习现在是在自己的控制器里加错题，课堂要用错题本的公开出口（`features/mistakes/mistakes.dart`）新增一个入口，遵守分层（R1 规则 1）
- **判断题**：猜对的概率是 50%，按选择题的猜测因子记会高估（R15 的选择题常数是按常见选择题定的）。建议 M1 判断题一律 `activityOnly`，待定
- **改判、作废**：`item.corrected` 只改错题本条目和本节结果，**不重写学情**（记录 ID 相同会被忽略，R4）；要真正撤销证据需要给 `LearningService` 加撤销接口，先不做（D 第 6 节、H）
- **AI 订正**：揭晓后学生端可以点「AI 带我订正」，走讲题已有的练习入口：`initialAttempt` 带上课堂作答、`reportedCorrect: false`（R2「自适应带练上下文」）

### 7.5 课后练（M2）

`practice.suggested { kp }` → 学生端调已有的 `startKpPractice`（R1 规则 12），受家长设的每天练习上限约束；只是建议，不算作业（L7）。

## 8. 本地判分要和网关对齐

断网时中枢自己判选择题和数值题。契约样例里的 `judgeCases` 是 **2026-11-11 用网关 `judge.py` 实际跑出来的** 21 条结果（选项大小写、分数、百分号、度、全角数字、科学计数、`x=5`、根号、式子等价）。

**发现**：平板现在的模拟判分（`mock_practice_repository.dart` 的 `_parseNumber`，R8）只认整数、小数、`a/b`，21 条里有 **9 条和网关不一致**（`50%`、全角 `１２`、`60°`、`60度`、`2.5×10^4`、`x=5`、`4√6`，以及两条式子）。所以课堂的本地判分**不能照搬模拟判分**：要以网关的 `judge.py` 为准，参照讲题里已经和网关对齐的 `parseStudentNumber`（Dart，`features/tutor/data/mock/answer_matcher.dart`，CLAUDE.md 要求它和网关同步），在大屏端的 TypeScript 中枢里重写一份；式子题标为"只能联网判"。学生端不判分，只接收揭晓结果。

这样判分规则有三份实现：网关（Python）、学生端讲题（Dart）、大屏端（TypeScript）。由同一份用例约束：正式的对齐文件改由网关脚本生成，像 `mastery_contract.json` 一样各端测试一起读（R15），改一边、其他两边的测试一起红。

## 9. 版本和兼容

- 加可选字段、加新事件类型：不升大版本；收到不认识的忽略
- 不兼容的改动：`v` 升到 2；`join.request.protocols` 列出学生端支持的版本，中枢选一个，都不支持就 `join.rejected { reason: version_unsupported }`
- 课堂模式的学生端在上课时段不自动更新（D 第 3 节），所以同一节课里两端版本不会变

## 10. 契约测试怎么用

| 测试 | 读什么 | 证明什么 |
|---|---|---|
| schema 校验 | 每个场景的每一帧、每个反例 | 帧格式两端一致；11 个反例中枢的 schema 校验全部拒绝（含 `item.opened` 里塞答案字段的 4 个）；学生端结构不对的拒绝，不认识的多余字段丢掉（第 5、9 节） |
| 状态机回放 | 场景的帧序列 + `expect` | 中枢、学生端对同一序列得到同样的状态；反例被识别 |
| 判分对齐 | `judgeCases` | 中枢（TypeScript）的本地判分和网关 `judge.py` 结果相同 |
| 性质测试 | 随机生成的帧序列（乱序、重复、断线、重连） | 第 6 节的 I1～I7 |
| 类型生成 | AsyncAPI 定义 | 生成的 TypeScript 类型和 Dart 模型与定义一致；CI 重新生成后没有差异（同仓库里"生成的代码要提交"的规则，R1）。学生端另有差分测试：逐个删掉样例帧里每一层的字段，解析结果要和 schema 的必有 / 可选一致 |

前两行和最后一行已接进 CI（`make ci-protocol`，2026-11-12）；状态机回放、判分对齐和性质测试在阶段 2 随中枢一起写。判分用例现在是样例文件里的一份快照，网关生成脚本批准后改由脚本重新生成。

## 11. 要你批准的现有协议改动（2026-11-12 已批准）

前四项都已经做了：`PracticeSource.classroom` 和错题本的课堂来源在学生端；`POST /v1/classroom/keys` 和大屏令牌在网关（ai-protocol.md 4.14）；判分用例由网关生成（`uv run python -m aigateway.practice.classroom_contract`，网关测试检查和 `judge` 一致，大屏端测试读同一份用例；学生端的模拟判分和网关不一致的 9 条还没改）。第五项属于 M2 的课堂服务，还没做。

| 改动 | 涉及 | 何时 |
|---|---|---|
| `PracticeSource` 加 `classroom` | 学生端学情（R5） | M1 |
| 错题本公开出口加"课堂"入口和来源字段 | `features/mistakes/mistakes.dart` | M1 |
| `POST /v1/classroom/keys` + 令牌的"大屏"角色 | `ai-protocol.md`、网关 | M1 |
| 网关加一个生成判分用例的脚本（同 `mastery_contract.json`），大屏端和学生端讲题的测试都读 | 网关测试、讲题测试 | M1 |
| 课堂服务的名册、报告同步接口 | 新服务 | M2 |

## 12. 云端发现（2026-11-13）

网关 /v1/classroom/discovery/presence 接收学生档案与设备安装 ID，响应座号和同网络同班的课堂链接；/classes 只给大屏角色，返回学校/年级/班级和在线成员；/rooms 只给大屏角色，发布/续期本节链接，active=false 撤销。网络由服务器与 TRUST_PROXY 配置识别，不接受客户端传 IP。所有接口沿用令牌和限流，90 秒过期。学生档案现含 schoolName；开启自动加入前明确选择。姓名因自动建班需要经认证 HTTPS 上传，覆盖此前“名字不上网”的约定；课堂事件仍只用匿名代号，发现数据库仅保留短期在线信息。自动准入仅匹配已选择班级的安装 ID 与座号，缺失成员保留人工确认。课堂事件 classroom/1 不变。

2026-11-14：scene.changed 的 image 场景用于主进程连续整屏截图，原 canvas 导出来源改为工具条所在显示器；图片帧结构、学生端跟随显示与停止后的 blank 场景不变。课堂结束或切换后旧采集帧不得下发。本期仍为约 1 fps 图片更新，不含音频。

## 2026-11-15 通用备课整组发送

备课文件夹可混合题库、截图、现场题，一次发布整组最多 100 题。SnapshotBody.openItems 上限与 ItemOpenedBody.position 最大值同步从 8 调整为 100，单题结构、答案保密与逐题提交不变。大屏中枢不得截断文件夹；学生端按已有题目列表顺序作答，快照/重连须完整恢复超过 8 题的一组。
