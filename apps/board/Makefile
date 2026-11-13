# 大屏端（Electron + TypeScript）。本地和 CI 共用的入口。
NPM ?= npm

.PHONY: setup check dev

setup:  ## 装依赖；不下载 Electron 二进制（检查用不到）。要运行界面：node node_modules/electron/install.js
	ELECTRON_SKIP_BINARY_DOWNLOAD=1 $(NPM) ci

check:  ## 格式、lint、类型、构建、测试（含 Electron 安全规则）
	$(NPM) run check

dev:  ## 开发模式运行（需要 Electron 二进制）
	$(NPM) run dev
