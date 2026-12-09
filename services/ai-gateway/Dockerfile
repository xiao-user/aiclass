# syntax=docker/dockerfile:1.7
# AI 网关镜像。构建上下文是仓库根目录（要带上和客户端共用的内容文件）：
#
#   docker build -f services/ai-gateway/Dockerfile -t aiclass-gateway .
#
# 识题默认只用视觉大模型（OCR_ENGINE=vlm），镜像不含 PaddleOCR；需要它时加 --build-arg OCR=1（多约 1 GB）。
# 网关把会话、限流计数放在内存里，所以只跑一个进程（--workers 1），重启后客户端会用 restore 接口恢复会话。
# 详见 docs/tech/deployment.md。

FROM python:3.12-slim-bookworm AS build
ARG OCR=
ARG UV_VERSION=0.8.22
# 默认走阿里云镜像（国内服务器快）；海外服务器可以：--build-arg PIP_INDEX_URL=https://pypi.org/simple
ARG PIP_INDEX_URL=https://mirrors.aliyun.com/pypi/simple/
ENV PIP_INDEX_URL=${PIP_INDEX_URL} \
    UV_PROJECT_ENVIRONMENT=/opt/venv \
    UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy
RUN pip install --no-cache-dir "uv==${UV_VERSION}"
WORKDIR /app
# 先只装依赖：代码改了，这一层不用重新下载
COPY services/ai-gateway/pyproject.toml services/ai-gateway/uv.lock services/ai-gateway/README.md ./
RUN uv sync --frozen --no-dev --no-install-project ${OCR:+--extra ocr}
COPY services/ai-gateway/src ./src
RUN uv sync --frozen --no-dev --no-editable ${OCR:+--extra ocr}

FROM python:3.12-slim-bookworm
# opencv-python-headless 需要 libglib2.0-0
RUN apt-get update \
    && apt-get install -y --no-install-recommends libglib2.0-0 tzdata \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 --home-dir /app --shell /usr/sbin/nologin app \
    && mkdir -p /data /backup && chown app /data /backup
COPY --from=build /opt/venv /opt/venv
COPY apps/pad/assets/data /app/content
COPY services/ai-gateway/content/bank /app/bank
ENV PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    TZ=Asia/Shanghai \
    CONTENT_DIR=/app/content \
    BANK_DIR=/app/bank \
    DATA_DIR=/data \
    OCR_ENGINE=vlm
WORKDIR /app
USER app
VOLUME ["/data", "/backup"]
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8787/healthz', timeout=3)"
CMD ["uvicorn", "aigateway.main:create_app", "--factory", "--host", "0.0.0.0", "--port", "8787", "--workers", "1"]
