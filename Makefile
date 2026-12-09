# CI 与本地共用检查入口。只安装锁文件中的依赖，不部署、不调用真实模型。
SHELL := /bin/bash
FLUTTER ?= flutter
DART ?= dart
PYTHON ?= python3
UV ?= uv
NODE ?= node
NPM ?= npm
export PUB_HOSTED_URL ?= https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL ?= https://storage.flutter-io.cn

.PHONY: ci-toolchain ci-python-toolchain ci-tooling ci-pad ci-gateway ci-ink ci-generated ci-android ci-ios ci-ios-integration ci-image ci-node-toolchain ci-protocol ci-board lint-tools check-gateway check-protocol check-board hooks land

ci-toolchain:
	@set -o pipefail; $(FLUTTER) --version --machine | $(PYTHON) -c 'import json,sys; actual=json.load(sys.stdin)["frameworkVersion"]; sys.exit(0 if actual == "3.47.5" else "Expected Flutter 3.47.5, got " + actual)'

ci-python-toolchain:
	@set -o pipefail; $(UV) --version | $(PYTHON) -c 'import sys; actual=sys.stdin.read().split()[1]; sys.exit(0 if actual == "0.8.22" else "Expected uv 0.8.22, got " + actual)'

ci-tooling:
	$(PYTHON) -m unittest discover -s tools/ci -p 'test_*.py' -v

ci-pad: ci-toolchain
	cd apps/pad && $(FLUTTER) pub get --enforce-lockfile
	$(MAKE) -C apps/pad check FLUTTER="$(FLUTTER)" DART="$(DART)"

ci-gateway: ci-python-toolchain
	cd services/ai-gateway && $(UV) sync --frozen --python 3.12
	$(MAKE) check-gateway

lint-tools:
	cd services/ai-gateway && $(UV) run --frozen ruff check --config pyproject.toml ../../tools/ci
	cd services/ai-gateway && $(UV) run --frozen ruff format --check --config pyproject.toml ../../tools/ci

check-gateway: lint-tools
	cd services/ai-gateway && APP_ENV=dev AUTH_MODE=dev OCR_ENGINE=fake MODEL_LIGHT= MODEL_REASONING= MODEL_VISION= MODEL_VERIFY= $(UV) run --frozen make check

ci-ink: ci-toolchain
	cd packages/native_ink && $(FLUTTER) pub get --enforce-lockfile
	cd packages/native_ink && $(FLUTTER) analyze
	cd packages/native_ink && $(FLUTTER) test

ci-generated: ci-toolchain
	$(PYTHON) tools/ci/check_generated.py --project apps/pad --flutter "$(FLUTTER)" --dart "$(DART)"

ci-android: ci-toolchain
	cd apps/pad && $(FLUTTER) pub get --enforce-lockfile
	$(MAKE) -C apps/pad test-android
	cd apps/pad && $(FLUTTER) build apk --debug --no-pub

ci-ios: ci-toolchain
	cd apps/pad && $(FLUTTER) pub get --enforce-lockfile
	cd apps/pad && $(FLUTTER) build ios --simulator --debug --no-codesign --no-pub

ci-ios-integration: ci-toolchain
	@test -n "$(IOS_SIMULATOR_ID)" || { echo 'Set IOS_SIMULATOR_ID to an available iPad simulator.'; exit 1; }
	xcrun simctl bootstatus "$(IOS_SIMULATOR_ID)" -b
	cd apps/pad && $(FLUTTER) pub get --enforce-lockfile
	cd apps/pad && $(FLUTTER) test --no-pub integration_test -d "$(IOS_SIMULATOR_ID)"

ci-image:
	docker build -f services/ai-gateway/Dockerfile -t aiclass-gateway-ci .
	@container=$$(docker run -d -p 127.0.0.1::8787 aiclass-gateway-ci); \
	trap 'docker logs "$$container"; docker rm -f "$$container" >/dev/null' EXIT; \
	port=$$(docker port "$$container" 8787/tcp | sed 's/.*://'); \
	$(PYTHON) tools/ci/check_gateway.py "http://127.0.0.1:$$port"

# 课堂大屏（docs/classroom）：协议包两种语言 + 大屏端。Node 跑生成器和大屏端的检查，Dart 跑学生端模型的契约测试。
ci-node-toolchain:
	@$(NODE) -e 'const [a, b] = process.versions.node.split(".").map(Number); process.exit(a > 22 || (a === 22 && b >= 18) ? 0 : 1)' || { echo "Expected Node >= 22.18, got $$($(NODE) --version)"; exit 1; }

ci-protocol: ci-node-toolchain ci-toolchain
	cd packages/classroom-protocol/ts && $(NPM) ci
	$(MAKE) check-protocol

check-protocol:
	cd packages/classroom-protocol/ts && $(NPM) run check
	cd packages/classroom-protocol/dart && export PUB_HOSTED_URL=https://pub.dev && $(DART) pub get --enforce-lockfile && $(DART) analyze --fatal-infos && $(DART) test

ci-board: ci-node-toolchain
	cd apps/board && ELECTRON_SKIP_BINARY_DOWNLOAD=1 $(NPM) ci
	$(MAKE) check-board

check-board:
	cd apps/board && $(NPM) run check

hooks:
	git config core.hooksPath .githooks

land:
	sh tools/land.sh
