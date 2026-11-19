# 板书讲解：技术设计

> **2026-11-10：三区布局 + 设备端语音 + 题目协同标注。** 新动作 `mark`（题目上的一段原话，网关 `tutor/quotes.py` 核对只出现一次并换成原样写法）；指令改成讲条件时标原话、不再抄 `given` 卡；客户端整句字幕按讲到的位置变色、用系统语音合成念（iOS AVSpeechSynthesizer / 安卓 TextToSpeech，App 内的原生通道 `aiclass/speech`，不加第三方包），语音进度当时钟。产品见 [explain.md](../product/features/explain.md)「页面」「字幕」「语音讲解」「题目协同标注」。
>
> **2026-11-04：题目旁直接看板书，一对一完成不再是前置条件。** 复用现有 TutorAgent、PlanService 和 harness：新题用 `POST /v1/tutor/sessions` 的 `mode=explain` 直接运行板书命令，不发一对一开场；已有会话用 `show_explanation`。新题观看不创建本地一对一历史或学习结果；未完成会话的板书暴露进入已有 HelpHistory。产品见 [features/explain.md](../product/features/explain.md)，协议见 [ai-protocol.md](ai-protocol.md) 4.13。

## 1. 和带练、答疑的差别决定了什么

| | 带练 | 答疑 | 板书讲解 |
|---|---|---|---|
| 谁在做 | 学生（AI 引导） | 学生（AI 追问） | AI 演示，学生看 |
| 答案 | 作答前不下发 | 学生带来的题的结果不下发 | **学生在题目旁主动查看完整解答** |
| 模型要做的事 | 判断下一步 | 判断下一步 | **把已有的解法改写成板书，不重新解题** |
| 正确性的依据 | 备课：两次求解 + SymPy + 题库答案 | 生成规则 + 评测 | 备课核验过的解法和答案；**程序再核对板书里的数字和结论** |
| 输出 | 一轮回复（几个块） | 一轮回复 | 一串 `beat` 块（≤ 24），网关写完一拍发一拍 |

由此：

- **模型不重新解题**：输入里已经有每个检查点的完整解答、最终答案、核验值，指令要求“照着它讲”。这既省掉了“答案对不上”的大头风险（同类题讲解的毛病就出在模型边写边算），也让输出短（一块板约 1,500～2,200 个输出 token）。
- **主动查看完整解答**允许展示答案；程序仍核对板书的计算与结论。提前看到的解法按完整帮助记录，不能再算独立完成。
- **没有作答**：不判对、不记新证据、不自动完成或推进题目。已完成的讲题结果保持不变；未完成会话实际交付的 `beat` 通过 Reply/HelpHistory 记为 L4 帮助，并沿用中断后保留暴露事实的执行保障。

## 2. 文件

```
protocol/blocks.py     + BoardAct、BeatBlock（beat 块）
protocol/base.py       + TutorCommand.show_explanation
tutor/board.py         板的状态机（纯函数，不碰模型）：卡片 / 行 / 动作的校验，一拍能不能收，
                       公式行和话里的数字核对，结论核对
tutor/quotes.py        题目原话的查找（纯函数）：`mark` 的原话在题干 / 选项里找，只认一处，换成原样写法
tutor/explain.py       技能 explain.script（输入、输出、指令）、讲解的运行（边读边收）、降级的拍
tutor/solution_check.py + 两个小函数（有没有自我纠正、结论是不是和核验值冲突），同类题检查共用
tutor/agent.py         _turn 里分发 show_explanation → _explain；检查点存拍
```

依赖方向不变：`tutor/explain.py → tutor/board.py → solution_check / harness`；`harness` 不认识板书。

## 3. 接到运行时

- 技能 `explain.script`（`light` 档，`stream_object` + `stream_items=("beats",)`，不带工具）进 `TUTOR_AGENT` 的技能白名单。Agent 的版本号**不升**：白名单只管运行时，检查点的格式向后兼容（新字段有默认值）。
- 一次讲解是一次模型调用（不重写、不修复）：输出不合格就按第 6 节降级，学生正在等，重写一遍的代价比降级大（同 `stream_object` 的约定）。
- 预算 / 期限：占用任务已有的预算；预算用尽或超期就走降级。第一拍最多等 `EXPLAIN_FIRST_BEAT_S = 25` 秒，两拍之间最多 `EXPLAIN_STALL_S = 15` 秒，整次最多 90 秒。

## 4. 一次运行

```
show_explanation
  ├─ 备课后仍没有解法          → 一个 feedback 块，结束
  ├─ 检查点里已有拍             → 逐拍重放（不调模型）
  └─ 第一次
       turn_started → status("正在备课板书…")
       技能 explain.script：模型一拍写完 → ItemDone → BeatDraft 校验
            → Board.admit()（第 5 节）→ 通过的拍：block_completed(beat)，记进检查点
       模型写完 / 中途断了 / 超时
            → 结论保证（第 5.4 条）→ turn_completed（沿用当前阶段与等待状态，不带 outcome）
```

- **给模型的材料**（`ExplainInput`，全部来自备课的 `TutorScript`，不看对话）：题干和选项、带图的题的图中事实、每个检查点的“问题 + 完整解答”（第 4 级提示）、最终核对的完整过程、最终答案和核验值、方法要点、这个学生在这道题上暴露过的误解（账本里答错命中的那几条，最多 2 条）。
- **输出**（字段顺序就是模型写的顺序）：先 `goal`（讲解目的，一句话：这块板要学生带走的那个关键想法；2026-11-15 加，见[产品概览](../product/01-overview.md)「AI 出题和讲解的原则」。只是让模型先想清楚再写，不下发、不进检查点，可以为空；多写一句，第一拍约晚 1 秒），再 `beats[]`，每一项 `{say, acts[]}`；动作的写法同协议 4.13。
- **指令的要点**（写在技能里，不在业务代码里直接调模型）：
  0. **先定讲解的目的**写进 `goal`，每一拍都为它服务、无关的不讲，method 卡写的就是这个想法；讲每一步说清为什么这样做（依据哪个概念、性质或题目里的哪个条件），可以自问自答，问了马上在同一拍里答、`say` 不以问号结尾（末尾悬着问句的拍会被程序丢掉，2026-11-19 真实板里出现过问句被丢、下一拍接不上）。
  1. 你在黑板前一边讲一边写。**照给你的解法讲，不要另找方法，不要在讲解里重新算；每个数都出自给你的材料**。
  2. 版面：题目就在板的左边，**讲到条件、数字、问句时用 `mark` 在题目上标原话**（照抄，能在题目里唯一找到，短的数字带上前后的字；选项里的加 `option`），不再把已知抄成 `given` 卡（要把条件翻译成式子时才写）；有方法名 / 关键想法就一张 `method` 卡；每个主要步骤一张 `step` 卡（2～5 行）；最后一张 `result` 卡写结论。
  2′. `say` 会被念出来：像说话一样写，公式短一点。
  3. 话和板同步：说到哪一行，那一拍里就写它 / 亮它，`at` 写成话里对应的那个字的位置；一拍只讲一件事，`say` 50 个字以内。
  4. 不改口：讲解里不出现“不对”“重新算”“等等”“请以……为准”；不向学生提问（这里不是练习）。
  5. 学生暴露过的误解：用**一拍**点出常见的错法，不批评，不说“你刚才错了”。
  6. 最后一拍是结论，数字和选项字母必须就是给你的最终答案。
  7. 一块板 8～20 拍。
- **降级的拍**（`fallback_beats`，不调模型）：每个检查点一张 `step` 卡，把它的完整解答按句拆成拍（每句一拍，写成一行并亮起），最后一张 `result` 卡写最终答案。内容都来自核验过的备课，朴素但不会错。

## 5. 底线（程序）和判断（Agent）

| 程序守 | Agent 判断 |
|---|---|
| **结构**（`Board`）：卡片编号 / 行编号唯一；`highlight` / `underline` / `circle` 只能指向已有的行；`write` 前没有卡就补一张 `step` 卡；上限 24 拍 / 6 卡 / 每卡 12 行 / 每拍 4 个动作 / `say` 90 字 / `content` 120 字。**不合格的动作丢掉，不丢整拍**；`say` 为空、`do` 不认识的拍丢掉 | 怎么拆拍、分几张卡、行怎么排 |
| **数字**：公式行的、话里 `$…$` 公式的**纯数字连等式**（`80\times0.8=64=64`）每一段必须相等（小数按位数容忍四舍五入；含字母、单位、`\approx` 的不判）。**不对就丢整拍** | 讲多细、先后顺序、强调哪里 |
| **结论**：话里或行里的结论句（“所以 / 答案 / 因此 / 故选……”）写的数或选项字母和核验值都对不上 → **丢整拍**。板结束时如果没有一拍带着对得上的结论，**程序补一拍**：话是“所以答案是：{最终答案}。”，`result` 卡一行，圈起来。核验值是空的（文字答案）不判，也不补 | 要不要点出学生的误解、点在哪一拍 |
| **干净**：话和行里没有自我纠正的话（沿用同类题检查的同一条正则）；话的末尾不留悬着的问句（学生在这里不作答；“为什么？因为……”自问自答的不算）；过内容审核（`KeywordModeration`） | 话怎么说 |
| **题目标注**（`quotes.py`）：`mark` 的原话按“去空白、NFKC 全半角统一、去掉 `$` 和 `\%` 的反斜杠、`\times` `\div` `\cdot` `^\circ` `\angle` 等写法与符号等同”在题干和各选项里找；**只有一处**匹配才收（带 `option` 先在那个选项里找，找不到再在全题找；原话前面带“B.”这类选项字母时，不论给没给 `option` 都去掉，按这个字母找——2026-11-19 修过：模型同时写了 `option` 和“A.”时，原来会把找得到的标注丢掉），匹配不能切断一个数或一个字母词（`8` 不能标到 `80` 里），不能落在表格行里，折叠后不超过 40 个字；落在公式里就扩到整个公式；下发的 `quote` 是题目里的原样子串。不合格只丢这个动作。原话不进话的检查（结论、改口、审核），它本来就是题目 | 标哪几处、在哪个字标 |
| **降级**：第一拍之前出问题 → 整块用 `fallback_beats`；之后出问题 → 已发出的照常，后面接程序的结论拍 | — |

**拦不住的**：程序只核对**数字和结论**，不核对符号推导（“移项后 $2x=4$”这一行是不是从上一行推出来的）。依据是模型在照着核验过的解法讲，推导的正确性主要靠这个，不靠事后检查；评测抽检数学错误必须是 0（第 8 节）。要核对符号推导，得把 LaTeX 解析成方程再比，v1 不做。

## 6. 检查点、重放、清除

- 检查点新增 `explanation`：已发出的拍（≤ 24 个 `BeatBlock` 的 JSON）和 `explained`（是否完整讲完）。旧检查点没有这两项，读作空 / False。
- 第一次讲完（`explained = True`）后，再发 `show_explanation` 逐拍重放，每拍间隔 0，不调模型；讲到一半被打断的（客户端取消、网关重启）不存，下次重新生成。
- 被打断的一轮不生效（ai-protocol.md 4.8）：这一轮发出的拍和块编号照旧作废，和别的轮一样。
- “清除学习数据”删任务，拍随之删除。

## 7. 客户端

- **位置**：`features/tutor/`：`domain/explain_board.dart`（板的状态，纯函数）、`domain/explain_playback.dart`（播放的状态机，纯逻辑）、`presentation/explain_controller.dart`、`presentation/explain_page.dart`；通过 `tutor.dart` 公开 `ProblemExplainButton`，各题目模块共用。
- **取拍**：已有会话调用 `TutorRepository.sendInput(CommandInput(showExplanation))`；新题调用 `TutorRepository.explainProblem`（`mode=explain`）。只收 `beat` 块，不经讲题页的控制器，不会进对话或创建本地一对一历史。
- **播放**：`ExplainPlayback` 是一个纯状态机：`(拍序号, 已显示的字数, 状态)`，用 `advance(dt)` 推进；每秒 10 个字乘倍速，一拍说完停 0.4 秒；生成追不上时停在最后一拍，显示“正在想下一步……”。页面用 `Ticker` 驱动它，测试里 `pump` 就能推进。动作在字数到了 `at` 时触发。
- **板**：`ExplainBoard.reduce(beats, 序号, 字数)` 从头做一遍得到当前的板（卡片、行、哪一行亮着、哪些行下划线 / 圈起来）；上一拍、重看都靠它。`BoardCard` / `BoardLine` 放在 `design_system/widgets/`（标注色复用 `AppTone.hint` 的黄，不新增令牌；03-design-system 登记）。公式行用和讲题内容块同一个公式渲染。
- **入口**：`ProblemExplainButton` 使用 `AppButton.secondary`（浅底，设计系统没有描边按钮）「看板书讲解」，放在拍题、练习、错题、复习、一对一和历史的题目旁。`SessionCompleteCard` 不再放入口。路由用 `fullScreen(...)` 挂在根导航器上。
- **模拟服务**：`MockTutorEngine` 收到 `show_explanation` 时，用示例题脚本的步骤拼同样的拍（和网关的 `fallback_beats` 同一种做法），示例题 `demo-discount` 另带一份手写的、有高亮和圈的板书，演示用。页面只有一条代码路径。
- **减少动态效果**：行直接出现，不逐字；动作立即生效。读屏：每一拍的话是一个标签，正在讲的行带“正在讲”。

**实现状态（2026-10-30）**：网关（`protocol/blocks.py` 的 `BeatBlock`、`tutor/board.py`、`tutor/explain.py`、`agent.py` 的 `_explain`）和客户端都做完了。客户端的文件：`domain/explain_board.dart`、`domain/explain_playback.dart`、`presentation/explain_controller.dart`（`NotifierProvider.family`，不销毁：再进来用已收到的拍，位置放在控制器的 `resumeBeat` 上，不进状态）、`presentation/explain_page.dart`（`Ticker` 驱动；板的组件树按“第几拍 × 触发了几个动作”缓存，字幕每个字都在变而板不跟着重建；切走 App 自动暂停；一帧最多推进 100 ms，回来不会一下子跳过好几句）、`design_system/widgets/app_board.dart`（`AppBoardCard` / `AppBoardLine`）和 `MathLine`（`math_text.dart`）；路由 `AppRoutes.explain(sessionId)`；入口由 `ProblemExplainButton` 放在各模块题目旁，结束卡不再放入口。新题通过路由 extra 携带题目，ExplainController 直接请求板书，不创建本地一对一会话；已有会话保留其帮助账本。模拟服务：`MockTutorEngine._onShowExplanation`，脚本里有 `explain`（手写的拍）就照着放（示例题 `demo-discount`），没有就按 `fallback_beats` 的做法拼；网关不读 `explain` 字段。**v1 没做**：「这一行没听懂」、重启 App 后接着看。**一个要留意的点**：`at` 按 Unicode 码点算，客户端用 `runes` 数字数，和网关一致；公式在字幕里没写完时整个先藏起来（`explainCaption`），所以落在公式里面的动作会比字幕“早”一点点触发，不影响看懂。

**2026-11-10 三区 + 语音 + 题目标注（客户端）**

- **布局**：`ExplainPage` 宽窗是 `Row(题目 | 书脊 | 步骤)`，下面是固定的字幕区 `AppLessonDock`（字幕 + 控制）；窄窗 `Column(题目 ≤30% | 步骤 | 字幕区)`。深色跟随系统：去掉 `AppLightScope`，深色时 `AppLessonSheet` 不放桌面图，纸面取 `block`。
- **题目标注**：`ExplainBoard.problemMarks(beats, beat:, chars:)` 只取当前这一拍、字数已到的 `mark`（讲完一句自然消失）。`ProblemView(marks:)` 在题干段落和选项里按原文找到位置，交给设计系统的 `AppMarkedText`：`RichText` 外面包一个渲染对象，在原文对应的字形框下面画马克笔底（`getBoxesForSelection`），新出现的从左往右划 400 ms、消失的淡出 150 ms，只重画不重排；原文碰到公式就整个公式一起亮；减少动态效果直接到位。题目在窄窗看不全时滚到被标的那一段。
- **语音**：`core/platform/speech_engine.dart`（`SpeechEngine` 接口；`ChannelSpeechEngine` 走 `aiclass/speech` 方法通道；`SilentSpeechEngine` 是测试和不支持的平台的默认），`shared/speech/speech_providers.dart` 提供，`bootstrap` 换成真的。iOS 在 `AppDelegate.swift`：`AVSpeechSynthesizer`，选已装的质量最好的 zh-CN 语音，`willSpeakRangeOfSpeechString` 报进度，音频会话 ambient + mixWithOthers（和音效一样遵守静音键、不打断别的 App）。安卓 `SpeechChannel.kt`：`TextToSpeech`，`onRangeStart`（API 26+）报进度，清单里声明 `TTS_SERVICE` 查询（安卓 11 起不声明连不上引擎）；纯逻辑在 `SpeechRules`（有单元测试）。
- **念什么**：`domain/explain_speech.dart`：`SpokenText.of(say)` 把公式换成读法（乘、除以、等于、几分之几、根号、平方、度分、百分之几……），并记下念的文字里每个字对回 `say` 的第几个字（公式里按比例对回）；`resumeFrom(say, chars)` 找这句里最近的逗号 / 句号（暂停后从这里接着念）；`explainVoiceOnEntry(...)` 是进来开不开语音的规则（家长关了不开；安静时段、读屏开着不开；否则看学生记住的选择）。`presentation/explain_narrator.dart`：一次念一拍，把引擎报的进度对回字数交给页面；停、换拍、换语速都先掐掉上一次。
- **时钟**：`ExplainPlayback.advance(dt, beats, narration:)`。静音时照旧每秒 10 个字乘语速。有语音时：引擎报得出进度，字数就等于念到的字（不按时间走，只进不退）；报不出进度，按每秒 5 个字乘语速估算，但停在句末等它念完；一拍念完（`done`）才开始 0.4 秒的停顿，然后进下一拍、页面开始念下一句。暂停后继续时画面不往回退，语音从最近的标点重念，字数等语音追上来再走。
- **字幕**：`AppLessonCaption(spoken:, upcoming:)` 一句话分两段着色；切分点 `explainSpokenSplit(say, chars)`（按码点数，落在公式里就整个公式算讲到）。
- **控制**：上一步 / 下一步按 `card` 分组跳（`ExplainPlayback.previousSection` / `skipSection`），点组标题 / 行跳到开这一组 / 写这一行的那一拍（`ExplainBoard.beatOfCard` / `beatOfLine`），重听这一句是这一拍的开头；语速 0.75 / 1 / 1.25 / 1.5。跳完都接着播。
- **偏好**：`AppPreferences.explainVoice`（默认 true），学生点喇叭时写入；安静时段、读屏开着时手动打开只管这一次，不写。

## 8. 测试和评测

**离线（`ScriptedModel`，`make check`）**：

- `board.py`：卡 / 行 / 动作的各种不合格（重复编号、指向不存在的行、超上限、没有卡就写）只丢那个动作；连等式的核对（对的、错的、含字母的、含单位的、四舍五入的）；结论核对（对、错、选项字母、核验值为空）；自我纠正、问句、内容审核的拍被丢掉。
- `explain.py`：模型一次写完 → 逐拍收；中间有一拍被丢 → 其余照常；没有对得上的结论 → 程序补一拍；模型不可用 / 超时 / 输出不是 JSON → `fallback_beats`；生成一半断了 → 已发的照常 + 结论拍；未作答也可看板书 → 不生成学习结果、帮助暴露为 L4；新题直接进入 → 无一对一开场，重试与重启仍能重放；再发一次 → 重放且不再调模型（用 `ScriptedModel` 的调用次数断言）；网关重启后重放。
- 协议：`BeatBlock` 的序列化（驼峰）、未知的 `do` 被忽略。
- 客户端：`ExplainBoard.reduce`；网关发来的 `beat` 格式的解析（`do`、缺省值、不认识的动作）；`ExplainPlayback`（字数推进、动作在 `at` 触发、倍速、暂停、上一拍 / 下一拍、追不上生成）；`ExplainController`（收拍、去重、出错、重试先掐掉旧流、销毁时掐掉流）；页面的各状态（生成中、播放、暂停、出错、减少动态效果、切后台、特大字号）；入口按钮；模拟服务的拍与网关降级的拍同一种结构（含 24 拍封顶、结论太长、一句话太长、没有完整解法）。
- 2026-11-10 新增：网关 `tests/tutor/test_quotes.py`（原样 / 去空白 / 全半角 / `$` 与 LaTeX 写法等同 / 扩到整个公式 / 出现两次不算 / 切断数字或字母词不算 / 选项字母 / 表格里不标 / 超长）、`test_board.py` 的 `mark`（原样写法下发、找不到只丢动作、没有题目不收、不参与结论核对）、API 级的标注下发与重放；客户端 `explain_speech_test`（公式读法、念的字对回字幕、讲到哪的切分、从标点接着念、进来开不开语音）、`explain_narrator_test`（开口 / 进度 / 念完 / 停 / 出错 / 没回音的时限）、`speech_engine_test`（方法通道的参数、按编号分发、被顶掉的不收、没有原生实现）、`explain_playback_test` 的语音时钟、`explain_board_test` 的题目标注和跳转、`marked_text_test`（划过去 / 淡出 / 公式整块 / 只重画不重排 / 对比度）、`app_lesson_dock_test`（字幕分段着色、两行下限、块底色、可点的行和标题、深浅色纸面）、页面的语音和标注（念的就是这句、跟着进度走、念完才进下一句、暂停 / 继续从标点、静音记住、安静时段 / 家长 / 读屏 / 没有中文语音 / 中途出错、跳转和换语速重念、切走和离开都停、标注讲完一句就淡出）；安卓 `SpeechRulesTest`（`make test-android`）。iOS 的 `SpeechChannel` 用 `swiftc -typecheck` 对模拟器 SDK 检查过，没在真机念过。
- 变异检查：每条守卫各一个变异（去掉一条就应该有测试红）。网关 35 个、客户端 108 个，全部被抓住，只剩两个等价变异（字幕里 `$$` 开头多跳一格的那行；页面 `Ticker` 重启时清零上一帧的时间戳，不清最多丢一帧）。

**真实模型小规模抽样（要用户同意，花钱、会把题发给模型）**：从存档的备课里取约 20 道题（选择 / 填空 / 解答各占一部分）各讲一次：

| 指标 | 门槛 |
|---|---|
| 数学错误（逐块人工看） | 0 |
| 被程序丢掉的拍占总拍数 | 记录，> 15% 说明生成侧的指令要改 |
| 自我纠正 | 0 句 |
| 话和动作错位（动作指向的行和这句话说的不是一回事）的比例 | 记录，抽检 |
| 第一拍的时间 | P50 ≤ 5 秒（GLM-5.3-Flash 强制思考，实测之前不承诺 3 秒）；2026-11-05 起追踪里记 `first_beat`，可以从网关日志量 |
| 一块板的总拍数 | 8～20 |

## 9. 成本和延迟

- 一次调用：输入约 1.5～2.5k token（材料 + 指令），输出约 1.5～2.2k token。按 GLM-5.3-Flash 的价格（每百万 token 输入 0.8 元、输出 2.8 元），一块板约 0.8 分钱；重放不花钱。
- 延迟：第一拍要等模型想完并写完第一个对象，估计 3～6 秒；之后生成比播放快（模型约 50～80 token/s，一拍约 100 个 token，约 1.5 秒；播放一拍约 5 秒）。等待期间客户端显示“正在备课板书……”，用现有的 AI 过程零件。

## 10. 风险和没想清楚的

1. **符号推导不核对**（第 5 节最后）。靠“照着核验过的解法讲”。
2. **话和动作的位置是模型猜的**：`at` 写得不准，亮起的时机会偏几个字。客户端把 `at` 限制在话的长度内，偏一点不影响看懂；评测记录错位比例。
3. **丢掉一拍会让板上少一步**：丢的是数字或结论有毛病的拍，宁可少一步。丢拍的原因写进追踪和日志，评测时数。
4. **不同的数学写法**：公式行是 LaTeX，模型偶尔把 `$` 换行或拼错 `\sqrt`（答疑评测里出现过，ask-agent.md 第 11 节第 7 条）。在指令里写明，不做事后清洗。
5. **照片上的标注**（v2）：位置不信模型估的坐标，要走文字行锚点；本设计不涉及。
6. **B**（卡住时看一道类似的）：同一个播放器，材料换成备课里的同类题（`PlannedVariant.solution_steps`），守卫多一条“不出现原题的最终答案”。等 A 稳了接，届时再加 `show_example`。

## 11. 实现顺序

1. 文档（本文、ai-protocol.md 4.13、explain.md、tutor.md）
2. 网关：`BeatBlock` + 命令 → `board.py`（纯函数 + 测试）→ `explain.py` + 接进 Agent → API 级测试 → `make check`
3. 客户端：`beat` 块（`tutor_block.dart` → `block_views.dart`（板书块不进对话，视图是占位）→ `make gen`）、命令枚举、`ExplainBoard` / `ExplainPlayback`（纯逻辑 + 测试）→ 模拟服务 → 设计系统的板书组件 → 页面和入口 → `make check`
4. 真实模型抽样（用户同意之后）
5. iPad 上走一遍
