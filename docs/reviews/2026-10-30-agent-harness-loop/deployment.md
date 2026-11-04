# 本轮安装与部署记录（2026-10-30）

已通过 Wi-Fi 向 iPad Air 5 覆盖安装 AI 学习机 **0.1.0（构建 2）**；设备安装清单已核对为构建 2。签名 Release 构建与 codesign 严格校验通过。未执行卸载或清空 App 数据。

客户端沿用现有配置：APP_ENV=dev、USE_MOCK=false、API_BASE_URL=http://192.168.111.106:8787。构建号通过命令行设置，pubspec.yaml 中的版本没有改动。

本机网关已优雅停止旧进程，并使用原有 .env、data 目录、端口和自动重载方式启动当前代码。现为一个重载管理进程（17269）和一个服务工作进程（17274），未扩为多 worker。启动完成，本机与局域网地址上的 /healthz 和 /v1/whoami 均返回 200。当前 SQLite quick_check 通过；重启前通过 SQLite 在线备份保留一致副本，存放在本机私有临时目录，未加入仓库。

首次安装因开发者镜像挂载/设备读取错误失败；刷新连接后重试成功。安装后自动启动被 iPad 锁屏拒绝（FBSOpenApplicationErrorDomain 7: Locked）。**因此只能确认安装成功，尚未确认 App 在真机启动，也未验证 iPad 发起的请求或完整教学会话。** 解锁后可直接打开「AI 学习机」。

这是现有 Mac 局域网环境的更新。使用时 Mac 需运行，iPad 需能访问该 Wi-Fi 网络。本次未调用付费模型，也未提交或推送代码。

机器可读结果、构建哈希和本地原始日志索引见 [部署验收记录](deployment-verification.json)。此前的 [实施验收](implementation.md) 描述编码阶段；本文件记录其后的安装部署状态。
