"""组装网关：配置 → harness → 题库 → 讲题 / 识题服务 → HTTP 路由。"""

from __future__ import annotations

import logging
import threading
from dataclasses import dataclass
from typing import Any

from fastapi import FastAPI

from .api import admin, ask, classroom, client, learning, practice, problems, recognitions, tutor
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
from .ops import RateLimiter, ReviewLog, UsageMeter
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
    # 教研脚本题排在前面：同一道题两边都有时，以带脚本的为准
    bank = LocalQuestionBank(
        merge_entries(
            [BankEntry(p.problem, script=p.script) for p in scripted],
            load_bank_dir(settings.bank_dir),
        )
    )
    pool = load_pool(settings.bank_dir / POOL_FILE)
    # 别的科目：目录和客户端共用，题是网关运行时按需出的（docs/tech/multi-subject.md 6.3）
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
        and PaddleLineEngine.installed()
    ):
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
        # 练习里的 AI 题点「AI 带我做这题」：讲题按题号也要找得到它（只按题号，不参加识题检索）
        bank=PoolLookup(bank, pool, practice.entry),
        plans=plans,
        settings=settings,
        skills=load_skill_points(settings.content_dir),
    )
    # 答疑和讲题共用一个 TaskManager：锁、重放、回滚、保留期、清除学习数据都是同一套（ask-agent.md 3.2）
    ask_service = AskService(
        harness=harness,
        manager=manager,
        catalog=Catalog.load(settings.content_dir),
        kp_counts=lambda: {s.kp: s.total for s in practice.kp_stats()},
        prepare=tutor_service.prepare,
    )
    return Container(
        settings=settings,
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
    logging.basicConfig(
        level=settings.log_level.upper(), format="%(asctime)s %(levelname)s %(name)s: %(message)s"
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
    install_error_handlers(app)
    app.include_router(learning.router)
    app.include_router(tutor.router)
    app.include_router(ask.router)
    app.include_router(problems.router)
    app.include_router(practice.router)
    app.include_router(classroom.router)
    app.include_router(recognitions.router)
    app.include_router(admin.router)
    app.include_router(client.router)

    @app.get("/healthz")
    async def health() -> dict:
        if settings.app_env == "prod":
            # 正式环境不暴露模型、识题引擎这些配置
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
        # 后台加载识题模型，第一次识题不用等（auto 模式 paddle 只是备用，用到时再加载）
        threading.Thread(target=container.engine.warm_up, daemon=True).start()
    if isinstance(container.lines, PaddleLineEngine):
        # 文字行引擎每次整页识题都用（和视觉大模型同时读），启动时就加载好
        threading.Thread(target=container.lines.warm_up, daemon=True).start()
    if isinstance(container.orientation, PaddleOrientationEngine):
        # 整页识题读题之前先判朝向，启动时就加载好
        threading.Thread(target=container.orientation.warm_up, daemon=True).start()

    log.info(
        "gateway ready: env=%s models=%s ocr=%s lines=%s bank=%s",
        settings.app_env,
        container.harness.router.describe() or "offline",
        container.engine.name if container.engine else "none",
        container.lines.name if container.lines else "none",
        container.bank_stats,
    )
    return app
