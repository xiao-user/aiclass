"""组装网关：配置 → harness → 题库 → 讲题 / 识题服务 → HTTP 路由。"""

from __future__ import annotations

import logging
import threading
from dataclasses import dataclass

from fastapi import FastAPI

from .api import recognitions, tutor
from .api.errors import install_error_handlers
from .bank import LocalQuestionBank
from .config import Settings
from .content import load_knowledge_points, load_scripted_problems
from .harness import Harness
from .harness.models import ModelRouter
from .harness.tools import MATH_TOOLS, ToolRegistry
from .recognition.engines import DocumentEngine, FakeEngine, PaddleEngine
from .recognition.files import FileStore
from .recognition.service import (
    AutoExtractor,
    Extractor,
    LayoutExtractor,
    RecognitionService,
    VlmExtractor,
)
from .tutor.service import TutorService

log = logging.getLogger("aigateway")


@dataclass
class Container:
    settings: Settings
    harness: Harness
    tutor: TutorService
    recognition: RecognitionService
    files: FileStore
    engine: DocumentEngine | None


def build_container(
    settings: Settings,
    *,
    router: ModelRouter | None = None,
    engine: DocumentEngine | None = None,
) -> Container:
    harness = Harness(router or ModelRouter.from_settings(settings), ToolRegistry(MATH_TOOLS))
    scripted = load_scripted_problems(settings.content_dir)
    knowledge = load_knowledge_points(settings.content_dir)
    bank = LocalQuestionBank(scripted)
    files = FileStore(settings.data_dir / "files", settings.files_ttl_days)
    files.cleanup()

    if engine is None:
        if settings.ocr_engine == "fake":
            engine = FakeEngine()
        elif settings.ocr_engine in ("paddle", "auto") and PaddleEngine.installed():
            engine = PaddleEngine(settings.ocr_model_size)
    extractor: Extractor
    layout = LayoutExtractor(engine) if engine is not None else None
    vlm = VlmExtractor(harness)
    if settings.ocr_engine == "vlm":
        extractor = vlm
    elif settings.ocr_engine in ("paddle", "fake") and layout is not None:
        extractor = layout
    else:
        extractor = AutoExtractor(layout, vlm)

    return Container(
        settings=settings,
        harness=harness,
        tutor=TutorService(harness=harness, bank=bank, knowledge=knowledge, settings=settings),
        recognition=RecognitionService(
            extractor=extractor, bank=bank, files=files, harness=harness, knowledge=knowledge
        ),
        files=files,
        engine=engine,
    )


def create_app(
    settings: Settings | None = None,
    *,
    router: ModelRouter | None = None,
    engine: DocumentEngine | None = None,
) -> FastAPI:
    settings = settings or Settings()
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s"
    )
    container = build_container(settings, router=router, engine=engine)

    app = FastAPI(title="AI 学习机网关", version="0.1.0")
    app.state.container = container
    install_error_handlers(app)
    app.include_router(tutor.router)
    app.include_router(recognitions.router)

    @app.get("/healthz")
    async def health() -> dict:
        return {
            "status": "ok",
            "env": settings.app_env,
            "models": container.harness.router.describe(),
            "ocr": {
                "mode": settings.ocr_engine,
                "engine": container.engine.name if container.engine else None,
            },
        }

    if isinstance(container.engine, PaddleEngine):
        # 后台加载识题模型，第一次识题不用等
        threading.Thread(target=container.engine.warm_up, daemon=True).start()

    log.info(
        "gateway ready: env=%s models=%s ocr=%s",
        settings.app_env,
        container.harness.router.describe() or "offline",
        container.engine.name if container.engine else "none",
    )
    return app
