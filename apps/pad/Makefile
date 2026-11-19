# 常用命令。FLUTTER 默认使用 PATH 中的 flutter，可覆盖：make run FLUTTER=~/development/flutter/bin/flutter
FLUTTER ?= flutter
DART ?= dart
API_BASE_URL ?= http://localhost:8787
# 网关开了令牌校验（AUTH_MODE=token）时填：make run-remote API_BASE_URL=https://api.example.com API_TOKEN=...
API_TOKEN ?=

.PHONY: setup gen watch l10n analyze test test-android format format-check check run run-remote clean

setup:  ## 安装依赖并生成代码
	$(FLUTTER) pub get
	$(MAKE) gen

gen:  ## 生成 freezed / json 代码
	$(DART) run build_runner build

watch:  ## 持续生成代码
	$(DART) run build_runner watch

l10n:  ## 根据 ARB 生成多语言代码
	$(FLUTTER) gen-l10n

analyze:
	$(FLUTTER) analyze

test:
	$(FLUTTER) test

test-android:  ## 安卓原生单元测试（Kotlin），需要 Android SDK；改了 android/ 下的代码后运行
	cd android && ./gradlew :app:testDebugUnitTest

format:
	$(DART) format lib test

format-check:
	$(DART) format --output=none --set-exit-if-changed lib test

check: format-check analyze test  ## 提交前检查

run:  ## 开发环境，使用模拟服务
	$(FLUTTER) run --dart-define=APP_ENV=dev

run-remote:  ## 开发环境，连接真实 AI 网关（地址和令牌也可以在 App 的开发者选项里改）
	$(FLUTTER) run --dart-define=APP_ENV=dev --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=$(API_BASE_URL) $(if $(API_TOKEN),--dart-define=API_TOKEN=$(API_TOKEN),)

clean:
	$(FLUTTER) clean
