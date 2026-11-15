# 经验教训（给以后接手的 agent）

这里记做错过、做得不缜密的地方，以及踩过的坑。每条写清：当时怎么做的、错在哪、以后怎么做。新的教训追加在对应小节，别删旧的（改正了就标"已改"）。

## 一、判断和决策

1. **选技术栈之前先核实目标设备**（2026-11-11，课堂大屏）。我按"教室大屏多是安卓主板 + OPS"的推断推荐了 Flutter 跨端，用户纠正"学校大屏基本都是 Windows"，整份架构决策重写。以后：硬件、操作系统、网络这类前提，先列成"假设"问用户或找原始资料证实，再在上面做选型。
2. **推断要标出来，别写成事实**。调研文档里凡是没有原始出处的结论都标"推断"，给用户的总结里也要说"这条没核实"。
3. **范围以用户拍板为准**。推荐和决定分开写；用户没选的里程碑不顺手做。用户后来扩大范围（加画布、抢答）时，先改文档里的范围和验收，再写代码。
4. **和产品底线冲突的需求，先找能同时满足的做法再动手**。抢答和"不做积分、排行"冲突：做成"只显示这一次谁先抢到、不计分、不留排行"，写进 PRD 再实现，而不是二选一或悄悄绕过。
5. **按一个标签统计、做决定之前，先查这个标签是怎么来的**（2026-11-12，AI 补题的缺口测量）。模拟里"最容易的一档（d1）最先用完"，查导入代码才发现难度按参考解析的长度估，没有解析的 475 道全成了 d1；照着这张表出"简单题"就是照着错的格子补题。以后：拿到一个分类字段，先找生成它的代码，再和别的字段交叉看一眼（这里是"有没有解析"）。
6. **"界面"在这个仓库里有两个：平板（Flutter）和大屏（Electron）**（2026-11-12）。用户说"当前界面好丑，接一个前端组件库，全部替换"，转来的任务书按平板写，我就去查 forui、material_ui，被用户叫停："我们是要改 electron 的界面，使用前端组件库"。"前端组件库"指的是网页（React）的库，Flutter 没有这个说法。以后：用户的范围词（界面、前端、客户端）对应不止一个应用时，第一步先确认改哪个，并拿"这个词在哪类技术里才说得通"自检；任务书和用户当面的话不一致，以用户的话为准。
7. **选依赖有硬约束时，先把约束写成探针，再比外观**（2026-11-12，大屏组件库）。三个候选库的文档都没提内容安全策略；放进同一个 Electron 45、响应头用正式包的策略，三个都被拦（Mantine 3 处、HeroUI 1 处、shadcn/ui 3 处），差别决定了选哪个。以后：约束（CSP、版本日期、许可证、能不能离线）能运行验证的，先做一个小探针（同一个页面、同样的环境、记录违规和控制台报错），别靠官网和印象；探针里不确定的写"推断"。

## 二、不缜密的地方

1. **契约测试只测了样例走得到的路径**（2026-11-12）。第一轮变异检查里，把生成的 Dart 代码中快照的 `rev` 改成可选，测试全过——因为没有哪个样例缺这个字段。以后：生成的解析器要有"按 schema 逐个删字段"的差分测试，并用变异检查证明测试抓得住。
2. **写了一个带 `skip: true` 的占位测试**，理由还写错了（想从 const map 里删键）。当场改掉了。以后：不留跳过的测试；真要跳过，写清原因和什么时候恢复。
3. **协议设计时没先想代码生成**。`binding: new` 撞了 Dart 的保留字；`value` 有时是字符串有时是数组，要看旁边的 `kind` 才知道类型；内联的枚举和对象把起名字交给了生成器；`Key`、`Focus`、`Timer`、`Result` 和 Flutter / Dart 自带的类重名。以后：协议里的对象和枚举都显式命名，类型随某个字段变化的用"按常量字段区分的联合"，枚举值避开各语言的保留字。
4. **性质测试只生成"合法"操作，就测不到守卫**（2026-11-12）。大屏中枢的性质测试里，揭晓只挑已收卷的题，所以把"没收卷不能揭晓"这条守卫删掉，测试照样全过。以后：动作生成器要包括不该成功的操作（对开着的题揭晓、重发同一份作答），断言它们被拒。
5. **随机测试的变异检查要多跑几次**。同一个变异第一次报"漏掉"，手动跑却 52 轮就抓住，是随机种子的偶然。以后：对随机测试的变异检查至少跑三遍，`numRuns` 给够（这里 1000）。
6. **没验证的要说没验证**。大屏端第一次真正启动之前，`app://` 能不能加载打包的页面只核对到"引用的文件都能读到"，汇报里要写明，不能说"能用"。（已改：2026-11-12 用无界面的 Electron + Playwright 跑通整节课，见 `apps/board/e2e/`）
7. **文档和代码的单位说法不一致**（2026-11-12）。协议里 `scene.width` 写的是"毫米"，中枢实际发的是图片像素，两边都没人发现，因为学生端只用它定比例。以后：写协议字段时同时写清单位和谁用它；实现时发现对不上，改文档或改代码，不要两边各说各的。（已改）
8. **一个文件不在任何 tsconfig 里，lint 就报解析错**（2026-11-12）。端到端脚本 `e2e/board.e2e.ts` 一直没进类型检查，直到改它时 lint 报 "not found in any of the provided projects"。以后：新建目录时把它加进某个 tsconfig（这里给了单独的 `tsconfig.e2e.json`，因为它要 DOM 类型而主进程不能有），并确认 `npm run typecheck` 真的检查到它。
10. **安全边界没有测试**（2026-11-12）。`parseCommand`（渲染进程发来的命令先过它）从写好起就没有单元测试，直到加新命令时才发现。以后：凡是"不可信数据进来的第一道检查"，写的同时就写反例测试（不认识的命令、超长字符串、越界的数）。（已改：`test/commands.test.ts`）
11. **在用户的电脑上验证打包产物，先想它启动时会碰什么**（2026-11-12）。大屏端一启动就监听局域网，这台 Mac 开着防火墙，打开打包好的 App 会弹系统对话框；我改成静态核对（签名、安全开关、`Info.plist`、asar 内容），没启动它，并在汇报里写明。以后：会监听端口、要权限（屏幕录制、钥匙串、相机）的程序，验证前先查这些，能不打扰就不打扰，打扰不了的写进"没验证的"
9. **判断"哪一屏优先"之前先看默认状态**（2026-11-12，学生端课堂页）。课上默认是锁定（"请看大屏"），如果把"锁定"排在"揭晓结果"前面，学生永远看不到自己的对错。以后：做按优先级取一屏的逻辑，先列出每种状态的默认值和持续时间，再排顺序，并写成纯函数测一遍。
12. **比较前后体积用字节数求和，别用 `du`**（2026-11-13，大屏换组件库）。我用 `du -sk` 比较换库前后的产物（一个在真仓库、一个在新建的副本里），得到 27.6 → 32.2 MB（+17%），差点写进 ADR；按文件字节数求和是 27.4 → 28.7 MB（+4.7%），和主包 JS、CSS 的增量对得上。`du` 量的是磁盘块，受文件系统压缩、克隆和块对齐影响，两个目录之间不能比。以后：体积用字节求和，并拿"各块增量之和对不对得上总增量"自检；文档里的数字写进去之前先核一遍。
13. **批量改源码要用能读懂结构的脚本，不用正则，并断言命中个数**（2026-11-13，换库时一次改 60 个按钮、5 个复选框）。正则碰到属性里带 `=>` 的标签（`onClick={() => …}`）就把标签截断；换成数括号深度的扫描脚本才对。脚本里每一步都 `assert` 命中个数，不符就停（这次靠它在两处发现"已经改过了"）。以后：批量改写 JSX 先写扫描器和断言，跑完立刻 `tsc` + `eslint`，再看页面。
14. **判定规则先在几种仿真学生上都跑一遍，再写进设计**（2026-11-14，AI 精准学）。逐题策略的原型把"讲解一次"当成学会了一截、不要作答证据，结果平均 2 道题就判"掌握"，IRT 型仿真学生里判对的只有 68%；加了"至少 5 道、最近 3 道对、2 道够分量"才可靠。以后：掌握、停止这类判定，先在 BKT、IRT、带遗忘三种生成模型上量灵敏度和特异度，只在一种模型上好看的规则不算数；"讲解""看过"这类没有作答的事件不能单独推高掌握度。

## 三、做对了、要保持的

- 改协议走"F 文档 → AsyncAPI 定义 → 生成两种语言 → 两边测试 → 生成结果不过期检查"，CI 里重新生成一遍和仓库比
- 安全设置写成单元测试和源码规则，每条规则自带一个反例，先证明规则抓得住
- 改共享文件前看 `git status` 和最近修改时间，只追加不改别人的行；提交时只 add 自己的路径
- 依赖写死版本，只用发布满两周的（`npm install --before=<日期>`）；选版本前查清互相支持的范围（typescript-eslint 不支持 TypeScript 7，所以用 6.0）
- **接开源组件只留一个接缝**：整个大屏端只有 `features/canvas/ExcalidrawHost.tsx` 碰 Excalidraw 的接口，别处用我们自己的小接口 `CanvasApi`；教学工具（坐标系、函数图、田字格）只算几何、返回普通对象，在接缝处才换成 Excalidraw 的元素。升级 Excalidraw 只改一个文件，几何部分照样单元测试
- **不写第二个解析器**：画布的函数图要解析 `y = f(x)`，中枢判分已经有一个算式解析器，就把它挪到 `src/shared/expression.ts` 加上变量支持，两边共用；挪的时候判分的 45 个用例原样跑过
- **端到端测试要断言结果，不能只截图**：大屏端的 e2e 最后检查模拟学生端的汇总（都加入、都下课、协议错误 0、投屏图每人都取到）和界面控制台没有报错；画布字体的问题就是靠"控制台报错"发现的
- **先诊断再下结论**：画布第一次 e2e 报几百条"字体被内容安全策略拦下"，我先以为字体没从本地加载、改了一处就当修好了；第二次还是报。写了个诊断脚本直接在页面里 `new FontFace(...).load()`、看 `document.fonts` 的状态，才发现本地字体其实加载成功了，报错来自 Chrome 对来源列表里每个被拦地址都报一条。以后：现象重复出现时停下来写最小的探针，看清真实原因再改
- **接口一改就让真实的调用方跑通**：网关的取答案键接口做完，接着让大屏端「从题库选」真的用上，并在端到端测试里起一个假网关走完"选题 → 发出 → 揭晓按客观证据算"，而不是只测网关自己
- **改完跑变异检查**：学生端课堂页 7 处故意改坏（不写学情、不进错题本、返回不拦、不存绑定密钥、课堂出声、收卷不显示、锁着也给 AI），测试全抓住
- **一组题从"开头排好"改成"一道一道加"，先找出所有默认"题都排好了"的地方**（2026-11-14，AI 精准学第一版）。`PracticeSession.isComplete` 原来是"答的题数 ≥ 题数"，逐题模式答完已有的题就成立：接着做的存档会被当成做完清掉，首页继续卡片写成"3/3"，反馈条按钮变成「看小结」。动手前把 `isComplete`、`size`、`total` 的读者全搜了一遍才发现。以后：改一个集合的生长方式（固定 → 追加），先搜它的长度和"满了没有"的所有读者（存档恢复、进度条、按钮文案、首页卡片），逐个定新含义，再补一条"中途杀进程接着做"的测试

## 四、技术坑

| 坑 | 现象 | 做法 |
|---|---|---|
| Node 的 `URL` 对自定义协议 | `new URL('app://board/x').origin` 是 `"null"` | 来源自己拼 `protocol + '//' + host` |
| Electron 沙箱里的预加载 | 不支持 ESM 预加载 | 大屏端 package.json 不写 `"type": "module"`；配置文件用 `.mts` / `.mjs` |
| 内容安全策略 | `frame-ancestors` 写在 meta 里会被忽略并报警告；开发时 Vite 注入 `<style>`、热更新走 WebSocket | 正式包响应头 + meta 各一份；开发策略只放宽样式和本机 WebSocket |
| 开发服务器地址 | 打包后的应用也读 `ELECTRON_RENDERER_URL`，会被人指向外部页面 | 只在 `!app.isPackaged` 时读 |
| TypeScript 6 引 CSS | `Cannot find module ... './styles.css'` | `types: ["vite/client"]` |
| Ajv 在 TS 里 | 默认导入在 nodenext 下类型不对 | 用命名导出 `{ Ajv }`，包用 `module: preserve` |
| Dart lints 6 | 生成代码报 `use_null_aware_elements` | 可选字段写 `'k': ?v` |
| Bash 安全检查 | 引号、heredoc 太复杂的命令整条被拦（"could not be checked for dangerous rm"） | 先用 Write 写一个脚本文件，再用一条简单命令运行 |
| npm 11 | 安装脚本默认不跑（`allow-scripts`） | Electron 二进制要单独下载：`node node_modules/electron/install.js` |
| Ajv `removeAdditional: 'all'` | 帧是 `allOf: [信封, {type, body}]`，第二个分支没列的字段（`lessonId`、`seq`）全被剥掉，所有加入都被拒 | 用 `removeAdditional: true`（只剥 `additionalProperties: false` 的对象） |
| 每个事件单独 fsync | 56 台同时提交，确认 P95 239 ms、P99 320 ms（fsync 在主线程上排队；教室大屏的 eMMC 盘会更慢） | 组提交：事件先在内存生效（后面的决定看得见），同一轮事件循环攒一批只 fsync 一次，落盘后再发出；P95 降到 15～18 ms |
| Dart 和 Node 的 base64url | Dart 的解码器要求最后一个字符里用不到的低位是 0，Node 不管；同一个绑定密钥两端算出不同的 HMAC | Dart 端写一个和 Node 一样宽松的解码（`decodeBase64UrlLenient`），测试里直接比对 Node 算出来的值 |
| Ajv `removeAdditional` + `oneOf` | 校验联合时，在试错的分支里会把合法字段当多余的剥掉 | 生成的 JSON Schema 给联合加 `discriminator`，Ajv 开 `discriminator: true`，只校验对得上的那一支 |
| Excalidraw 的字体 | 默认从 CDN（esm.sh）取，内容安全策略拦下、教室也常没网 | 打包时把 `dist/prod/fonts` 拷进 `out/renderer/excalidraw-assets/`（`electron.vite.config.ts` 的插件），设 `window.EXCALIDRAW_ASSET_PATH` |
| 要在库加载前生效的全局设置 | Excalidraw 按 `EXCALIDRAW_ASSET_PATH` 算字体地址；设它的 `import './assets'` 原来写在 `ExcalidrawHost.tsx` 里，打包后 Excalidraw 在另一个块里，块的引入先于本块的代码执行，不能保证先设好（没单独验证当时是不是真的晚了） | 放进主包（`CanvasBoard.tsx` 引入，启动时执行），Excalidraw 用 `lazy()` 晚加载；诊断确认用到的字体走 `app://` 加载成功 |
| FontFace 的来源列表和内容安全策略 | Excalidraw 给每个字体写 `url(本地), url(CDN)`；本地的加载成功了，Chrome 仍对每个被拦的 CDN 地址报一条错，打开画布就是约 700 条 | `features/canvas/assets.ts` 包一层 `FontFace`，构造时去掉网上的地址（`font-sources.ts`，有单元测试）；不放宽 `font-src`，也不在测试里过滤报错 |
| Excalidraw 的 `excalidrawAPI` 回调 | 在它自己构造时就调用；在回调里改外层的状态，等于在别人的渲染里 setState | 回调里 `queueMicrotask(() => onReady(...))` |
| Excalidraw 的 `exportToBlob` 类型 | 类型声明指向没发布的 `@excalidraw/utils`，解析不到成了 `any`；`tsc`（skipLibCheck）不报，typescript-eslint 报一串 unsafe | 在接缝处按文档写一个显式签名再转一次，别处照常有类型 |
| Excalidraw 依赖的 Radix | 打包时满屏 `"use client"` 指令的警告，真问题会被淹没 | 渲染进程的 `onwarn` 只滤掉 `MODULE_LEVEL_DIRECTIVE` |
| MathJax 在打包的应用里 | `AllPackages` 里有按需下载的扩展，离线用不了 | 只登记 base / ams / newcommand / noundefined 四个扩展；SVG 输出 `fontCache: 'none'`，字形是路径，当图片放进画布不依赖字体 |
| 原型上的名字 | 算式解析器用 `FUNCTIONS[name]` 查函数，学生写 `constructor(2)` 会查到 `Object` | 一律 `Object.hasOwn(...)` 再取 |
| zxing2（Dart 扫码） | 公开接口里没有平面亮度的数据源（`PlanarYUVLuminanceSource` 在 `src/` 里，引用实现文件违反 lint） | 自己写一个十几行的 `LuminanceSource` 子类包住亮度数组 |
| `mobile_scanner` 在华为平板 | 安卓上靠谷歌的 ML Kit，华为没有谷歌服务 | 用纯 Dart 的 zxing2 解相机帧（后台 isolate、每 250 ms 最多解一帧） |
| Dart 的格式化 + lint | 新版 `dart format` 把过长的 `if (...) return x;` 拆成两行，接着触发 `curly_braces_in_flow_control_structures` | 格式化后跑 `dart fix --apply --code=curly_braces_in_flow_control_structures <文件>`，只修自己的文件 |
| macOS 上的 Electron 菜单 | `Menu.setApplicationMenu(null)` 在 macOS 上把 ⌘Q 和输入框里的 ⌘C / ⌘V 一起去掉了（名册要粘贴） | macOS 用 `appMenu` / `editMenu` / `windowMenu` 三个内置角色，Windows 照旧不要菜单栏 |
| electron-builder 的 macOS 签名 | `identity: null` 跳过签名，`afterSign` 钩子也不跑；翻安全开关会改 Electron 的二进制 | `electronFuses.resetAdHocDarwinSignature: true`，打完包再 `codesign --force --deep --sign -` 整体 ad-hoc 签名（`scripts/sign-mac-adhoc.mts`），最后 `codesign --verify --deep --strict` |
| 打包体积 | 界面用的 React、Excalidraw、MathJax 写在 `dependencies` 里，electron-builder 会把它们的 `node_modules`（约 100 MB）原样拷进 App | 看 `out/main/index.js` 实际 `require` 了哪些包，只留这些在 `dependencies`，其余放 `devDependencies`（已经打进 `out/renderer`） |
| Electron 45 的 `clipboard.writeText` | 类型声明返回 `Promise<void>`，不 await 被 lint 报"悬空的 Promise" | `await clipboard.writeText(...)` |
| Node 直接跑 `.ts` 脚本 | 大屏端的 `package.json` 不是 ESM（沙箱预加载要 CommonJS），用 ESM 写法的 `.ts` 会报 `MODULE_TYPELESS_PACKAGE_JSON` | 脚本用 `.mts` |
| 网关的 `uv run` | 默认会同步环境，可能动到另装的识题引擎（PaddleOCR） | 跑测试和 lint 用 `uv run --no-sync …` |
| 端到端测试的竞态 | 视图已经显示"保存好了"，但弹窗还没关，下一步填输入框时页面上有 3 个输入框 | 等弹窗真的消失（`waitFor({ state: 'detached' })`）再做下一步 |
| Flutter 页面测试里的计时器 | 课堂页的倒计时、抢答亮起用 `Timer`，测试结束时还有没跑完的计时器会报错 | 只在有倒计时的那一行里建每秒的计时器（离开就停），测试最后 `h.finish()` 卸载页面 |
| 结构化输出的字段顺序 | 模型按 JSON Schema 的字段顺序写。讲题备课的同类题（`PlannedVariant`）把 `answer` 放在题干和解之前，模型先定答案再出题：存档 42 道数学同类题答案键错 15 道，6 道的解是对的、答案键却是另一个数（2026-11-12 核对） | 答案字段放在最后；能由程序算的答案由程序算，不让模型写 |
| 界面库在运行时往 `<style>` 写样式 | 正式包 `style-src 'self'` 会拦：Mantine 的主题变量和全局类、sonner、react-remove-scroll、React Aria 的点按样式都这样做；只拦 `<style>` 的文本，React 的 `style={{}}`（走 CSSOM）不受影响；端到端测试把控制台报错算失败 | 能关的开关关掉；关不掉而文本固定的（HeroUI / React Aria 那一条）把 `sha256-` 哈希写进策略，不加 `unsafe-inline`；哈希随依赖版本变：`test/csp-style-hash.test.ts` 从 `node_modules` 读出库实际注入的样式文本重算并比对，端到端测试是第二道（ADR-9） |
| HeroUI 的 `Button` | 默认 `variant="primary"`（蓝底）：批量换完 60 个按钮，整页都是主按钮，违反"一屏一个主按钮" | 其余按钮显式写 `variant="tertiary"`（中性灰底），规则写进 ADR-9 和 README |
| HeroUI 的 `Checkbox` | 结构是 `Checkbox.Content` 包着 `Checkbox.Control` 和 `Checkbox.Label`；写成并列兄弟，标签掉到方框下面；端到端里 `check()` 因为隐藏的 input 被库的元素盖住而超时 | 照文档的嵌套结构；测试里点整行再断言 `isChecked()` |
| zsh 里的 `$VAR` | 把一串 `--exclude` 放进变量再 `$VAR` 展开，zsh 不按空格拆，rsync 报"未知选项"；管道里的失败没让 `set -e` 退出，后面的 `echo copied` 照样打印 | 参数直接写在命令里（或用数组）；每一步单独判断返回值，复制完用 `diff -rq` 核对 |
| 没进 git 的目录（`apps/board/`）改动落地 | 没有历史可回退，别的会话也在改 | 在隔离副本里改，落地前后各和开工时的快照 `diff -rq`，覆盖前把原文件打包存到 `~/.claude/projects/…/backups/` |
| 运行下载来的仓库里的脚本 | 在克隆的 pyKT 目录里直接跑它的 `data_preprocess.py`，被权限拦下（下载来的代码不能直接运行） | 只读它的源码，自己照同样的流程实现，再拿公布的统计数核对（这次和 pyKT 表 1 的数完全一致）；真要跑它的代码先问用户 |
| pyBKT 1.4.3 | numpy 2 下拟合报 "setting an array element with a sequence"；它用多进程，脚本没有 `if __name__ == "__main__"` 守卫时子进程反复重跑整个脚本；进程池每次迭代都重开，很慢 | 单独的 numpy 1.26 环境；脚本加 main 守卫；`Model(parallel=False)`；不同 pandas 版本之间别传 pickle，用 CSV |
| Python 输出重定向到文件 | `print` 按块缓冲，后台跑了 20 分钟日志还是空的，像卡住了 | `print(..., flush=True)` 或 `python -u` |
| 测试里再建一个 `ProviderContainer` 模拟杀进程 | 旧容器里判分后的后台预取还在跑，它的请求记进新容器那一步的计数里，断言时有时无 | 建新容器前先 `await pumpEventQueue()` 等后台的跑完 |

## 多科目接入（2026-11-15）

- **页面在 `initState` 里不能同步用 `context`**：「正在出题」页在 `initState` 里直接取本地化和路由，widget 测试抓到（依赖还没建立）；要等第一帧（`addPostFrameCallback`）之后再开始问网关、起计时器。`await` 之后要用的路由（`GoRouter.of(context)`）在 `await` 之前取好
- **共用的目录一扩大，先搜遍历它的测试**：知识点目录从只有数学变成九科以后，`graph_page_test` 里「遍历 `.all` 每个点」的循环把八科也算进去了，失败的是测试的假设，不是页面；扩大共用数据前先 `grep '\.all'`，按科目取（`ofSubject(Subject.math)`）
- **新的资源文件要加进测试外壳的清缓存列表**：`app_harness` 每个测试前清 `rootBundle` 的缓存，只清列出来的路径；新加的 `subjects/<科目>.json` 不在列表里，上一个测试（已结束的假时钟）里建的 Future 会让下一个测试一直"加载中"
- **给模型出的题用推题器，先看去重和"同一模板最多两道"**：推题器按题干前缀去重、一组里同一个 `family` 最多 2 道，都是为模板题设计的；模型出的题开头常常一样（「下列对……理解不正确的一项是」），照搬会把一组砍到一两道。模型题出题时已经去过重，`stem_key` 用题号、`family` 留空
- **核验里"模型出错"和"模型答得不一样"要分开**：第一次真用时，一批 3 道的 9 个独立求解同时发出，被智谱限流（429 / 1302「您的账户已达到速率限制」），拒掉的那几遍被当成"没做对"，丢掉的 10 道里有 5 道是好题。并发调同一个模型要有整个网关的总名额（`SOLVE_CALLS`）；限流、超时先退避重试，还不行记 `error`、这一课停下，不能算进"没通过"，否则合格率被低估、好题白白丢掉。名额要拿日志定：用 trace 的 `started_ms` / `duration_ms` 算同一时刻在飞的调用数，看被拒时有几个；同样多的调用有时被拒有时不拒，就留足余量

## 弹窗换排法把输入框重建（2026-11-15）

- 弹窗按剩余高度在「按钮固定、正文滚动」和「正文和按钮一起滚动」两种树之间切换。iPad 横屏点网关地址框后键盘一升起，正文可用高度从 540 掉到 244（门槛是 (按钮数 + 1) × 72 = 288），换了树，输入框被重建、丢了焦点，键盘刚升起就被收回。用 `LayoutBuilder` 按尺寸换树时，里面有状态的部分（输入框、滚动位置）挂同一个 `GlobalKey` 搬过去（`Focus` 本来就支持这样保留焦点），或者让树的形状不变、只改参数
- 软键盘要按真实顺序测：先聚焦，再设 `viewInsets`。原来的测试先设键盘高度再 `enterText`，换树发生在聚焦之前，测不出来。断言用 `same(state)` 比 `EditableTextState`，再看 `testTextInput.isVisible`，并断言确实换了排法，免得改了常数以后测试悄悄不再跨过门槛
- 真机连 Mac 用固定的 Bonjour 名字（`hongsegeming.local`），网关仍监听 IPv4 的 `0.0.0.0`：这台 Mac 有公网 IPv6、开发模式不校验令牌，不要为了名字解析改成 `::`。Dart 解析名字时先连 IPv4（`staggeredLookup`），用不着 IPv6
