# 课堂大屏

教师端使用 Electron、React 和 shadcn/ui，支持 macOS 和 Windows。Flutter 学生端扫码连接大屏的本地中枢。两端使用同一个课堂协议。启动和打包见[大屏端 README](../../apps/board/README.md)，界面见[大屏设计](../../DESIGN.md)。

## 课堂流程

- 应用恢复未结束的课堂，否则启动时开课。课堂结束后可从题组选择「上课并开始练习」。
- 「练习」首页直接读取已保存的题组。进入「编辑题目」可添加题库、截图和线下教案题，完成编辑后回到题组预览。「开始练习」使用预览中的题组名称和题目创建本次练习。
- 截图先在桌面选区，松手后显示题目设置。后台完成图片采集和保存后才允许添加。macOS 使用 ScreenCaptureKit，Windows 使用 Electron 桌面采集。详见 [Windows 截图](P-windows-capture.md)。
- 「截图添加」提供单题截图、同图多题和线下教案。同图多题共用一张截图，线下教案只填原题号、题型和答案。两者都可按原题号下发和统计，截图结束后可回到题组预览。
- 有练习进行时，「练习」打开作答进度，收卷后直接显示本次统计。统计页可讲解题目或返回题组，已保存的练习记录保留发布时的题目名称与内容。
- 作答统计区分已判定、未提交、未判定、迟交及作废。正确率以已判定作答为分母，学生名单默认匿名。见[统计口径](R-exercise-statistics.md)。
- 连接课堂网关后，已下发的练习、截图和作答记录会自动归档至网关的 `DATA_DIR/classroom/exercises.sqlite3`。从「练习 → 查看历史」打开。断网期间课堂照常运行，恢复连接后自动补传。
  历史归档沿用 `/v1/classroom/archives`，旧版无 `schemaVersion` 的记录按 v1 读取。归档格式定义在 [网关归档契约](../../services/ai-gateway/src/aigateway/classroom/archive_contract.py)，修改后用 `archive_schema()` 更新大屏的 `archive-v1.schema.json`。网关测试会检查两者是否一致。

## 窗口

控制条与课堂、练习、计时和画布共存。点击工具先打开或聚焦其窗口，再次点击当前工具才收起。收起不结束课堂或计时。控制条和独立内容窗口使用原生阴影，窗体按内容决定尺寸。深浅色切换同步到原生窗口底色，避免缩窗时露出不同颜色。

常驻把手负责移动控制条，按钮长按排序。折叠时隐藏项须退出 Electron 的拖拽命中区域。收放状态及时传给界面，避免旧内容与新的原生窗口尺寸错位。投到平板采集控制条所在显示器。

## 深入阅读

- [课堂协议](F-protocol.md)与[协议生成](../../packages/classroom-protocol/README.md)
- [架构决策](E-adr.md)、[课堂需求](D-prd.md)、[备课与持久化](Q-preparation-folders.md)
- [课堂旅程](C-classroom-flow.md)、[实施记录](I-plan-m1-m2.md)
- [原始材料](A-sources.md)、[实地验证方案](A2-field-kit.md)、[竞品对照](B-competitors.md)、[风险与验证](H-risks-validation.md)、[数据合规](G-compliance.md)
