# 常用命令。OCR=1 时安装识题引擎（PaddleOCR，约 1 GB）。
PORT ?= 8787
OCR ?=
EXTRAS := $(if $(OCR),--extra ocr,)

.PHONY: setup dev test lint format check eval eval-tutor eval-ask review docker-build backup restore-check report

setup:  ## 安装依赖
	uv sync $(EXTRAS)

dev:  ## 本地启动（代码改动自动重载）
	uv run uvicorn aigateway.main:create_app --factory --reload --host 0.0.0.0 --port $(PORT)

test:
	uv run pytest -q

lint:
	uv run ruff check src tests
	uv run ruff format --check src tests

format:
	uv run ruff check --fix src tests
	uv run ruff format src tests

check: lint test  ## 提交前检查

eval:  ## AI 质量评测（用 .env 里的真实模型，会花钱）：make eval ARGS="--suite solve plan --limit 60"
	uv run python -m aigateway.evals $(ARGS)

review:  ## 看最近的人工复核队列（AI 没把握、和题库答案对不上的题）
	@uv run python -c "import json,sys,pathlib; p=pathlib.Path('data/review/review.jsonl'); [print(json.dumps(json.loads(l),ensure_ascii=False)) for l in (p.read_text().splitlines()[-20:] if p.exists() else [])]"

backup:  ## 立刻备份一次学习数据（DATA_DIR → BACKUP_DIR）；网关在跑时会每天自动备份
	uv run python -m aigateway.ops.backup now

restore-check:  ## 把最新的备份还原到临时目录、逐库校验、和现在的数据对行数（不碰正在用的数据）
	uv run python -m aigateway.ops.backup check

report:  ## 生成用量、花费与延迟看板：make report ARGS="--days 30"，写到 DATA_DIR/reports/usage.html
	uv run python -m aigateway.ops.report $(ARGS)

docker-build:  ## 构建部署用的镜像（上下文是仓库根目录）；OCR=1 同时装 PaddleOCR
	docker build -f Dockerfile -t aiclass-gateway $(if $(OCR),--build-arg OCR=1,) ../..

eval-tutor:  ## Synthetic multi-turn tutor evaluation (uses configured models)
	uv run python -m aigateway.evals.tutor $(ARGS)

eval-ask:  ## 答疑评测：模拟学生 + 真实模型（每个场景 2 次）：make eval-ask ARGS="--runs 2"
	uv run python -m aigateway.evals.ask $(ARGS)
