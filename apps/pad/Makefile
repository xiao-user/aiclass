# 常用命令。FLUTTER 默认使用 PATH 中的 flutter，可覆盖：make run FLUTTER=~/development/flutter/bin/flutter
FLUTTER ?= flutter
DART ?= dart
API_BASE_URL ?= http://localhost:8787
# 网关开了令牌校验（AUTH_MODE=token）时填：make run-remote API_BASE_URL=https://api.example.com API_TOKEN=...
API_TOKEN ?=
BUILD_NUMBER ?= $(shell git rev-list --count HEAD 2>/dev/null)
GIT_SHA ?= $(shell git rev-parse --short=8 HEAD 2>/dev/null)$(if $(shell git status --porcelain --untracked-files=no 2>/dev/null),-dirty)
APP_VERSION = $(shell sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
BUILD_INFO = --dart-define=APP_VERSION=$(APP_VERSION) $(if $(BUILD_NUMBER),--build-number=$(BUILD_NUMBER) --dart-define=BUILD_NUMBER=$(BUILD_NUMBER)) $(if $(GIT_SHA),--dart-define=GIT_SHA=$(GIT_SHA))
REMOTE = --dart-define=APP_ENV=dev --dart-define=USE_MOCK=false --dart-define=API_BASE_URL=$(API_BASE_URL) $(if $(API_TOKEN),--dart-define=API_TOKEN=$(API_TOKEN),)

.PHONY: setup gen watch l10n analyze test test-android format format-check check run run-remote build-ios build-info clean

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
	$(FLUTTER) run --dart-define=APP_ENV=dev $(BUILD_INFO)

run-remote:  ## 开发环境，连接真实 AI 网关（地址和令牌也可以在 App 的开发者选项里改）
	$(FLUTTER) run $(REMOTE) $(BUILD_INFO)

build-ios:  ## 真机 release 包，连真实网关：make build-ios API_BASE_URL=http://hongsegeming.local:8787
	$(FLUTTER) build ios --release $(REMOTE) $(BUILD_INFO) $(ARGS)

build-info:  ## 打印构建号和提交号参数，在不是 git 仓库的编译副本里编包时，从这里取了接在 flutter build 后面
	@echo $(BUILD_INFO)

clean:
	$(FLUTTER) clean
