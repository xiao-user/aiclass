# Agent/Harness 修复后的部署记录（2026-11-02）

当前状态：Mac 局域网后端已启动并通过健康检查；已通过 Wi-Fi 覆盖安装 iPad 版 0.1.0（构建 3），设备安装清单核对通过。启动被 iPadOS 签名/信任检查拒绝，待设备端信任或验证开发者证书后重试。

## 后端

- 沿用原配置及 `services/ai-gateway/data`，地址为 `http://192.168.111.106:8787`。
- 启动前对 2 个 SQLite 数据库作在线备份，每个备份的 `quick_check` 均为 `ok`。真实数据库副本仅存放于本机私有临时目录，未加入仓库。
- uvicorn 重载管理进程 76023；启动时服务工作进程 76028。`/healthz` 和 `/v1/whoami` 在回环地址及局域网地址均返回 200。
- 启动后的 115 个网关源文件哈希核对未变化；具体哈希与检查结果见 `deployment-state.json`。

## 客户端

- `make check` 退出码为 0；Flutter analyze 无问题，全部 2,455 项测试通过。
- Release 构建成功，版本 **0.1.0（构建 3）**，严格 codesign 校验通过。
- Bundle ID：`com.aiclass.aiclassPad`。
- 构建配置已核对：`APP_ENV=dev`、`USE_MOCK=false`、`API_BASE_URL=http://192.168.111.106:8787`、`APP_VERSION=0.1.0+3`。
- 安装包：`apps/pad/build/ios/iphoneos/Runner.app`。构建号通过命令行设置，没有改写 pubspec 版本。

## iPad 安装、启动与恢复

目标为已配对的 iPad Air（第 5 代），本轮设备详情确认通过 `localNetwork`、已连接的 TCP 隧道通信。首次设备查询因锁屏无法挂载开发者镜像。用户解锁后查询成功，覆盖安装退出码为 0，随后设备安装清单确认 `com.aiclass.aiclassPad` 为 **0.1.0、构建 3**（安装前为构建 2）。未卸载 App 或清空其数据。

安装后的启动命令失败：CoreDeviceError 10002、FBSOpenApplicationServiceErrorDomain 1、FBSOpenApplicationErrorDomain 3，原因分类为 `Security`。系统错误原文同时包含“签名无效、权限不足或描述文件尚未被用户明确信任”几种可能，不能单凭这条错误确定其一。

本机后续核验：严格 codesign 校验通过，签名 App ID 与团队匹配，iPad 在描述文件授权设备列表中，Developer Mode 为 enabled。描述文件有效期为 2026-11-02 03:57:42 UTC 至 2026-11-09 03:57:42 UTC（台北时间 11 月 9 日 11:57:42 到期）；开发证书到 2027-08-13 有效。以上检查未发现本机签名、有效期或设备授权问题，设备端信任状态仍待确认。

下一步由用户在 iPad 的“设置 → 通用 → VPN 与设备管理 → 开发者 App”中信任或验证本次开发证书，再重试启动。该步骤依据 Flutter 官方 iOS 设置文档的“Prepare the device”流程。原始系统错误及签名检查保存在本机私有日志目录，索引见 `deployment-state.json`。

本轮安装成功，但**尚未验证 App 启动、iPad 发起的网络请求或完整教学会话**。安装后的局域网后端健康与身份端点仍返回 200。

这是既有 Mac 局域网环境的部署，使用时 Mac 服务需保持运行，iPad 需能访问该局域网。本轮未调用付费模型，未进行真机完整教学会话验收。原始构建、签名、测试及设备查询日志的本机路径与哈希索引见 [部署状态](deployment-state.json)。
