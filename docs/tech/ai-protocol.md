# AI 网关接口与流式协议

客户端只和自建的 AI 网关通信；网关负责模型路由、内容安全、题库检索、计算校验、提示阶梯、学生画像注入。客户端的模拟服务（`MockTutorEngine`）严格按本协议输出，换成真实网关时界面代码不需要改。

## 1. 通用约定

| 项 | 约定 |
|---|---|
| 协议 | HTTPS；流式接口使用 Server-Sent Events（`text/event-stream`） |
| 鉴权 | `Authorization: Bearer <token>`（网关的访问令牌或学生账号令牌，**不是模型密钥**）。内测阶段每台设备一个令牌；客户端从编译期配置 `API_TOKEN` 或开发者选项里取 |
| 限流 | 每个客户端每分钟请求数有上限，要调用模型的接口（识题、开始讲题、备课预热）更低；网关还有每日用量预算。超限返回 `429` + `Retry-After`（第 5 节） |
| 追踪 | 每个请求带 `X-Request-Id`、`X-App-Version`、`X-Platform`，网关日志据此串联 |
| 字段命名 | JSON 字段用 camelCase；枚举值用 snake_case（如 `hint_request`） |
| 时间 | ISO 8601 |
| 心跳 | SSE 连接空闲时每 15 秒发一行注释 `: ping`，客户端超过 45 秒无数据视为断开 |
| 内容安全 | 学生输入和模型输出**都**先过审核再发出；文字块按句缓冲审核后再推送 |
| AI 生成内容标识 | 所有 AI 内容块由客户端显示"AI 生成"；网关在响应头加 `X-AIGC: 1` 作为隐式标识 |

## 2. 接口列表

| 方法 | 路径 | 说明 | 响应 |
|---|---|---|---|
| POST | `/v1/recognitions` | 题目识别（multipart 上传图片） | JSON |
| POST | `/v1/recognitions/stream` | 整页逐题识别（批次 B：网关与客户端均已实施；3.1） | SSE |
| POST | `/v1/tutor/sessions` | 开始讲题 | SSE：第一轮 AI 回复 |
| POST | `/v1/tutor/sessions/{sessionId}/turns` | 发送学生输入 | SSE：这一轮 AI 回复 |
| POST | `/v1/tutor/sessions/{sessionId}/cancel` | 停止正在生成的回复 | 204 |
| POST | `/v1/tutor/sessions/{sessionId}/restore` | 确认原会话检查点可接管；缺失时返回 409，不重建 | 204 |
| POST | `/v1/problems/prepare` | 备课预热：学生选中一道题、还没开始讲题时，让网关先备课（4.9） | 202 |
| GET | `/v1/problems/bank` | 题库浏览（只有开发环境开放，生产环境 404）：按年级、题型、有无配图、题号或关键词翻题库，客户端设置页的开发者选项用（4.10） | JSON |
| GET | `/v1/practice/kps` | 练习：每个知识点题库里有多少题（按题型、难度、带图分）（4.11） | JSON |
| GET | `/v1/practice/problems` | 练习：某个知识点的题目列表，翻页（4.11） | JSON |
| POST | `/v1/practice/problems` | 练习：按题号取题，最多 20 道，不含答案（4.11） | JSON |
| POST | `/v1/practice/recommend` | 练习：AI 精准推题，返回一组题和理由（4.11） | JSON |
| POST | `/v1/practice/check` | 练习：判分，作答之后才下发标准答案和解析（4.11） | JSON |
| POST | `/v1/practice/hint` | 练习：这一题的提示（不依赖讲题会话，不含答案）（4.11） | JSON |
| POST | `/v1/practice/report` | 练习：学生觉得这道题有问题（4.11「AI 补的题、举报」） | 204 |
| POST | `/v1/classroom/keys` | 课堂大屏：按题号取标准答案和解析，**只接受大屏令牌**（4.14） | JSON |
| POST | `/v1/ask/sessions` | 答疑：开始（带第一个问题）（4.12） | SSE：第一轮 AI 回复 |
| POST | `/v1/ask/sessions/{sessionId}/turns` | 答疑：发送学生输入（4.12） | SSE：这一轮 AI 回复 |
| POST | `/v1/ask/sessions/{sessionId}/cancel` | 答疑：停止正在生成的回复（4.12） | 204 |
| GET | `/v1/files/{fileId}` | 识题时裁出的图形（几何图、函数图），7 天内有效 | 图片 |
| GET | `/v1/problems/figures/{name}` | 题库题的配图（导入题库时存下来的，长期有效；识题命中题库时 `figures[].url` 指向这里） | 图片 |
| GET | `/v1/whoami` | 令牌自检：返回令牌标签和 `student` / `board` / `dev` 角色；不调用模型（设置页"测试连接"用） | JSON |
| GET | `/v1/tutor/sessions/{sessionId}` | 会话快照（换设备恢复，M2） | JSON |
| POST | `/v1/problems/{problemId}/variants` | 生成变式题（复习用，M2） | JSON |

运维接口 `/v1/admin/*`（用量、复核队列、状态）凭单独的管理令牌访问，客户端不使用，见 [ai-gateway.md](ai-gateway.md) 第 9 节。

## 3. 题目识别

**请求**：`multipart/form-data`

| 字段 | 说明 |
|---|---|
| `image` | 设备端矫正、压缩后的 JPEG（单题：长边 ≤ 2048 px，< 800 KB；整页：长边 ≤ 3000 px，< 2 MB） |
| `mode` | `single`（单题：只包含学生框选的区域）或 `page`（整页：一页多题，网关负责切题） |
| `grade` | 可选，学生年级（如 `grade7`），帮助判断知识点 |
| `textbook` | 可选，枚举同讲题 `context.textbook`，缺省 `pep`，向后兼容；客户端传本次冻结的学生教材，网关用它组装预热的 `TutorContext` |

**响应**

```json
{
  "problems": [
    {
      "id": "prb_8f2c",
      "subject": "math",
      "grade": "grade7",
      "type": "solve",
      "stem": "某商店将进价为 80 元的商品按标价的八折出售，仍可获利 $20\\%$。求该商品的标价是多少元？",
      "options": [],
      "figures": [{"id": "fig1", "url": "/v1/files/fig_3b9e.png", "caption": null}],
      "knowledgePointIds": ["m7a-linear-eq-app"],
      "bankHit": true,
      "recognition": {
        "label": "5",
        "section": "二、填空题",
        "region": {"x": 0.07, "y": 0.52, "width": 0.86, "height": 0.07},
        "confidence": 0.94
      }
    }
  ],
  "page": {"url": "/v1/files/pg_7c1d.jpg", "width": 1674, "height": 2191}
}
```

- `type`：`choice` 选择题 / `fill` 填空题 / `solve` 解答题；选择题的 `options` 形如 `{"key": "a", "text": "$-2$"}`，key 用小写字母
- **`stem` 不含选项**：选择题的选项只在 `options` 里写一次（题干里保留答题括号（　　）），客户端在题干后面逐项排出。题干里再带一遍 `A. … B. …`，题目卡上选项就出现两遍。所有产出 `Problem` 的地方都按这个形状：识题（视觉模型的输出说明里写明）、题库导入、AI 备课现出的变式题（`variant` 块的 `problem`；2026-10-17 起备课的输出说明里也写明）
- `figures[]`：题目配图，两个来源：照片上裁出来的图（`/v1/files/…`，7 天有效）、题库题自带的图（`/v1/problems/figures/…`，长期有效；命中题库时以题库的图为准，它是干净的原图，和标准答案对得上）。`url` 以 `/` 开头，是相对网关地址的路径，下载时要带令牌；`caption` 是图下面的说明（"图(1)"、"主视图"），可以没有
  - **客户端**：下载后存到本地（`localPath` 只在客户端用），题目卡里按"题干 → 配图 → 选项"的顺序显示；下载失败时保留这张图（只有地址），界面提示"配图没能加载"，不要把它丢掉
  - **开始讲题时 `problem.figures` 原样带回来**（`localPath` 可以不带）：网关凭 `url` 找到图片，交给能看图的模型备课、解题；**只认上面两种地址**，不会去访问任何其他网址。客户端交来的题没带图、但题库里这道题有图时，以题库的为准
- `recognition`：识别过程的信息，不属于题目本身
  - `label`：印刷的题号，如 `"5"`；整页模式下用于"第 5 题"这样的提示
  - `section`：所在的大题标题，没有时省略
  - `region`：这道题在上传图片中的位置，取值是相对图片宽高的 0～1。整页模式下，客户端据此在原图上框出每道题供学生选择，并在本地裁出题目图片存入错题本。视觉大模型给的位置不准，网关用本地文字行的位置校准过（[ai-gateway.md](ai-gateway.md) 6.5）；校准不了的保留模型给的
  - `confidence`：识别置信度 0～1。低于 0.8 时，拍题讲题页的识别结果卡提醒学生核对题目
- `page`：整页模式下，网关做了方向和弯曲矫正、或把侧着 / 倒着的页转正（`OCR_ORIENT_PAGES`，[ai-gateway.md](ai-gateway.md) 6.5）时返回处理后的整页图片。此时 `region` 相对于这张图；拍题讲题页显示它的同尺寸文稿滤镜版本、在上面画出每道题的框，错题本的题目图片从保留颜色的网关原图裁出。没有 `page` 时，`region` 相对于上传的图片，页面显示上传图的同尺寸滤镜版本。滤镜只改变像素色阶，不改变题框坐标或接口内容
- 没有识别出题目：返回空数组，客户端提示重拍
- 图片无法解码：`422`，`error.code = "invalid_input"`
- 图片内容不合规：`403`，`error.code = "content_blocked"`
- **标准答案不下发**：命中题库时，答案只留在网关内部，用于引导和校验

### 3.1 整页流式识题（批次 B：网关与客户端均已实施）

新增 `POST /v1/recognitions/stream`，仅用于整页，响应为 SSE。第 3 节的 `POST /v1/recognitions` 仅增加可选表单字段 `textbook`，其余请求、响应、空结果、错误和执行行为全部保留；单题、示例题、旧客户端与回退继续走旧接口。以下是目标协议，不代表当前已实现。

**请求**：`multipart/form-data`，带 `Accept: text/event-stream`；`image`、`grade` 的含义与第 3 节相同，`mode` 缺省为 `page`，其他值返回 422。与旧接口一样接收可选表单字段 `textbook`（与讲题 `context.textbook` 同枚举，缺省 `pep`），网关用它组装预热的 `TutorContext`；新客户端必须传本次拍题冻结的年级、教材，并在自动开讲时沿用。未传年级仍可识题，但不早预热。上传上限与旧路由一致（10 MiB），空图、解码错误在开始 SSE 前返回 HTTP 错误。

**事件公共字段**：每条 `data` 都是 JSON 对象，带 `event`（同 `event:` 行）、`recognitionId`（一次请求一个，不作恢复凭据）、`seq`（从 1 开始连续递增）。题目用 `itemId`（本请求内唯一）关联，`index` 从 0 连续递增，指过滤空题干后的输出顺序；印刷题号 `label` 不是标识。题库命中可能使两项 `problem.id` 相同，不能据此合并。字段使用 camelCase。

序列化沿用 `Wire.to_wire()` 的 `exclude_none=True`：下表中的可空 page/region 及 Problem 内可空字段为 null 时在线上省略，接收端按 null 处理。`regions.items` 必须列出所有题，即使某项省略 region 也明确表示该题无框，不表示“本项不更新”。最终快照仍按旧 Response 的省略规则序列化，不能凭空补 null 导致逐字段差异。

| 事件 | 除公共字段外的字段 | 含义 |
|---|---|---|
| `page` | `pageRevision`（从 1 递增），`page`（第 3 节的页面对象或 null），`width`，`height` | 确定坐标底图：非 null 时下载网关图；null 时使用本次上传图。宽高是网关实际读题的像素尺寸 |
| `problem` | `pageRevision`，`itemId`，`index`，`problem` | 一道完整题，形状同第 3 节的 `RecognizedProblem`；题库匹配、配图裁切已完成，`recognition.region` 暂为 null，其余识别信息完整。`knowledgePointIds` 为最终值：命中沿用题库，未命中已完成分类（含超时后的关键词兜底，最终仍可为空） |
| `regions` | `pageRevision`，`items: [{itemId,index,region}]` | 全部题的最终框一次发齐；每项均列出，不能校准的用模型框，无框为 null。只替换 `recognition.region` |
| `done` | `count` | 成功终态；count 等于已发 `problem` 数，regions 已发。0 题也可 done，客户端按现有空结果失败页处理 |
| `error` | `code`，`message`，`retryable`，`stage`，`count` | 失败终态；stage 为 `read` / `regions` / `internal`，count 为已发题数。保留此前有效事件，不表示整页完成 |

**顺序与不变性**：成功为 `page+ → problem* → regions → done`。所有 `page` 在第一道 `problem` 之前；通常仅一条，只有 0 题时换本地兜底引擎、底图改变才可再次发 `page`。第一题一经发出，底图版本与已发题干、题型、选项、配图、题库结果、顺序、id 均冻结；随后只补框。不对已发的题做整份模型修复重写，不拿 `FieldDone(questions)` 再发一遍题。失败可在任意阶段以 `error` 结束，不再发 `done`；连接直接断开、EOF 未见终态也算失败。第一条业务事件可以是 `error`（尚未确定页面时失败）。

`problem` 必须等一个 `ReadQuestion` 对象闭合、局部结构校验和识题内容审核通过、转换出非空题干并完成题库匹配、裁图后才发。未命中题在对象闭合并转换后立即逐题分类，最多 3 个分类任务并发，各自沿用现有 10 秒超时和关键词兜底；分类完成才发该题，命中题库无需分类。所有 `problem` 严格按 `index` 顺序发，后题先就绪也须等前题发出。首题题库匹配和裁图完成即注册早预热，不等分类，分类与备课并行；不得推送半截题干、半组选项、内部模型原文或任何解答。对象闭合只保证结构完整，不能证明模型没有漏小问；低置信度沿用核对提示，完整性需真实模型验收。

流正常结束时只做两项收尾检查：顶层对象必须已闭合，且增量解析处理过的数组项数（已发 `problem` 数 + 与旧路径一样因空题干被静默跳过的项数）必须等于最终 `questions` 数组长度，即增量解析没有漏项；否则 `error(code=invalid_output)`，保留已发题走 partial 流程，不发 done。空题干项不算失败，旧路径能成功的页面新路径也能成功。

**SSE 写法**：复用 `api/sse.py` 的 `event: 名称\ndata: JSON\n\n`、UTF-8 编码、`no-cache`、`X-Accel-Buffering: no`、`X-AIGC: 1`、断连关闭上游生成器的机制；只把编码器/心跳的事件类型扩展到有 `event` / `to_wire()` 的识题事件，不改讲题事件。空闲每 15 秒 `: ping`，45 秒无任何字节视为断连；心跳不是识题进度。新请求另设 90 秒总期限（设计默认值，涵盖兜底、校准、分类，不能被心跳续期），到期发 `error(code=timeout,retryable=true)` 并清理资源。

```text
event: problem
data: {"event":"problem","recognitionId":"rec_x","seq":2,"pageRevision":1,"itemId":"rec_x:0","index":0,"problem":{"id":"prb_x","stem":"计算 $(-3)^2$。","type":"solve","subject":"math","grade":"grade7","options":[],"figures":[],"knowledgePointIds":[],"bankHit":false,"recognition":{"label":"1","confidence":0.94}}}

```

**错误、兜底和兼容**：鉴权、普通限流、`rate_limit_heavy`、`require_budget` 与上传检查在发送响应头前执行，沿用 HTTP 错误 JSON、429 和 `Retry-After`。SSE 开始后不能改 HTTP 状态：模型格式错误用 `invalid_output`，模型不可用用 `engine_unavailable`，超时用 `timeout`，非学习内容用 `content_blocked`，其他执行失败用 `recognition_failed`；message 仅为安全说明，客户端按 code 本地化，不显示内部异常。

- `AutoExtractor` 仅在已发 0 题时允许视觉失败、不可用或读出 0 题转本地版面引擎；必要时先换 `page`，再按相同事件顺序交出完整结果。本地引擎不可用则 error（正常读完且无题、也无兜底时可 done(0)）。已经发出 k≥1 题后不再自动换引擎，避免两套结果混排；保留已发题并结束为 error，未到的框保持隐藏，已到的框保留。
- 0 题且新接口返回 404/405/406（未部署或不支持 SSE）时，新客户端自动以旧接口 `mode=page` 回退一次；新响应仍转换成同一套事件。鉴权失败、内容拦截、限流/预算失败不自动重试；其他 0 题失败使用现有失败页，其「重试」走旧接口一次（仅可重试错误）。
- k≥1 的断连/坏格式/超时保留题目、已建讲题会话和笔迹，提示「已读出 {count} 道题，后面的题没读完」。只提供「重试整页」，不声称支持断点续读；经确认后使用旧接口完整重读、替换本页结果，不合并新旧随机 id、不重新自动开讲旧会话。旧讲题保存为可恢复记录，清掉本页绑定，新结果首题再自动开讲。此取舍已于 2026-10-25 由用户确认，产品细节见 [capture.md 第 5 节](../product/features/capture.md)。
- 不支持 Last-Event-ID / 自动重连重放；再次 POST 是新识题。总是以完整合法帧及终态判断成功，不将心跳或若干题当作 done。

客户端按 `problem` 追加、`regions` 定位替换、`done` 校验数目后，折叠出与旧接口同形的最终 `RecognitionResponse`（最新 page，完整 problems，去掉事件信封）。同一次录制的模型输出、相同题库/文字行/分类/分配器/文件存储输入下，须与旧路径逐字段相同，详见 [ai-gateway.md 6.7](ai-gateway.md)；两次真实模型调用不作为相等证明。

## 4. 讲题

### 4.1 开始讲题

```json
POST /v1/tutor/sessions
{
  "sessionId": "客户端生成的 UUID",
  "problem": { "...": "识别结果中的题目对象（学生可能修改过题干）" },
  "context": {
    "grade": "grade8",
    "textbook": "pep",
    "hintStrictness": "standard",
    "weakKnowledgePointIds": ["m7a-linear-eq-app"]
  }
}
```

### 4.2 发送学生输入

```json
POST /v1/tutor/sessions/{sessionId}/turns
{ "input": { "type": "number", "value": "96元" } }
```

学生输入的类型：

| type | 字段 | 说明 |
|---|---|---|
| `text` | `text` | 自由文字 |
| `number` | `value` | 原样上传（可能是 `3/4`、`96元`、全角数字），网关负责解析 |
| `choice` | `key` | 选项 key，如 `b` |
| `hint_request` | `level` | 请求下一级提示；是否给出由网关按规则判断 |
| `command` | `command`、可选 `focusText` | `dont_understand` / `rephrase` / `i_solved_it` / `skip_variant` / `show_explanation`（主动看完整板书讲解，4.13）；`focusText` ≤ 2000 字，只有 `dont_understand`（圈选）用 |

### 4.3 SSE 事件

一轮回复的事件顺序：

```
turn_started → [status] → (block_started → block_delta* → block_completed | block_completed)* → turn_completed
```

| 事件 | data 字段 | 说明 |
|---|---|---|
| `turn_started` | `turnId`，`phase?`，`status?` | 新的一轮开始；`status` 是给学生看的进度，如"正在看题…" |
| `status` | `turnId`，`text` | 更新进度说明 |
| `block_started` | `turnId`，`blockId`，`blockType`，`level?`，`tone?` | 可流式的块开始（text / question / hint / feedback） |
| `block_delta` | `turnId`，`blockId`，`delta` | 追加文字 |
| `block_completed` | `turnId`，`block` | 块的最终内容（以它为准）；不可流式的块只发这一个事件 |
| `turn_completed` | `turnId`，`phase`，`awaiting`，`hint`，`progress?`，`outcome?` | 本轮结束；带 `outcome` 表示讲题结束；结束之后再收到输入，只回一句"已经讲完"，`phase` 仍是 `completed`、不带 `outcome`（原结果不变，不重复记录）。`progress` 见下 |
| `error` | `code`，`message`，`retryable` | 本轮失败 |

一轮带练回复（2026-10-17 起所有会话都是这一种；2026-11-05 晚起对话里只有老师一个声音）：学生在答题区作答、程序判出对错时，`turn_started` 立刻就到，不等 AI（学生把原题答案打在输入框里时，答题模块核对完——约 1～3 秒——就发）；判定能断言时同时到一个 `verdict` 块（4.4），客户端把对错画在学生这次作答上、据此放对 / 错的声音。接着是 AI 对这次作答的回应（一个 `text` 块，约 3 秒，不等它定下一步），再是 AI 引出下一问的话（`text` 块，逐句到达）、下一问的块（`question`），最后 `turn_completed`。AI 没写回应时，判定能断言就用备课写好的反馈作为一个 `text` 块补上。讲题不再发 `feedback` 块（旧会话里存着的照常显示）。没有判定的一轮（开场、学生打了一段话），`turn_started` 在 AI 选定下一步或说出回应之后才发（之前只有 `status` 活动事件）。问题的块和选项在 `turn_completed` 之后才可作答，客户端已有这一规则，协议不变。

`progress`（可选，2026-10-16）是讲题进度，客户端用它画顶栏的进度条：`{"done": 2, "total": 4}`。`total` 是备课写好的步骤数（至少 1），AI 中途新增的小问题不计；`done` 是学生已经做对的备课步骤数，只增不减；原题的最终答案被核验为正确（`phase` 进入 `variant` / `completed` 且 `outcome.solved`）后 `done = total`，不论中间有没有逐步做。`phase` 只描述当前这个问题在做什么，AI 可以跳过、回退阶段，不能用来算进度。旧版网关不带 `progress`，客户端退回按 `phase` 画 6 格；`teachingPolicyVersion=0` 的固定脚本里，现场备课完成时 `total` 会变大一次（开场只有读题一步）。

示例：

```
event: turn_started
data: {"turnId":"t3","phase":"strategy","status":"正在检查你的这一步…"}

event: block_completed
data: {"turnId":"t3","block":{"type":"verdict","id":"b7","verdict":"incorrect"}}

event: block_started
data: {"turnId":"t3","blockId":"b8","blockType":"text"}

event: block_delta
data: {"turnId":"t3","blockId":"b8","delta":"$80 \\times 0.8 = 64$ 是把八折"}

event: block_completed
data: {"turnId":"t3","block":{"type":"text","id":"b8","markdown":"$80 \\times 0.8 = 64$ 是把八折用在了进价上……"}}

event: turn_completed
data: {"turnId":"t3","phase":"strategy","awaiting":{"kind":"number","unit":"元"},"hint":{"usedLevel":0,"nextLevel":1,"available":true}}
```

### 4.4 内容块

所有块都有 `type` 和 `id`。文字字段支持 `**加粗**`、`$行内公式$`、`$$独立公式$$`，不支持其他 Markdown（列表、表格、图片请用对应的块）。

| type | 字段 | 说明 |
|---|---|---|
| `text` | `markdown` | 讲解文字 |
| `math` | `latex` | 独立一行的公式 |
| `steps` | `title?`，`items[]` | 有序步骤 |
| `question` | `markdown` | AI 向学生提问 |
| `hint` | `level`（1～4），`markdown` | 提示阶梯中的一级（`teachingPolicyVersion=1` 的会话里，L1～L3 的文字可能由 AI 按学生这一步的作答现写，协议不变） |
| `feedback` | `tone`（positive / neutral / corrective），`markdown` | 对作答的反馈卡片。讲题 2026-11-05 起不再发（改成 `verdict` + 老师的话），答疑、板书页的提示和旧会话里仍有，客户端照常显示 |
| `verdict` | `verdict`（correct / incorrect） | 程序判出、能断言的对错（教学检查点的答案键核验过；原题最终核对要原题答案可信；同类题按它自己的核验）。不带文字、不进对话：客户端画在学生这次作答上（对勾 / 珊瑚色标记），对 / 错的声音由它触发。没核验、冲突、AI 读出的判定都不发。不可流式，整块下发 |
| `function_plot` | `series[{expression, label?}]`，`xMin`，`xMax`，`yMin?`，`yMax?`，`points[{x, y, label?}]`，`caption?` | 函数图像；表达式以 `x` 为自变量，乘号必须写 `*` |
| `interactive` | `html`，`height`，`title?` | 互动内容；只能内嵌，不能引用外部资源或跳转链接；可调用 `AiClass.postMessage(高度)` |
| `summary` | `title`，`points[]` | 方法总结 |
| `variant` | `problem` | 变式题；`problem` 与原题同形：`stem` 不含选项，选项在 `options`，题目卡里只出现一次 |
| `next_step` | `action`，`knowledgePointId?`，`skillId?`，`problem?` | 「下一步」卡片（答疑用，4.12）。`action`：`practice_kp` 练一章（`knowledgePointId`），或其中的一个细则（再带 `skillId`）/ `open_mistakes` 看错题本里这一章的错题（`knowledgePointId`）/ `start_tutor` 用讲题做这道题（`problem`，与识题结果同形）/ `capture` 拍下这道题。块里没有给学生看的文字：说明和按钮文字由客户端按 `action` 和本地的知识点名字生成；不认识的 `action` 不显示这张卡片 |
| `beat` | `say`，`acts[]` | 「板书讲解」的一拍（4.13）：一句话 + 这句话里要发生的板书动作（写一行、亮一行、画线、圈起来、在题目上标出原话）。不可流式，整块下发；只在 `show_explanation` 那一轮出现 |

**向前兼容**：客户端不认识的 `type` 显示为"需要升级 App"，不会崩溃；网关新增块类型时应同时考虑老版本的显示效果。

### 4.5 等待输入 `awaiting`

```json
{"kind": "choice", "choices": [{"key": "a", "text": "标价"}, {"key": "b", "text": "进价"}]}
{"kind": "number", "unit": "元", "placeholder": "输入售价"}
{"kind": "text", "placeholder": "例如：已知……，要求……"}
{"kind": "none"}
```

**“卡住了”的询问**（2026-10-29）：不是新的块或事件，就是一个 `question` 块加 `awaiting.kind=choice`，选项 `key` 固定为 `retry`（我再试试）/ `explain`（看这道题的完整讲解；看过以后不再给）/ `stop`（今天先到这里），文字由网关给。学生点选项发 `choice` 输入；不选、直接打字或点提示、点“换个说法”，网关就当作 `retry` 并照常处理这个输入。客户端照常显示，**不要按 `key` 写特殊界面**；模拟服务按同一约定输出。设计见 [tutor.md「卡住了怎么办」](../product/features/tutor.md)。

### 4.6 提示状态 `hint`

```json
{
  "usedLevel": 1,
  "nextLevel": 2,
  "available": false,
  "lockedReason": "try_first",
  "attemptsNeeded": null,
  "unlockAfterSeconds": 42
}
```

- `lockedReason`：`try_first`（先尝试一次）/ `need_attempts`（完整讲解需要更多尝试）/ `max_reached`（已全部给出）
- `unlockAfterSeconds`：停留过久自动解锁的倒计时，客户端到时间后把按钮变为可用，点击时网关再次校验
- 解锁规则见 [../product/features/tutor.md](../product/features/tutor.md)「提示阶梯」，客户端的参照实现是 `lib/features/tutor/domain/hint_policy.dart`（有单元测试），网关必须保持一致

### 4.7 讲题结果 `outcome`

2026-11-02 资格修正：字段结构不变，服务端 `wrongAttempts` 仅下发有核验依据的错答次数；模型参考下的教学尝试只进内部卡点计数，不能影响客观学情或结果归因。`diagnosis` 表示经过领域准入的本次历史诊断；`repaired` 不自动清除历史，也不代表长期掌握。未经教研审定的误解映射只保留疑似。客户端继续按 `evidenceEligible` 区分活动与客观证据，原有字段无需新增解析。离线演示的固定脚本不作为诊断准入或教学有效性的验收依据。

2026-11-05 取值补充（字段结构不变）：没有教研审定的确认时，`diagnosis` 取学生在原题最终核对、练习入口或备课后独立核验过的教学检查点上（答案已核验、已提交）的错答命中误解库次数最多的那条误解的描述，次数相同取先出现的，被审定探针排除的不取；它是 AI 依据误解库的判断，不是审定的确认。`suggestedErrorCause` 取它的类别，`focusSkill` 由收尾据它选出。未核验小问上的错答、模型自己读出的判定不参与。模拟服务仍按示例题脚本里的全部错答命中给出。

兼容新增 `recap`（可选，2026-11-05）：讲完时学生看到的那段收尾的话，即 `tutor.wrapup` 写的、过了检查的两三句，和解出原题那一轮方法卡前面的 `text` 块内容相同。只有解出原题、并且收尾是模型写的才有；没解出（含"今天先到这里"）、收尾降级（模型不可用、出错、讲解没把握）或检查后什么都没剩时不出现；`variantOutcome` 不带。客户端随错题存下（和 `diagnosis` 一样只在 `evidenceEligible` 时写），在错题详情揭开答案以后显示：这段话常写着原题答案（[mistakes.md](../product/features/mistakes.md)「讲完时的点评」）。老客户端不认识可以忽略。模拟服务不调用模型，按固定模板依据作答记录和命中的误解拼一句，同样作为方法卡前的文字块下发，并放进这个字段。

兼容新增 `diagnosis`（可选，2026-10-17）：讲题中确认的具体误解，一句话（例如“把‘绝对值最小’当成‘数最小’”），只有答错过或看过 L3 以上提示时才有，`suggestedErrorCause` 是它的错因类别；老客户端不认识可以忽略，当前客户端随错题存下、在错题详情展示（[mistakes.md](../product/features/mistakes.md)「讲题时发现的误解」），模拟服务按示例题脚本的误解库展示固定示例；服务端诊断另须满足领域准入条件。兼容新增 `focusSkill`（可选，2026-10-18）：收尾时从这道题的章级知识点下的细分知识点（`assets/data/skill_graph.json`）里选出的、最贴合这条误解的一个 id；程序校验它必须属于这道题的章级知识点，没有合适的或收尾降级时不出现。客户端随错题存下，作为「针对这个误解练一组」的依据；模拟服务按示例题脚本里写的代表细则给同一个字段。兼容新增 `evidenceEligible`（默认 true，原题结果是否能计客观证据）、`variantOutcome`（可空，含 `problem`、`correct` 可空、`hintsUsed`、`maxHintLevel`、`wrongAttempts`、`finalAnswer`、`methodPoints`、`evidenceEligible`）。变式 `evidenceEligible` 表示答案来源可用；`correct=null` 为跳过，即使来源可用也不计客观证据。读题收尾和备课失败返回 `solved=false,evidenceEligible=false`；答案不确定也不计客观证据。`variantCorrect` 保留兼容。

`context` 新增可选 `knowledgeStates`（`knowledgePointId`、`mastery` 0～1、`evidenceCount`）、`recentErrorCauses`。客户端保存初始 context，恢复沿用；备课缓存区分这些背景。恢复可附 `conversation`（最近已完成的 `role` / `content` 消息）；其内容只作解释上下文，不能作为判题结果或推进指令。

```json
{
  "solved": true,
  "hintsUsed": 2,
  "maxHintLevel": 2,
  "wrongAttempts": 1,
  "variantCorrect": true,
  "finalAnswer": "标价是 120 元",
  "methodPoints": ["利润率是相对**进价**算的", "打几折是对**标价**打的"],
  "knowledgePointIds": ["m7a-linear-eq-app"],
  "suggestedErrorCause": "method",
  "recap": "你一开始把利润率算在了标价上，后来想清楚了利润是相对进价算的。下次先看清利润率是对谁算的。"
}
```

讲题结束后才下发 `finalAnswer` 和 `methodPoints`，客户端写入错题本，供复习对照。

**没解出来的结束**（2026-10-29）：学生在“卡住了”的询问里选“今天先到这里”，这一轮的 `turn_completed` 带 `phase=completed` 和 `outcome`，其中 `solved=false`，`finalAnswer`、`methodPoints` 照常下发（这时才下发），没有 `variantOutcome`。`evidenceEligible` 的口径统一为：备课有把握，并且（解出了，或答错过）；没解出来又一次都没答错的不算客观证据。客户端按已有规则处理（`!solved` 记错题、学情按答错算），不用新字段。

### 4.8 被打断的一轮不生效

**最小 Harness 兼容扩展**：`POST /{sessionId}/turns` 接收可选 `eventId`（现有学生消息 ID，重试不变）。同一 ID 与相同 input 重放已提交事件，不重复推进；同 ID 不同 input 返回 `event_conflict`。旧端省略时保持原协议。重放使用原 turnId，客户端替换同 ID 的回复。服务端重启优先使用已提交检查点；停止/断线未提交的状态回滚。awaiting、choices 与所有内容块结构不变。


网关发出 `turn_completed`，这一轮才生效。在这之前被打断的，网关**丢弃这一轮对教学状态的全部改动**：提示级别、尝试次数、讲到第几步、`hintsUsed` 等统计，都回到这一轮开始前的样子。被打断包括以下情况：

- 学生点「停止」，客户端调用 `/cancel`
- 学生在回复过程中发了新的输入
- 连接在 `turn_completed` 之前断开（离开讲题页、退出 App、断网）
- 本轮发出了 `error` 事件

客户端保留已经显示的内容，把这一轮标记为"被中断"。「重试」重发同一个输入，网关从同样的状态重新生成回复。

这样客户端显示的状态（在等什么输入、提示按钮）和网关的教学状态始终一致：

- 学生没看到的提示不算用过，下次请求提示还是这一级，不会跳级；也不会因此多记提示次数、误加入错题本
- 学生答对后回复被打断，重新发送同样的答案，仍然按这一步来判，不会被当成下一步的回答

恢复会话时，客户端只把得到完整回复的输入算作历史（`TutorSession.inputHistory`），调用 `restore`：

```json
POST /v1/tutor/sessions/{sessionId}/restore
{ "problem": { "...": "题目" }, "context": { "...": "同开始讲题" }, "history": [ { "type": "choice", "key": "b" } ] }
```

网关还有这个会话（内存里，或 `harness.sqlite3` 里的检查点——进程重启也能接管）时返回 204；没有时返回 409，**不再按客户端的历史重放重建**（2026-10-17）：自适应会话本来就不能重放，检查点是持久的。客户端显示原会话不可用并阻止发送和重试重新建会话；历史仍可只读回看。请求体里的 `history`、`conversation` 照收但不用。离线模拟服务可按确定性脚本恢复，不能据此证明真实模型可重放。客户端将 `completionRecorded` 与会话保存，教学流程恢复时可补记，稳定活动 ID 防止重复应用证据；只读历史不执行补记。

### 4.9 备课预热

模型现场备课一道新题要 20～60 秒。学生开始讲一道题之前（核对题目的时间，或者还在做上一道题的时间），网关可以利用这段时间先把课备好：

```json
POST /v1/problems/prepare
{ "problem": { "...": "识别结果中的题目对象" }, "context": { "grade": "grade8" } }
```

- 立即返回 `202`，没有响应体；网关在后台备课，开始讲题（`POST /v1/tutor/sessions`）时直接用，不用再等
- 题库里有教研脚本的题、网关没有配置模型时什么也不做，同样返回 `202`
- 同一道题（同年级，题干和选项一字不差）备过课就缓存，不会重复调用模型；预热和开始讲题共用同一次备课
- 单题模式识题（`/v1/recognitions`）只识出一道题、请求里带了 `grade` 时，网关自己就会预热，客户端不用再调；整页模式由客户端调用：拍题讲题页里开始讲第 N 道题时，顺手让网关备第 N+1 题的课（学生做第 N 题的时间里就备好了；第 1 题没有这段缓冲）
- 客户端把它当作"尽力而为"：失败（被限流、断网）不用提示，也不用重试，开始讲题时网关会自己备课
- 这是要调用模型的接口，算入限流和每日预算

### 4.10 题库浏览（开发环境）

方便在真机上检查题库里的题怎么显示、怎么作答（题库题平时只有拍照命中才会出现）：

```
GET /v1/problems/bank?grade=grade8&type=choice&figures=true&q=三角形&offset=0&limit=30
```

| 参数 | 说明 |
|---|---|
| `grade`、`type` | 年级（`grade7` / `grade8` / `grade9`）、题型（`choice` / `fill` / `solve`），不传就不限 |
| `figures` | `true` 只要带配图的题，`false` 只要不带的，不传就不限 |
| `q` | 题号（`cmm-4215`，片段也行）或题干里的文字，不区分大小写；最长 100 个字 |
| `offset`、`limit` | 翻页：从第几道开始、取几道；`limit` 默认 30，最大 100 |

```json
{ "total": 1314, "problems": [ { "id": "cmm-4215", "grade": "grade8", "type": "choice", "stem": "…", "options": [], "figures": [], "bankHit": true } ] }
```

- `problems` 是和识题响应里一样的题目对象（配图地址指向 `/v1/problems/figures/{name}`），按题库文件的顺序；`total` 是符合条件的总数，客户端据此翻页、随机挑一道
- **不带标准答案和解析**（产品底线）。客户端拿到题目后走和拍题一样的流程：`POST /v1/tutor/sessions` 开始讲题时，网关按题号找到题库条目，标准答案和配图都以题库的为准
- 只有开发环境（`APP_ENV` 不是 `prod`）开放，生产环境返回 `404`：不让正式环境的客户端把整个题库翻走。要令牌的环境照常校验令牌、计入普通接口的限流（不调模型，不计预算）

### 4.11 练习（推题、取题、判分）

见 [practice.md](../product/features/practice.md)、[04-learning-system.md](../product/04-learning-system.md)。**正式环境可用**（4.10 的题库浏览只有开发环境开放）。选题策略在网关，所以可以不发版就迭代；学情由客户端带来，只是几十个数，不含个人信息。

**产品底线**：题目响应里**没有**答案和解析；标准答案、解析只在 `check` 之后随响应下发。

```
GET /v1/practice/kps
→ { "kps": [ { "kp": "m9a-circle", "total": 388, "choice": 307, "fill": 56, "solve": 25,
               "d1": 40, "d2": 126, "d3": 222, "figures": 288 }, … ] }
```

```
GET /v1/practice/problems?kp=m9a-circle&type=choice&difficulty=2&offset=0&limit=30
→ { "total": 126, "problems": [ <题目对象，同识题响应，bankHit=true> ] }
```

`limit` 默认 30，最大 50；`type`、`difficulty` 可省。

```
POST /v1/practice/problems
{ "ids": ["cmm-1008", "cmm-2301"] }
→ { "problems": [ <题目对象> ] }          // 题号不存在或已被屏蔽的，直接不在里面
```

**每个客户端每天最多取 `PRACTICE_DAILY_PROBLEM_CAP` 道（默认 1000，0 = 不限）**，超过返回 `429`（`Retry-After` 是离明天零点的秒数）：防止整个题库被翻走。

```
POST /v1/practice/recommend
{
  "subject": "math",                     // 可省，默认 math；别的科目见下面「别的科目：没题时 AI 出题」
  "grade": "grade9",
  "mastery": [ { "kp": "m9a-quadratic-function", "theta": 0.5, "n": 5 }, … ],   // 只列有作答证据的知识点
  "due": ["m8b-radical"],                // 复习到期的知识点
  "seen": ["cmm-12", …],                 // 最近做过的题号（最多 500 个），不再重复推
  "kinds": ["mixed", "challenge"],       // mixed 混合的一组 | challenge 挑战 | chapter 练某个知识点（要给 kp）| diagnostic 摸底
  "kp": "m9a-circle",                    // 只有 chapter 用
  "skill": "m9a-circle.perpendicular-diameter",   // 可选，只有 chapter 用：练这一章里的某个细分知识点（「练这个细则」）
  "size": 8,                             // 3～12，默认 8（challenge 默认 5，diagnostic 默认 6）
  "seed": 0                              // 「换一组」时加一，得到不同的一组
}
→ { "sets": [ {
      "id": "set_…", "kind": "mixed", "focusKp": "m9a-circle", "predictedSuccess": 0.7,
      "skillMatched": 0,                         // 细则的组才带 "skill"（细则的 id），skillMatched 是前面有几题标着它；别的组没有 skill、skillMatched 是 0，见下
      "reasons": [ { "code": "weak", "kp": "m9a-circle", "mastery": 35 },
                   { "code": "prerequisite", "kp": "m8a-polynomial-mult", "mastery": 45,
                     "otherKp": "m9a-quadratic-function", "otherMastery": 62 }, … ],
      "problems": [ { "id": "cmm-718", "kp": ["m9a-circle"], "focusKp": "m9a-circle", "difficulty": 1,
                      "type": "choice", "figures": true, "role": "focus", "predicted": 0.66 }, … ]
  } ] }
```

- `role`：`focus` 巩固、`prerequisite` 补前置、`probe` 摸底、`review` 复习、`challenge` 挑战
- `reasons[].code`：`weak`（这个点最薄弱）、`prerequisite`（先补这个地基，`otherKp` 是它拖累的下游知识点）、`probe`（没练过，摸个底）、`review`（到期复习）、`challenge`（已经很稳，试难一点）、`diagnostic`（摸底小测）、`skill`（练这个细则，带 `skill`）。客户端把理由码翻译成人话，网关不返回中文
- `predicted` 是预计答对率（选择题含猜测因子），`predictedSuccess` 是整组平均；目标 65%～80%
- 策略细节见 [04 第 5 节](../product/04-learning-system.md)：只推当前年级和更低年级的知识点；一道题解答里用到的细分知识点（标签的 `core`、`uses`，没有标签按题库的 `kp`）里年级最高的那个，不能高于学生的年级（练某一章时取学生年级和这一章年级里高的那个，自己点开高年级的章预习不受影响，2026-11-13）；缺口乘置信度；到期的进复习位；卡点多跳追溯并算杠杆；一组里同一道题只出现一次
- 没有任何可推的题（题库为空或全部做过）时，`sets` 为空数组
- **细则（`skill`）**：`kind` 是 `chapter`、给了 `kp`、`skill` 是 `skill_graph.json` 里的细分知识点 id 并且属于这个 `kp`（id 以 `<kp>.` 开头）时，按题库的细分知识点标签（[question-bank.md](question-bank.md)，网关 `content/bank/tags/`）选题：只在这一章的题里选，先选主要考这个细则（`core`）的题，再选解答里用到它（`uses`）的题，不够再用这一章的其他题补满；"`core` 所在章不在题库给的 `kp` 里"的题（210 道，题库的 `kp` 标错）在练习里按标签归章：`kp` 换成 `core` 所在的章，后面跟 `uses` 所在的其他章（2026-11-12；之前不参与），推题、取题（`knowledgePointIds`）、判分返回的 `kp` 都是归章后的，识题和讲题仍用题库的 `kp`。每题的难度仍按这个学生在这一章的水平选，已经做过（`seen`）的不重复；一组里带图的题最多一半，但这个细则（`core`、`uses`）不带图的题不够时，先用它自己带图的题，再用整章的题。响应里 `skill` 是这个细则的 id，`skillMatched` 是这一组前面有几题标着它（`core` 和 `uses` 加起来）；**一道也没有时**（不认识的细则、不属于这一章、或者这一章没有题标着它）按整章选题，响应里没有 `skill`（和别的空字段一样不出现，客户端读成 `null`）、`skillMatched` 为 `0`，不是错误。细则的组有一条理由 `{ "code": "skill", "kp": "m9a-circle", "skill": "m9a-circle.perpendicular-diameter", "mastery": 35 }`（`mastery` 是这一章的掌握度，细则没有单独的掌握度），地基不牢时再加一条 `prerequisite`

```
POST /v1/practice/check
{ "problemId": "cmm-718", "answer": { "kind": "choice", "value": "b" } }     // kind：choice | number | expression
→ { "correct": true, "answerLabel": "B. $4$", "solution": "…（解析，可能没有）",
    "kp": ["m9a-circle"], "difficulty": 1 }
```

- 判分：选择题比选项；数值按等价判（分数小数、`4√6`、`5π`、`2.5×10^4` 都认，带单位和度数符号的容错）；式子按 SymPy 判等价
- `answerLabel`：可以直接显示的标准答案（选择题是"选项字母. 选项内容"，其他是带 `$…$` 的式子）；`kp`、`difficulty` 是客户端更新掌握度要用的。`difficulty`（1～3）是题库导入时按参考解析的长度估的，没有解析的题按 2 算（不知道就按中间，2026-11-12；之前没有解析的都是 1），推题、`GET /v1/practice/kps` 的 `d1`～`d3` 和这里一致
- 题号不存在返回 `404`；`answer.kind` 和题目不符（给选择题发了数值）返回 `422`

```
POST /v1/practice/hint
{ "problemId": "cmm-718", "level": 1 }                    // level：1 方向 | 2 关键一步
→ { "level": 1, "hint": "想想圆周角和它所对的弧有什么关系。", "ai": true }
```

练习里「我不会」→「给我一个提示」用的，**不依赖讲题会话**（不用先开讲题、没有会话状态），也不需要先取题。提示只依赖题目本身，所以同一道题同一级的提示谁来要都一样。

- **不含答案**：L1 只指方向（从哪个知识点、哪个关系入手），L2 点出关键一步（先求什么、设什么），都不写这一步的结果和最终答案；选择题不说哪个选项对。网关生成时会参考题库的标准答案和解析（让提示是对的），但响应里不会出现它们；生成后程序再查一遍：出现了标准答案、"答案是 / 应选 B"这类写法，就让模型重写一次，再不行换成通用提示
- `ai`：`true` 是模型根据这道题生成的（客户端显示"AI 生成"标识）；`false` 是通用提示（"想想这道题考的是「X」……"）：没有配置模型、模型超时或出错、提示没通过检查、或者这个客户端今天的生成次数用完了（`PRACTICE_DAILY_HINT_CAP`，默认 200，0 = 不限；命中缓存的不算次数）。通用提示不是错误，学生照常能用
- 用 light 档模型（智谱 GLM-5.3-Flash 实测每条 2～5 秒；超过 `PRACTICE_HINT_TIMEOUT_S` 就给通用提示）；同一道题同一级的提示缓存在网关里，重启后重新生成
- 题号不存在或已被屏蔽返回 `404`；`level` 不是 1 或 2 返回 `422`
- 提示级别是学情的证据：用了提示再做对，客户端记"带提示答对"（[04 第 4 节](../product/04-learning-system.md)）；L1、L2 都低于"被带着做完"（L3 及以上）那一档

#### AI 补的题、举报（2026-11-12）

题库某一格不够时，网关从题池里补 AI 出的题（设计见 [ai-item-generation.md](ai-item-generation.md)）。题池里的题都是**核验过的**，没核验的不会到客户端；同一难度档题库的题先用。接口不变，只多几个可省的字段（老客户端忽略）：

- **题号**：`ai-` 加 12 位十六进制（按内容算的，同一道题永远同一个号）。推题、取题、判分、提示都和题库题走同一条路径；标准答案和解析照样只在 `check` 之后下发
- **题目对象**（`POST /v1/practice/problems`）：AI 题多 `"origin": "ai"` 和 `"answerStatus": "verified"`（网关独立核验过）。题库题两个都不带，客户端读成 `bank`、`null`。客户端在题卡上给 `origin: ai` 的题显示「AI 生成」
- **推题**（`recommend` 的 `problems[]`）：AI 题带 `"origin": "ai"`
- **判分**：请求可以带 `"predicted": 0.71`（选这道题时的预计答对率，0～1），网关用来校准难度；响应多 `"evidence"`（默认 `true`；`false` 表示这道题已下架，这次作答不计学情，客户端记成只记活动）和 AI 题的 `"origin": "ai"`
- `GET /v1/practice/kps`、`GET /v1/practice/problems` 只列题库题，不列 AI 题

```
POST /v1/practice/report
{ "problemId": "ai-3f9a0c1d2e4b", "reason": "wrong_answer" }   // wrong_answer 答案不对 | unclear 看不懂 / 条件不全 | display 显示不对 | other
→ 204
```

- 学生觉得一道题有问题时报（题库题、AI 题都能报）；每个客户端每天最多 20 次（`PRACTICE_DAILY_REPORT_CAP`），超过返回 `429`；题号不存在返回 `404`。网关记令牌标签、题号、理由，不记个人信息
- **自动下架**：同一道题被两个不同的令牌报过，或者 AI 题有 20 次以上作答、某一个错的选项被选的比例超过一半，网关就把它下架（`DATA_DIR/practice/suspended.json`，重启后仍在）。下架的题不再推荐，`POST /v1/practice/problems` 不再返回；还在进行中的组里遇到，`check` 照常判分，`evidence` 是 `false`。人看过确认没问题，从这个文件里删掉、重启网关就恢复
- 人工确认答案有问题的题号仍记在 `DATA_DIR/practice/blocked.json`（启动时读，屏蔽的题整个不在练习里，`check` 返回 `404`，和以前一样）

#### 逐题推题（AI 精准学第一版，2026-11-14，开关后面）

设计见 [adaptive-practice.md](adaptive-practice.md) 第 12 节。网关 `PRACTICE_POLICY=v2` 才开（默认 `v1`，这时 `next` 返回 `404`）；客户端另有开关（编译参数 `ADAPTIVE_PRACTICE`，默认关）。第一版只在「练这个细则」里用：每答一题，客户端把这个细则的最新学情发过来，网关选下一题，或者说这一组该停了。客户端在判分之后、学生看反馈的时候就发，点「继续」时下一题已经在了。

```
POST /v1/practice/next
{ "grade": "grade8", "kp": "m8b-pythagorean", "skill": "m8b-pythagorean.pythagorean-theorem",
  "skills": [ { "id": "m8b-pythagorean.pythagorean-theorem", "theta": 0.62, "n": 4,
                "recent": [ { "correct": true, "heavy": false, "days": 2 }, { "correct": false, "heavy": true, "days": 0 } ] } ],
  "seen": ["cmm-12", "cmm-40"], "done": ["cmm-40"], "size": 6, "seed": 0 }
→ { "action": "item", "selection": "s-3f9a0c1d2e4b5a6c",
    "problem": { "id": "cmm-77", "kp": ["m8b-pythagorean"], "focusKp": "m8b-pythagorean", "difficulty": 2,
                 "type": "fill", "figures": false, "role": "focus", "predicted": 0.71,
                 "b": 0.12, "skills": ["m8b-pythagorean.pythagorean-theorem"] },
    "reason": { "code": "skill", "kp": "m8b-pythagorean", "skill": "m8b-pythagorean.pythagorean-theorem" } }
→ { "action": "stop", "stop": "mastered" }
→ { "action": "unsupported" }
```

- **请求**
  - `skills`：细则的学情，目标细则要带，别的可省（没带的按年级先验，和 `mastery_contract.json` 的 `prior` 同一个函数）。`theta` 是 Elo 能力值（−6～6），`n` 是更新过几次，`recent` 是最近最多 12 次观测（旧的在前；`heavy`：填空 / 解答题或难度 ≥ 2 的题；`days`：距今几天）。证据怎么记见设计 12.2：独立做对算对（3 秒内交的做对只算半份），用了提示再做对算不对，答错算错，AI 带着做完、跳过不计
  - `seen`：做过的题（全部历史，最多 3,000 个）；`done`：这一组已经出过的题，按顺序
  - `size`：这一组最多几题（3～12，默认 6）
- **响应**（`action`）
  - `item`：下一题。`problem` 和 `recommend` 的 `problems[]` 一样，多两个字段：`b` 是网关现在估的题目难度（客户端存进作答记录，更新掌握度时用），`skills` 是这道题标签的 core 和 uses。`selection` 是这次选题的编号，判分时带回来。`reason.code` 是 `skill`（练这个细则）或 `confirm`（剩下的题对他都太容易了，出最难的一道确认一下）
  - `stop`：这一组结束，`stop` 说原因：`mastered`（有把握了：中等难度的填空题预计答对 ≥ 80%，并且至少 5 次作答、最近 3 次都对、至少 2 次够分量的题做对了）、`spinning`（最近 3 天在这个细则上练了 10 次还没到，先看讲解或补前置，过几天再练）、`too_hard`（剩下的题预计答对都不到 45%，先看讲解）、`exhausted`（这个细则没做过的题用完了）、`size`（做满了）
  - `unsupported`：这个细则的题不够开逐题模式（去掉重复和只换了数字的，不到 10 组），或者它不属于这一章、网关不认识：客户端改用 `recommend`。网关是 `v1`（`404`）时客户端也这样做
- **选题**：只在这个细则的题里选（先 core 后 uses）；不出做过的题、和做过的题"题干加选项只差数字"的题、超出年级的题（和 `recommend` 同一条规则）、下架的题。预计答对率（Elo：θ 取这道题各细则的平均，选择题含猜测因子 0.25）在 45%～90% 的才合格；离 70% 越近越好，非选择题优先，前 3 名按 softmax 抽一道。**不凑数**：没有合格的题就结束这一组（`too_hard`、`exhausted`），不拿太难的题顶
- **记录**：每次选题网关记一行 `DATA_DIR/practice/selections.jsonl`（选题编号、时间、策略版本、细则、前 5 个候选和各自的预计答对率、选中的题和它被抽中的概率、理由或停止原因），不记令牌和个人信息
- **判分**（`check`）多几个可省的字段：`selection`（选题编号）、`hinted`（作答前用了提示）、`fast`（3 秒内交的）、`first`（这个学生第一次做这个细则）、`durationMs`（用时），都记进 `responses.jsonl`。带了网关认得的 `selection`、没用提示、不是 3 秒内交的作答，用来在线校准题目难度（Elo，初值按 3 档 −0.8 / 0 / +0.8）；网关重启后从 `responses.jsonl` 重放
- 选一题不调模型、不访问网络，网关 P95 ≤ 100 ms（测试里量）

#### 别的科目：没题时 AI 出题（2026-11-14）

设计见 [multi-subject.md](multi-subject.md) 第 6 节、产品说明 [subjects.md](../product/features/subjects.md)。数学之外的科目（`chinese`、`english`、`physics`、`chemistry`、`biology`、`history`、`geography`、`morality`）没有题库，题全部由网关按需出：模型出题、另一个模型独立做 3 遍都和答案对上才收进题池。知识点和细则的编号来自 `apps/pad/assets/data/subjects/<科目>.json`（客户端和网关共用）。

- **推题**：`recommend` 带 `"subject"`，`mastery`、`due` 里的知识点、`kp`、`skill` 都是这一科的编号；只从这一科的题池里选，规则和数学同一套。题池里还没有题时 `sets` 是空数组（不是错误），客户端去请网关出题
- **跟着错题推**（2026-11-16）：别的科目的 `recommend` 可以带 `"wrong": ["ai-…", …]`（学生最近在这一科做错、之后还没做对的题号，最新的在前，最多 30 个）。一个知识点的题先给照着这些错题出的，再给这些错题所在细则的别的题，最后用这一章别的题补满；每一层里仍按目标难度挑。「练这个细则」的组不受影响；数学忽略 `wrong`
- **题目对象**：AI 题照常带 `"origin": "ai"`、`"answerStatus": "verified"`，`subject` 是这一科；只有四选一的单项选择题。取题、判分、提示、举报和数学的 AI 题一样，标准答案和解析只在 `check` 之后下发

```
POST /v1/practice/generate
{ "subject": "chinese", "grade": "grade7", "kp": "cn7a-1",
  "skill": "cn7a-1.2",               // 可省：省了就是这一章所有能出题的细则
  "seen": ["ai-3f9a0c1d2e4b", …],     // 做过的题（最多 500 个），不算在"够不够"里
  "wrong": ["ai-77c1d0e2a9b3", …],    // 可省：最近在这一科做错、之后还没做对的题（最多 30 个，最新的在前），2026-11-16
  "mastery": [ { "kp": "cn7a-1", "theta": -0.4, "n": 6 } ] }   // 可省：这一章的掌握度（同 recommend），定出题难度
→ { "state": "ready", "ready": 6, "need": 3 }
→ { "state": "generating", "ready": 1, "need": 3, "focus": ["ai-77c1d0e2a9b3"] }
→ { "state": "unavailable", "ready": 0, "need": 3, "reason": "cap" }
```

- 看这一章（或这个细则）没做过的题够不够：`ready` 是现在能用的道数（给了 `skill` 只数这个细则的，没给数这一章的），`need` 是开始一组至少要几道（3）
- 每个能出题的细则不到 6 道没做过的题，就排进出题队列（已经在队里的不重复排），这时 `state` 是 `generating`；够了是 `ready`（`ready ≥ need` 时客户端就可以去 `recommend` 了；队列可能还在补）
- `unavailable` 的 `reason`：`cap`（网关今天出的题够多了，`PRACTICE_GENERATE_DAILY`，默认 200）、`model`（没配模型、按需出题被关掉，或者这几个细则刚出过、一道也没收下，先歇 30 分钟）、`none`（这一章没有能出题的细则，比如全是写作）、`unknown`（不认识的科目、知识点或细则，或者是数学：数学不按需出题）
- **跟着错题出**（2026-11-16）：`wrong` 里属于这一章（给了 `skill` 只看这个细则）的题，所在的细则先排、补到 9 道没做过的题（别的细则仍是 6 道）；出题时把这些错题（每个细则最多 3 道：考点、题干、选项、正确答案）给出题的模型，照着同一个考点换材料、换问法出新题。带了 `mastery`（`n > 0`）时一批的难度围绕学生的目标难度（两道在这一档、一道在相邻一档），没带时 1、2、3 各一道。`focus` 是这次照着出的错题（最多 3 个，排在前面的先出），没有就不出现；不认识的题号忽略
- 客户端用法：点开一章时发一次、不等结果（预先出）；开始练的时候推荐回来的题不到 3 道，就每 3 秒发一次，直到 `ready ≥ need` 或 `unavailable`；做完一组有错题时也发一次、不等结果
- 不返回题目内容；出好的题追加在网关的 `DATA_DIR/practice/generated.jsonl`，重启后仍在

### 4.12 答疑（问 AI 一个问题）

见 [ask.md](../product/features/ask.md)（产品）、[ask-agent.md](ask-agent.md)（网关）。学生主动提问、不针对某一道题；网关上是第二个 Agent（`ask`），和讲题共用运行时、事件和大部分内容块。

接口见第 2 节的表。开始是"要调用模型的接口"（heavy 限流 + 每日预算），输入走普通限流。鉴权、`X-Learning-Key`、心跳、错误码、`eventId` 幂等重放、被打断的一轮不生效（4.8）都和讲题相同。没有 `restore`：客户端不做"继续上次"；网关进程重启后，下一次输入照常按检查点接管。

**开始**

```json
POST /v1/ask/sessions
{
  "sessionId": "客户端生成的 UUID",
  "question": "为什么负负得正？",
  "context": {
    "grade": "grade7",
    "textbook": "pep",
    "knowledgeStates": [
      { "knowledgePointId": "m7a-rational-ops", "mastery": 0.52, "evidenceCount": 6, "status": "learning" }
    ],
    "mistakes": [
      { "knowledgePointId": "m7a-rational-ops", "count": 2, "causes": { "calculation": 1, "concept": 1 } }
    ]
  }
}
```

- `question`：1～4000 字
- `knowledgeStates`：同 4.7 的 `knowledgeStates`，兼容新增可选的 `status`（客户端算的状态：`not_started` / `learning` / `solid` / `mastered` / `due_review` / `stuck`，和图谱的颜色一致）；只列有作答证据的章级知识点，最多 31 个
- `mistakes`：错题本里每个章级知识点还没掌握的错题数 `count`（≥ 1）和错因分布 `causes`（键是错因，值是道数）；最多 31 个
- 只有知识点编号和数：没有题目文字、作答原文、个人信息（[04 第 8 节](../product/04-learning-system.md)）

**学生输入**：同 4.2，`text`、`number`、`choice`、`command`（`dont_understand`、`rephrase`）。答疑页不发 `hint_request`、`i_solved_it`、`skip_variant`，收到了按一句普通的话处理；快捷回复「我懂了」按文字发送。

**事件**：和讲题完全相同（4.3）。字段的用法：

- `turn_completed.phase`：进行中是 `strategy`；会话收住（20 轮学生输入用完、预算用尽、连续两轮没给出能用的回答、网关没有配置模型）是 `completed`，之后再输入只回一句"这个问题先聊到这"，仍是 `completed`
- `awaiting`：AI 出的小题按它的作答方式（`choice` / `number` / `text`）；追问也是 `choice`，但**这些选项不判对错**，答了不发反馈块；没有问题时是 `text`
- `hint`：固定 `{"usedLevel":0,"nextLevel":1,"available":false}`，答疑页不显示提示按钮
- 不带 `progress`、`outcome`：答疑不写学情，也不进错题本
- `status.activity.skill` 是 `ask.turn`
- 内容块：`text`（讲解；转讲题那一轮是网关写的固定一句）、`question`（追问、小题）、`feedback`（小题的对 / 还差一点，语气决定声音）、`next_step`（4.4）

**转讲题**：`next_step` 的 `start_tutor` 带的 `problem` 和识题结果同形（`stem` 不含选项、选项在 `options`，`knowledgePointIds` 是答疑定位的章），客户端用它开始讲题（4.1）；网关发出这张卡片时已经开始备课（同 4.9）。`problem` 只用学生自己打出来的题：题里的数都出自他的原话，对不上就是 `capture`（请他拍下来）。

### 4.13 板书讲解（从题目直接看完整做法）

见 [explain.md](../product/features/explain.md)（产品）、[explain-agent.md](explain-agent.md)（网关）。新题直接复用开场接口：`POST /v1/tutor/sessions`，请求体仍含 `sessionId`、`problem`、`context`，增加 `"mode": "explain"` 即直接生成板书，不发一对一开场。省略 `mode` 仍为原有带练行为，幂等负载保持兼容。已有会话使用命令：

```json
POST /v1/tutor/sessions/{sessionId}/turns
{ "input": { "type": "command", "command": "show_explanation" } }
```

- **什么时候可用**：题目旁主动查看，不要求先完成一对一。尚未备课时先复用备课服务；仍无可用解法时回 `feedback` 如实说明。提前交付的板书在已有会话中按 L4 帮助持久化；新题观看不生成本地一对一记录、作答证据或学会结论。
- **事件**：`turn_started → status* → block_completed(beat)* → turn_completed`。`beat` 不可流式，整拍下发。`turn_completed` 沿用会话当前阶段和等待状态，不带 `outcome`；板书生成完毕不等于学生学会。已完成会话观看不会重写或重复记录既有结果。
- **再发一次**：同一个会话里再发 `show_explanation`，网关用存下来的拍重放，不再调用模型；存在检查点里，网关重启后也在。
- **降级**：模型不可用、超时、输出不合格时，拍由网关用备课里已经核验过的解法拼（每个检查点一拍，最后一拍是结论）。客户端看到的仍是 `beat`，没有报错。生成到一半断了：已经发出的拍照常，后面接一拍网关写的结论。

**`beat` 块**

| 字段 | 说明 |
|---|---|
| `say` | 这一拍的话，≤ 90 个字（指令要求模型写 50 个字以内），支持 `$行内公式$`。客户端整句显示成字幕、讲到哪里变色，并用设备的语音合成念出来（公式由客户端换成读法；2026-11-10，协议不带音频） |
| `acts` | 这一拍里要发生的板书动作，≤ 4 个，按顺序；可以为空（只说话） |

板书动作：每个动作有 `do`；`at` 是“说到 `say` 的第几个字时触发”（从 0 数，不写 = 0，超过话的长度当作最后）。

| `do` | 其他字段 | 效果 |
|---|---|---|
| `card` | `card`（卡片编号，如 `c1`），`kind`：`given` 已知 / `method` 方法 / `step` 解题 / `result` 结论，`title?` | 板上新开一张卡；后面的 `write` 都写进这张卡，直到下一个 `card` |
| `write` | `line`（行编号，整块板上唯一，如 `l1`），`kind`：`text` 文字行 / `formula` 公式行，`content`（≤ 120 字；`text` 支持 `$…$`，`formula` 是 LaTeX） | 在当前卡片里写一行 |
| `highlight` | `line` | 这一行亮起。同一时刻只亮一行，上一行褪成“已讲过” |
| `underline` | `line` | 这一行加下划线（关键条件） |
| `circle` | `line` | 这一行圈起来（要找的量、结果） |
| `mark`（2026-11-10） | `quote`，`option?` | 题目（不是板）上的一段原话亮起来，这一拍讲完就淡出。`quote` 是题干（没有 `option`）或选项 `option`（选项的 `key`）里的一段原文，网关保证它在那里**只出现一次**，并换成题目里的原样写法（含 `$…$`）；客户端在自己的题目里找到这段原文，在那几个字下面画马克笔底，碰到公式整个公式一起亮 |

- 动作只能指向已经出现的卡片和行（本拍里更早的也算）；指向不存在的、行编号重复、超出上限的动作，网关丢掉那个动作，不丢整拍。一块板最多 24 拍、6 张卡、每张卡 12 行。
- `mark` 的核对（网关，[explain-agent.md](explain-agent.md) 第 5 节）：模型照抄的原话按"去掉空白、全半角统一、`$` 和 `\times` / `^\circ` 这类写法与 `×` / `°` 等同"在题干和选项里找；只有一处匹配、不切断一个数或一个字母词、不在表格行里、不超过 40 个字才下发，否则丢掉这个动作；匹配落在公式里时扩到整个公式。客户端找不到这段原文（题目不一致）就不显示，不报错。
- 板的状态 = 从第一拍起把所有动作按顺序做一遍的结果。客户端的“上一拍”“重看”都靠重算，不需要网关配合。
- 原题由客户端自己放在板的左边（窄窗在上面，用会话里的题目），网关不写；`given` 卡是 AI 把已知条件重新整理成的几行，2026-11-10 起指令要求讲条件时直接用 `mark` 在题目上标原话，`given` 卡只在要把条件翻译成式子时用。
- 公式行由网关核对（纯数字的连等式每一段必须相等；结论必须和核验过的答案一致），讲解里不出现“不对——重新算”这类改口的话；核对规则见 explain-agent.md 第 5 节。
- 向前兼容：客户端不认识的 `do` 忽略（2026-11-10 之前的客户端收到 `mark` 只是不显示标注）；老客户端不认识 `beat`，显示“需要升级 App”，所以入口只在认识 `beat` 的客户端上出现。模拟服务按同一约定输出。

### 4.14 课堂：大屏取答案键（2026-11-12）

教室大屏（老师端，`apps/board`）课前联网取题：题目用 4.11 的 `GET /v1/practice/kps`、`GET /v1/practice/problems`、`POST /v1/practice/problems`（不含答案），答案键用这个接口取，存在大屏本机，上课时由老师揭晓（设计见 [docs/classroom/F-protocol.md](../classroom/F-protocol.md) 第 7 节）。

```
POST /v1/classroom/keys            // 只接受大屏令牌（AUTH_BOARD_TOKENS）；学生令牌返回 403
{ "ids": ["cmm-718", "cmm-2301"] }   // 1～50 个
→ { "keys": [ { "problemId": "cmm-718", "kind": "choice", "option": "b", "answerLabel": "B. $4$",
                "solution": "…", "answerStatus": "corroborated" },
              { "problemId": "cmm-2301", "kind": "number", "text": "12", "answerLabel": "$12$",
                "answerStatus": "reference" } ],
    "missing": [] }                  // 题号不存在、被屏蔽、或没有标准答案的
```

- `kind`：`choice`（带 `option`，小写的选项 key）/ `number` / `expression`（带 `text`，标准答案的原样写法）。`answerLabel` 同 `check` 的 `answerLabel`。`solution` 是数据集的参考解析，可能没有
- `answerStatus`：`corroborated` = 数据集自己的解析写了同样的结论（选择题"故选 X"、其他题"故答案为 …"按 `check` 的规则判等）；`reference` = 没法印证，要老师确认后才当客观证据（大屏端标"没核验"，见 F 第 7.2 节）。`verified`（网关独立核验过）先不返回，以后接上运行时的核验结果
- **令牌角色**：`AUTH_BOARD_TOKENS` 里的令牌是大屏令牌（格式同 `AUTH_TOKENS`：`标签:令牌`，逗号分隔），也能调 4.11 的取题接口；`AUTH_TOKENS` 里的学生令牌调这个接口返回 `403 forbidden`。开发模式（`AUTH_MODE=dev`）不校验
- 每次取用记一条日志（令牌标签、取了几道、几道没有），不记答案本身；和其他接口一样限流
- 学生端没有对应的实现（这是老师端接口），模拟服务也不用实现

### 4.16 语音转写

`POST /v1/voice/transcriptions?language=auto` 使用网关令牌。请求体为 `Content-Type: audio/wav` 的 16 kHz、16 位、单声道 PCM WAV，最长 120 秒。语言可选 `auto`、`zh`、`en`、`ja`、`ko`、`yue`。响应为 `{"text":"转写结果"}`，空文本表示未识别到可用语音。网关转发至 M1 的媒体服务，媒体凭据和转发地址保存在服务端，语音请求不写入题目附件库。超限返回 413，转写服务不可用返回 503。

## 5. 错误

HTTP 错误的响应体：

```json
{"error": {"code": "content_blocked", "message": "…"}}
```

| HTTP | code | 客户端处理 |
|---|---|---|
| 401 | `unauthorized` | 令牌无效或缺失：重新登录；开发期到设置页检查令牌（"测试连接"）。同一个地址连续试错约 20 次会被限流（429） |
| 403 | `content_blocked` | "这个问题我帮不了你，我们回到学习上吧" |
| 403 | `forbidden` | 这个令牌不能调这个接口（学生令牌调大屏的取答案键接口，4.14）；客户端不会遇到 |
| 409 | `session_ended` | 会话已结束，回到首页 |
| 422 | `invalid_input` | 提示检查输入 |
| 429 | `rate_limited` | 请求太频繁，或者今天的用量预算用完了（只拒绝新的识题、讲题，已经开始的讲题不受影响）。按 `Retry-After`（秒）稍后重试 |
| 5xx | `upstream_unavailable` | 提供「重试」 |

流式过程中出错时发送 `error` 事件，客户端保留已显示的内容，把这一轮标记为"被中断"并提供「重试」（重发上一次输入）。这一轮不生效，见 4.8。

## 6. 网关内部职责（参考）

网关的实现（通用 AI 运行时、讲题引擎、识题流水线）见 [ai-gateway.md](ai-gateway.md)。

| 模块 | 职责 |
|---|---|
| 识题 | 多模态模型 / 题目与公式 OCR → 结构化题目；题库检索（命中则带标准答案与解析） |
| 教学编排 | 教学状态机、提示阶梯、防泄露答案检查、按学段调整语言 |
| 正确性 | 优先使用题库答案；否则推理模型多次求解交叉验证，数值计算交给程序（Python / SymPy）；置信度低时明确告知并转人工复核 |
| 个性化 | 注入学生画像：年级、教材、知识点掌握度、常见错因 |
| 安全 | 输入输出双向内容审核、防越狱、未成年人规则、AI 生成内容标识 |
| 成本 | 同一道题的识别与讲解结果缓存；简单轮次用轻量模型，难题再用推理模型 |
| 可观测 | 每轮记录模型、延迟、token、是否泄露答案（抽检）、学生是否完成 |

### 自适应带练上下文（兼容新增）

TutorContext 新增 teachingPolicyVersion（默认 0；新客户端创建为 1；2026-10-17 起网关不再区分，所有会话都由带练 Agent 讲）和可选 initialAttempt：{kind: choice|number|expression, value: 原始答案, reportedCorrect: bool|null, hintsUsed: 0..4}。仅 practice 入口在有真实草稿时提供；reportedCorrect 不作服务端判题依据，不传客户端参考答案。上下文与已完成对话共同冻结入检查点，恢复不重新取当前学情。旧会话无版本字段沿用原流程。既有 SSE 块类型、awaiting、提示、命令和结果协议不变；模拟服务也消费该上下文并输出同一套事件。

练习入口额外携带 practiceHintsUsed（0..4，默认 0），即使没有草稿也保留已用帮助。initialAttempt.reportedCorrect 为空表示未提交的草稿，仍可用于针对性追问，但不累计客观错误次数；非空也只表明练习已提交，具体对错由网关重新核对。


### 2026-10-15 Harness 运行活动（兼容扩展）

`status` 保留 `turnId`、`text`，新增可选 `activity`：`id`、`skill`、`operation`（model/tool/validation/prepare）、`state`（running/completed/failed/background），可选 `tool`。它是实际运行事件，不是模型推理原文；不含提示词、工具参数/结果、核验答案或内部决策理由。旧客户端继续读 text；新客户端按 activity.id 更新进度并本地化显示技能及动作，未知技能用通用活动标签。活动不算正文首字、不产生学习证据，不加入后续教学上下文。

**同一个技能在一回合里只有一个 `activity.id`**（`activity:<skill>`）：备课的占位等待、模型调用、输出校验、工具调用都是同一步的不同阶段，用同一个 id 更新同一行，文字统一为这个技能的一句（`summary`）。不要把每次模型调用都当成一行——讲解前的全屏过程页会把"准备这道题的讲解"排成两三行一模一样的话。

共享备课任务维护有界活动日志，订阅者只看到同一缓存键的技能进度；断开订阅不取消共享备课。每轮活动转发随回合关闭，取消时先停止生产任务，避免孤儿模型请求。模型正文仍沿用 block_started/delta/completed；逐句过现有策略后立即推送。完成事件仍必须在持久提交之后下发。

运行活动还可携带经内容策略检查的 `summary`：由教学决策生成的一句学生可见的教学安排，随当前题与实际回答变化；不使用内部 reason、原始推理或工具数据。新面板上限同时受上方工作区最小空间约束，窄窗/大字号时主动降低，保留对话与常驻输入。

共享备课已就绪但独立核验仍在后台运行时，活动 state=background；不伪装为核验完成。


### 设备档案学习作用域（兼容扩展）

远程客户端可对讲题请求发送 X-Learning-Key（随机 UUID v4 持有式凭据，按网关配置和本机档案隔离，钥匙串存储，不得记录日志）。服务端结合认证 client label 派生作用域：这个作用域下的带练任务只有它能访问。此凭据不是学生账号或模型密钥；无效格式返回 422，不应重试成匿名身份。正文中的个人 ID 不提供任何权限。

DELETE /v1/learning/memory：同一认证与 X-Learning-Key，204 清除此作用域在网关上的全部带练记录（检查点、对话、回放事件、预算）；该作用域进行中的一轮被停止且不能提交，之后这些会话返回 session_not_found。清除操作幂等；无学习凭据不影响任何人。客户端清数据时轮换凭据，离线清除留待下一次联网重试。

2026-10-17 起网关不再保存跨任务的学习记录（原来的“已核验带练记录”）：学情只在设备上，客户端每次开始讲题都带掌握度、薄弱点、错因的快照（`TutorContext`），见 [learning-agent-runtime.md](learning-agent-runtime.md) 第 2 节。

### 学生账号学习记录同步（2026-12-07）

学生令牌标签是试点账号 ID。同一标签签发的不同设备令牌共享一份云端学习记录；不同标签严格隔离。大屏令牌访问学习记录返回 403。`X-Learning-Key` 仍只隔离设备上的讲题运行，不参与账号学习记录同步。

`POST /v1/learning/records` 接收 `{accountId, generation, records}`，每批最多 100 条。`accountId` 来自拉取响应，必须与当前认证账号相符，旧版上传请求可省略。记录类型为 `practiceRecord`、`kpMastery` 或 `mistake`；单条 payload 最大 512 KiB，`updatedAt` 必须带时区且不能超过服务端时间 5 分钟。服务端按 `updatedAt` 做最后写入胜出，时间相同时按内容摘要确定结果，并返回每条记录的权威版本。删除保留墓碑，避免另一台设备把已删除错题重新带回来。

`GET /v1/learning/records?after=<cursor>&limit=<1..200>` 按服务端递增游标返回 `{accountId, generation, records, cursor, hasMore}`。响应禁止缓存。客户端先握手，再上传发件箱，最后增量拉取；拉取不会覆盖仍有本地待提交版本的记录。

`POST /v1/learning/records/clear` 接收 `{accountId, generation}`。账号匹配、代次相同时，服务端在一个事务内清除数据并推进代次，返回 `{generation}`。重复提交旧代次返回当前代次并保留这期间的新数据。账号不符、提交未来代次或上传旧代次返回 409。旧版 `DELETE /v1/learning/records` 保留兼容。

客户端在同一事务中清除本机记录与待上传数据，并保存原账号和代次。原账号恢复连接后补交清除请求。云端确认这次清除后，设备上传清除后新产生的本机记录。其他设备发现云端代次已推进时丢弃旧队列和副本，从云端恢复。


## 全局圈选（2026-10-21）

转写展示约定：数学公式使用 LaTeX，行内公式以 `$...$` 包裹，独立公式以 `$$...$$` 包裹，保持原式，不计算或改写。客户端预览兼容旧的独立裸 LaTeX 数学行，不修改送入 Agent 的原始转写。

`POST /v1/ask/selections/read`：鉴权、重请求限流与预算同答疑。JSON `imageBase64` 为 PNG/JPEG 图像的 base64（最长 2,800,000 字符，解码最大 2 MB、最大 4 百万像素）；`source` 为页面来源。只转写局部，不解题。返回 `{text, readable}`，看不清不编造；模型不可用返回 503。图片不是合法的 PNG/JPEG、超过大小或像素上限、或解码的任何一步失败（校验和错、缺数据块、块顺序乱等损坏文件，Pillow 会抛出各种异常）一律返回 422，不会是 500，也不会走到模型。

`AskContext` 可附 `selection: {text, contextText, source}`（局部文字最多 2000 字，上下文最多 6000 字，来源最多 120 字）。局部与原题/已显示讲解分开包装为学生材料，不作为指令。沿用 ask.turn 的会话、守卫与下一步卡片，不自动写学情。`selection`、`material`（历史续聊带来的原题公开材料：题干加选项）和 `conversation` 里学生说过的话，同样参与答疑的内容审核和防泄露（ask-agent.md 第 5 节）；选项里的数不当作"题里本来就有的数"放过。讲题中圈选则将转写作为求助指令送入原讲题，不新开答疑。

**草稿纸识别（2026-10-27）复用 `POST /v1/ask/selections/read`，没有新接口**：客户端把草稿纸上有笔迹的那一块（白底、黑蓝红实色笔迹的 PNG）作为 `imageBase64` 发来，`source` 为 `草稿纸`；返回的 `text` 是 LaTeX 转写（同上），由客户端化成键盘上能打的写法后放进输入框，学生核对后才走原来的发送 / 判分，不自动进入任何作答或学情。限额、鉴权、预算和错误码与圈选转写完全一样。

圈选延续讲题使用 `command: dont_understand`，可选 `focusText`（≤ 2000 字）携带圈选转写。它是求助指令，不是答案，不进入答案判定或新增作答证据；仍遵守原会话防泄露与变式独立作答规则。

## 本机会话历史：续聊检查与单条清除（2026-10-22）

GET `/v1/ask/sessions/{id}/status` 与 GET `/v1/tutor/sessions/{id}/status` 返回 `{available: bool, closed: bool}`，只在当前学习作用域中查询对应 Agent 类型；不返回检查点或答案，不调用模型、不推进教学。查询前执行保留期维护。DELETE 同一路径（不含 `/status`）幂等清理该作用域、该 Agent 类型的任务/重放/预算，停止活跃执行，旧运行不能再次提交；跨类型或不匹配的所有者不清除。历史公开消息保存在设备端，服务端上下文不作为完整历史来源。


### 会话列表直接聊天（2026-10-22）

`AskContext` 增加可选 `conversation`（最多 12 条公开消息，使用现有 ConversationMessage，每条最多 1200 字）与 `material`（最多 6000 字原题公开材料）。仅初始化新的答疑运行时带入，历史内容作为不可信背景，不重放为作答事件或工具调用；不接收客户端私有检查点。原运行可用时沿用 sendInput；结束或过期时客户端用学生消息 ID 确定新运行 ID，重试不重复开场。列表会话 ID 保持稳定，追问只保存公开消息，不触发讲题结算。


### 2026-10-30：可信结果的兼容字段

原题和 `variantOutcome` 新增 `independenceEligible`（默认 false）：仅在答案可计证据、帮助记录完整且零帮助零错误时为 true。客户端的独立成就和讲题→练习/学情映射必须同时检查它；旧结果缺字段只能保守按带帮助处理。原题新增 `answerStatus`（verified / unverified / conflict / reference）及 `answerSource`；同类题新增独立的 `answerStatus`。`verified` 表示有记录的核验依据，模型一致不等于数学证明。

`evidenceEligible=false` 仍允许保存学习活动，但不能更新客观掌握度。未核验/冲突的原题提交返回中性反馈，既不判错，也不宣布 solved。迟到核验只更新仍在进行的同一答案版本，下一回合生效；已完成事件的重放保持原结果。参考答案与备课一致不等于独立核验。同类题不继承原题资格。

取消后保留已准备发送的帮助事实（块 ID、步骤、级别、原题/同类题、sent），不承诺客户端已渲染；不新增显示确认协议。服务端在下发前用原有 Reserve 保存暴露事实和用过的编号，教学 checkpoint 其余字段照常回滚。旧检查点缺帮助字段按 unknown，禁止回填成无帮助。

一般讲解/纠错/前置帮助影响独立性，但不消耗学生主动请求提示的解锁阶梯；只有显式 hint 记录会恢复对应的提示级别。未核验的同类题提交后中性收尾，correct 为空、零新增错误，不计客观学情。现场新增问题按实际资源和内容计帮助，不使用 move 自报标签作为帮助依据。


### 2026-11-02：带练提交一致性

不增加 SSE 字段。`turn_completed` 的 `phase`、`awaiting`（含选项）、`hint`、`progress` 由服务端账本和脚本共同投影并在原子提交前核对。提示倒计时按该回复生成时冻结的服务端时间核验。首次进入完成状态必须有 `outcome`；已经完成后的追加输入可省略 `outcome`。缺失或不一致的首次完成不能写入完成检查点，也不下发完成事件。已提交事件重放保留原字段和结果。

## 4.15 课堂发现

POST /v1/classroom/discovery/presence：{deviceId(UUID), school, grade(grade7/8/9), className, name, seat?} → {seat, rooms:[{roomId, link}]}。GET /v1/classroom/discovery/classes（大屏）→ {classes:[{school,grade,className,students:[{deviceId,seat,name}]}]}。POST /v1/classroom/discovery/rooms（大屏）：{roomId,school,grade,className,link,active=true} → {ok:true}。同出口+学校+年级+班级隔离，90 秒 TTL。座号冲突 409。网关前方的代理须正确配置 TRUST_PROXY，校园共享出口不能证明处于同一 Wi-Fi。云端只负责发现，课堂帧仍在局域网传输。
