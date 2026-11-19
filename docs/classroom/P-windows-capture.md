# Windows 截图兼容

用户明确：课堂大屏同时维护 macOS、Windows 功能，即使当前没有 Windows 设备，也应实现 Windows 截图与构建入口；区分代码/构建验证和硬件实测，不能把“没有设备”当成不实现的理由。

交互和备题复用同一套 renderer、受信 IPC、保存和课堂发布。松手后按平台选择采集后端：macOS 保留 ScreenCaptureKit 的 sourceRect 与应用窗口排除；Windows 使用 Electron 已集成的 desktopCapturer 精确选择当前显示器，按实际返回图像尺寸裁剪。Windows 选区窗在首次显示前设置 setContentProtection(true)，每次恢复显示前重新应用，令其通过 Windows WDA_EXCLUDEFROMCAPTURE 排除于采集，保持遮罩与选框可见，不隐藏/重显、不额外引入运行时或原生模块 ABI。

无闪烁窗口排除要求 Windows 10 2004（19041）及以上，包括 Windows 11；老版本明确提示升级，不退回会把遮罩截图成黑块的模式。缩放按入口显示器的 size×scaleFactor 请求原像素大小，实际裁剪用返回图像尺寸；以 display_id 严格匹配，禁止退回主屏。选区只使用屏内百分比，多屏负坐标和不同 DPI 不混入物理图像坐标。取消/关闭后拒绝迟到结果，复用现有串行采集与备题持久化。

Windows 后端使用 Electron 的一次整屏采集再裁剪，受 API 能力限制；不会把整屏 PNG 发给界面或学生，只编码/保存选区。它比引入额外 GDI/WinRT 编译工具链更易维护，且保留现有 Electron 安全设置。未来若真实设备性能测量证明有必要，再替换为原生区域采集，接口和交互无需改变。

Windows 构建提供 x64、arm64 的 NSIS 安装包和目录包；macOS 原生辅助程序只进入 Mac 资源，Windows 不需要 Swift。CI 在 Windows runner 上检查和运行合成屏幕 E2E；本机可交叉生成 Windows 目录包，不把交叉打包成功称为 Windows 实机截图成功。

依据：[Electron setContentProtection](https://www.electronjs.org/docs/latest/api/browser-window/)、[Microsoft SetWindowDisplayAffinity](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-setwindowdisplayaffinity)、[Electron DesktopCapturerSource](https://www.electronjs.org/docs/latest/api/structures/desktop-capturer-source)。Windows DPI、多屏、触控、显卡驱动及远程桌面窗口排除仍需实机核验。

## 验证记录

- `npm run check`：29 个测试文件、259 项检查通过。新增 Windows 多 DPI、实际缩略图尺寸、负坐标副屏、来源丢失、保护失效、取消与旧系统拒绝测试；选区窗创建前/每次显示前应用系统排除的生命周期测试通过。
- 在 Mac 宿主的 Electron 测试进程内显式模拟 win32 路由，使用合成屏幕源验证整套截题及备题 E2E。检查进入时不采集、松手后一次采集、选区窗不隐藏、真实 PNG 裁剪尺寸/像素、四角/近全屏弹层、8 题限制、编辑/撤销、课前保存、进程重启恢复图片/答案/设置及课堂发布；禁止 Windows 路由执行 Mac 辅助程序。
- Mac 原采集分支的合成截图回归及 6 名模拟学生完整课堂 E2E 通过，无 renderer 错误。
- 交叉构建生成 Windows x64 目录包和 NSIS 安装包。已检查 PE x86-64 格式、应用 asar 包含 Windows 后端、不含 Mac Swift 辅助程序，且 Electron 安全开关已写入。安装包为未签名测试构建，位置 /tmp/aiclass-windows-x64-installer/AIClass-Setup-0.1.0-x64.exe。
- `.github/workflows/ci.yml` 增加 Windows runner 的检查、合成截图/备题 E2E 和安装包构建，YAML 已解析验证。当前会话未提交/推送或触发远端 CI，不能称为 Windows runner 已运行。
- 本机命令：`AICLASS_E2E_CAPTURE_PLATFORM=win32 npx tsx e2e/quick-capture.e2e.ts /tmp/aiclass-windows-capture`，以及同样方式运行 `e2e/prepared.e2e.ts`。模拟平台开关只在测试脚本内使用，生产应用没有新增平台覆盖环境变量。
- 当前没有 Windows 实机或虚拟机；没有验证真实 Windows 桌面采集、显示排除的合成效果、RDP、混合 DPI、触控及安装/卸载。合成源与交叉构建只证明代码路径和产物，不等于硬件验收。

补充：x64 和 ARM64 两套目录及 NSIS 安装包均已交叉构建成功，另生成自动选择 CPU 架构的组合安装包 `/tmp/aiclass-windows-dist/AIClass-Setup-0.1.0.exe`。两个应用可执行文件分别核对为 Windows PE x86-64、Aarch64；均包含 Windows 截图后端、不含 Mac 辅助程序，RunAsNode/NODE_OPTIONS/调试参数关闭以及 asar 完整性开关开启。构建未配置签名证书，以上均为未签名测试包。
