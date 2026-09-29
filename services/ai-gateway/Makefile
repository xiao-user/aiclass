# 常用命令。OCR=1 时安装识题引擎（PaddleOCR，约 1 GB）。
PORT ?= 8787
OCR ?=
EXTRAS := $(if $(OCR),--extra ocr,)

.PHONY: setup dev test lint format check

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
