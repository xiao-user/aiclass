"""组装网关：配置 → harness → 题库 → 讲题 / 识题服务 → HTTP 路由。"""

from __future__ import annotations

import logging
import threading
from dataclasses import dataclass
from datetime import timedelta
from typing import Any

from fastapi import FastAPI

from .api import (
    admin,
    ask,
    classroom,
    client,
    discovery,
    learning,
    practice,
    problems,
    recognitions,
    tutor,
    voice,
)
from .api.errors import install_error_handlers
from .ask.catalog import Catalog
from .ask.service import AskService
from .bank import (
    FIGURES_DIR,
    BankEntry,
    LocalQuestionBank,
    QuestionBank,
    load_bank_dir,
    merge_entries,
)
from .classroom.archives import Archives
from .classroom.discovery import Discovery
from .config import Settings
from .content import (
    load_knowledge_points,
    load_scripted_problems,
    load_skill_points,
    load_subject_catalogs,
)
from .figures import FigureLibrary
from .harness import Harness
from .harness.manager import TaskManager
from .harness.models import ModelRouter
from .harness.tools import MATH_TOOLS, ToolRegistry
from .learning import LearningRecords
from .ops import RateLimiter, ReviewLog, UsageMeter
from .ops.backup import BackupSchedule
from .ops.logs import RequestLog
from .ops.logs import configure as configure_logging
from .practice import (
    GENERATE_LOG_FILE,
    POOL_FILE,
    RUNTIME_POOL_FILE,
    TAGS_FILE,
    HintService,
    ItemGenerator,
    PoolLookup,
    PracticeQuality,
    PracticeService,
    load_blocked,
    load_pool,
    load_skill_tags,
)
from .protocol.tutor import TutorContext
from .recognition.engines import (
    DocumentEngine,
    FakeEngine,
    LineEngine,
    OrientationEngine,
    PaddleEngine,
    PaddleLineEngine,
    PaddleOrientationEngine,
)
from .recognition.engines.remote_lines import RemoteLineEngine
from .recognition.files import FileStore
from .recognition.service import (
    AutoExtractor,
    Extractor,
    LayoutExtractor,
    PaddleFirstExtractor,
    RecognitionService,
    VlmExtractor,
)
from .tutor.authoring import knowledge_catalog_text
from .tutor.planning import PlanCache, PlanService
from .tutor.service import TutorService

log = logging.getLogger("aigateway")


@dataclass
class Container:
    settings: Settings
    discovery: Discovery
    archives: Archives
    learning_records: LearningRecords
    harness: Harness
    tutor: TutorService
    ask: AskService
    tasks: TaskManager
    recognition: RecognitionService
    files: FileStore
    bank: QuestionBank
    practice: PracticeService
    hints: HintService
    generator: ItemGenerator
    figures: FigureLibrary
    engine: DocumentEngine | None
    lines: LineEngine | None
    orientation: OrientationEngine | None
    usage: UsageMeter
    limiter: RateLimiter
    review: ReviewLog
    bank_stats: dict[str, Any]


def build_container(
    settings: Settings,
    *,
    router: ModelRouter | None = None,
    engine: DocumentEngine | None = None,
    lines: LineEngine | None = None,
    orientation: OrientationEngine | None = None,
) -> Container:
    usage = UsageMeter(settings.data_dir / "usage")
    review = ReviewLog(settings.data_dir / "review" / "review.jsonl")
    router = router or ModelRouter.from_settings(settings, meter=usage)
    if router.meter is None:
        router.meter = usage
    harness = Harness(router, ToolRegistry(MATH_TOOLS))

    scripted = load_scripted_problems(settings.content_dir)
    knowledge = load_knowledge_points(settings.content_dir)
    bank = LocalQuestionBank(
        merge_entries(
            [BankEntry(p.problem, script=p.script) for p in scripted],
            load_bank_dir(settings.bank_dir),
        )
    )
    pool = load_pool(settings.bank_dir / POOL_FILE)
    subjects = load_subject_catalogs(settings.content_dir)
    generated = load_pool(settings.data_dir / RUNTIME_POOL_FILE)
    practice = PracticeService(
        bank,
        knowledge,
        blocked=load_blocked(settings.data_dir / "practice" / "blocked.json"),
        skill_tags=load_skill_tags(settings.bank_dir / TAGS_FILE),
        daily_cap=settings.practice_daily_problem_cap,
        pool=pool,
        subjects=subjects,
        generated=generated,
        quality=PracticeQuality(
            settings.data_dir / "practice", daily_report_cap=settings.practice_daily_report_cap
        ),
    )
    generator = ItemGenerator(
        harness,
        practice,
        subjects,
        pool_path=settings.data_dir / RUNTIME_POOL_FILE,
        log_path=settings.data_dir / GENERATE_LOG_FILE,
        records=generated,
        daily=settings.practice_generate_daily,
    )
    hints = HintService(
        practice,
        harness,
        knowledge,
        daily_cap=settings.practice_daily_hint_cap,
        timeout_s=settings.practice_hint_timeout_s,
    )
    files = FileStore(settings.data_dir / "files", settings.files_ttl_days)
    files.cleanup()
    figures = FigureLibrary(files, settings.bank_dir / FIGURES_DIR)

    if engine is None:
        if settings.ocr_engine == "fake":
            engine = FakeEngine()
        elif settings.ocr_engine in ("paddle", "auto", "paddle_first") and PaddleEngine.installed():
            engine = PaddleEngine(settings.ocr_model_size)
    if (
        lines is None
        and settings.ocr_refine_boxes
        and settings.ocr_engine in ("auto", "vlm", "paddle_first")
    ):
        if settings.m1_ocr_url.strip():
            lines = RemoteLineEngine(settings.m1_ocr_url, settings.m1_ocr_credential())
        elif PaddleLineEngine.installed():
            lines = PaddleLineEngine(settings.ocr_model_size)
    if (
        orientation is None
        and settings.ocr_orient_pages
        and settings.ocr_engine in ("auto", "vlm", "paddle_first")
        and PaddleOrientationEngine.installed()
    ):
        orientation = PaddleOrientationEngine()
    extractor: Extractor
    layout = LayoutExtractor(engine) if engine is not None else None
    vlm = VlmExtractor(harness, lines, orientation=orientation)
    if settings.ocr_engine == "vlm":
        extractor = vlm
    elif settings.ocr_engine in ("paddle", "fake") and layout is not None:
        extractor = layout
    elif settings.ocr_engine == "paddle_first":
        extractor = PaddleFirstExtractor(layout, vlm)
    else:
        extractor = AutoExtractor(vlm, layout)

    plans = PlanService(
        harness=harness,
        catalog=knowledge_catalog_text(knowledge),
        cache=PlanCache(
            settings.data_dir / "plans",
            ttl_days=settings.plan_cache_days,
            memory_items=settings.plan_cache_memory_items,
        ),
        review=review,
        verify_grace_s=settings.plan_verify_grace_s,
        figures=figures,
        verify_reference=settings.plan_verify_bank,
        verify_steps=settings.plan_verify_steps,
    )
    manager = TaskManager(
        settings.data_dir / "harness.sqlite3", retention_days=settings.task_retention_days
    )
    tutor_service = TutorService(
        harness=harness,
        manager=manager,
        bank=PoolLookup(bank, pool, practice.entry),
        plans=plans,
        settings=settings,
        skills=load_skill_points(settings.content_dir),
    )
    ask_service = AskService(
        harness=harness,
        manager=manager,
        catalog=Catalog.load(settings.content_dir),
        kp_counts=lambda: {s.kp: s.total for s in practice.kp_stats()},
        prepare=tutor_service.prepare,
    )
    return Container(
        settings=settings,
        discovery=Discovery(settings.data_dir / "classroom" / "discovery.sqlite3"),
        archives=Archives(settings.data_dir / "classroom" / "exercises.sqlite3"),
        learning_records=LearningRecords(settings.data_dir / "learning.sqlite3"),
        harness=harness,
        tutor=tutor_service,
        ask=ask_service,
        tasks=manager,
        recognition=RecognitionService(
            extractor=extractor,
            bank=bank,
            files=files,
            harness=harness,
            knowledge=knowledge,
            prefetch=(
                lambda problem, grade, textbook: tutor_service.prepare(
                    problem, grade, TutorContext(textbook=textbook)
                )
            )
            if settings.prepare_plan_on_recognition
            else None,
            deadline_s=settings.recognition_deadline_s,
            classify_concurrency=settings.recognition_classify_concurrency,
        ),
        files=files,
        bank=bank,
        practice=practice,
        hints=hints,
        generator=generator,
        figures=figures,
        engine=engine,
        lines=lines,
        orientation=orientation,
        usage=usage,
        limiter=RateLimiter(),
        review=review,
        bank_stats=bank.stats(),
    )


def create_app(
    settings: Settings | None = None,
    *,
    router: ModelRouter | None = None,
    engine: DocumentEngine | None = None,
    lines: LineEngine | None = None,
    orientation: OrientationEngine | None = None,
) -> FastAPI:
    settings = settings or Settings()
    configure_logging(
        level=settings.log_level,
        style=settings.log_format,
        file=settings.log_file,
        keep_days=settings.log_keep_days,
    )
    problems_found = settings.serving_problems()
    if problems_found and settings.app_env == "prod":
        raise RuntimeError("配置不能用于正式环境：" + "；".join(problems_found))
    for problem in problems_found:
        log.warning("config: %s", problem)
    container = build_container(
        settings, router=router, engine=engine, lines=lines, orientation=orientation
    )

    app = FastAPI(title="AI 学习机网关", version="0.1.0")
    app.state.container = container
    app.add_middleware(RequestLog)
    install_error_handlers(app)
    app.include_router(learning.router)
    app.include_router(tutor.router)
    app.include_router(ask.router)
    app.include_router(problems.router)
    app.include_router(practice.router)
    app.include_router(classroom.router)
    app.include_router(discovery.router)
    app.include_router(recognitions.router)
    app.include_router(voice.router)
    app.include_router(admin.router)
    app.include_router(client.router)

    @app.get("/healthz")
    async def health() -> dict:
        if settings.app_env == "prod":
            return {"status": "ok"}
        return {
            "status": "ok",
            "env": settings.app_env,
            "models": container.harness.router.describe(),
            "model_problems": container.harness.router.health.report(),
            "ocr": {
                "mode": settings.ocr_engine,
                "engine": container.engine.name if container.engine else None,
                "lines": container.lines.name if container.lines else None,
                "orientation": container.orientation.name if container.orientation else None,
            },
            "bank": container.bank_stats,
        }

    if isinstance(container.engine, PaddleEngine) and settings.ocr_engine in (
        "paddle",
        "paddle_first",
    ):
        threading.Thread(target=container.engine.warm_up, daemon=True).start()
    if isinstance(container.lines, PaddleLineEngine):
        threading.Thread(target=container.lines.warm_up, daemon=True).start()
    if isinstance(container.orientation, PaddleOrientationEngine):
        threading.Thread(target=container.orientation.warm_up, daemon=True).start()

    app.state.backups = None
    if settings.backup_dir is not None:
        app.state.backups = BackupSchedule(
            settings.data_dir,
            settings.backup_dir,
            keep=settings.backup_keep,
            every=timedelta(hours=settings.backup_interval_hours),
        )
        app.state.backups.start()

    log.info(
        "gateway ready",
        extra={
            "env": settings.app_env,
            "models": container.harness.router.describe() or "offline",
            "ocr": container.engine.name if container.engine else "none",
            "lines": container.lines.name if container.lines else "none",
            "bank": container.bank_stats,
            "backup_dir": str(settings.backup_dir) if settings.backup_dir else None,
        },
    )
    return app
