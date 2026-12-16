import { Suspense, lazy, useEffect, useMemo, useRef, useState } from 'react';
import type { BoardView, LessonReport } from '../../../../shared/board-view';
import type { ItemDraftInput } from '../../../../shared/commands';
import {
  DEFAULT_PRACTICE_SUBJECT,
  EMPTY_PREPARED,
  MAX_PREPARED_ITEMS,
  PRACTICE_SUBJECTS,
  defaultDailyPracticeName,
  folderModule,
  type PracticeModule,
  type PreparedFolderSummary,
} from '../../../../shared/prepared';
import { board, captureScreen, run, toast, useBoardView } from '@/api';
import { Button } from '@/components/ui/button';
import {
  IconBeaker,
  IconBook,
  IconFileText,
  IconPlay,
  IconPlusMedium,
  IconScreenCapture,
  IconSettingsSliderHor,
} from '@/design/icons';
import ConfirmDialog, { type ConfirmConfig } from './ConfirmDialog';
import Header from './Header';
import {
  CreatePracticeDialog,
  NEW_PRACTICE_TARGET,
  PaperPracticeDialog,
  RealPreviewDialog,
  RenameFolderDialog,
  SettingsDialog,
} from './PracticeDialogs';
import RealLiveSession from './RealLiveSession';
import RealPracticeDetail, { appendDraftsToFolder } from './RealPracticeDetail';
import RealPracticeList, { RealListHero, RealSessionBanner } from './RealPracticeList';
import { matchingRunForFolder, openItemsOf } from './real-adapter';
import { FilterSelect } from './ui';

const DemoWorkspace = lazy(() => import('./DemoWorkspace'));
const PracticeReport = lazy(() => import('./PracticeReport').then((m) => ({ default: m.PracticeReport })));
const BankPicker = lazy(() => import('@/features/check/BankPicker').then((m) => ({ default: m.BankPicker })));

type Page = 'list' | 'detail' | 'live' | 'report';

export function PracticeWorkspace({ surface }: { readonly surface: PracticeModule }) {
  const view = useBoardView();
  if (!view) return null;
  return <PracticeShell surface={surface} view={view} />;
}

function PracticeShell({ surface, view }: { readonly surface: PracticeModule; readonly view: BoardView }) {
  const [demoMode, setDemoMode] = useState(false);
  const [page, setPage] = useState<Page>('list');
  const [reportExerciseId, setReportExerciseId] = useState<string | null>(null);
  const [report, setReport] = useState<LessonReport | null>(null);
  const [subjectFilter, setSubjectFilter] = useState<string>(DEFAULT_PRACTICE_SUBJECT);
  const [statusFilter, setStatusFilter] = useState<'all' | 'live' | 'answered' | 'unanswered'>('all');
  const [createOpen, setCreateOpen] = useState(false);
  const [paperOpen, setPaperOpen] = useState(false);
  const [paperDefaultTarget, setPaperDefaultTarget] = useState<string>(NEW_PRACTICE_TARGET);
  const [paperNewName, setPaperNewName] = useState('');
  const [bankOpen, setBankOpen] = useState(false);
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [renameTarget, setRenameTarget] = useState<PreparedFolderSummary | null>(null);
  const [previewOpen, setPreviewOpen] = useState(false);
  const [confirm, setConfirm] = useState<ConfirmConfig | null>(null);
  const mainRef = useRef<HTMLElement>(null);
  const reviewRevRef = useRef(view.practiceLibraryRevision ?? 0);

  const openItems = useMemo(() => openItemsOf(view.lesson), [view.lesson]);
  const hasLive = openItems.length > 0;
  const statsRev = view.lesson?.statisticsRevision ?? 0;
  const reviewRev = view.practiceLibraryRevision ?? 0;

  useEffect(() => {
    if (reviewRev > reviewRevRef.current) {
      reviewRevRef.current = reviewRev;
      if (!view.practiceReviewTarget || view.practiceReviewTarget === surface) {
        queueMicrotask(() => setPage('detail'));
      }
    }
  }, [reviewRev, surface, view.practiceReviewTarget]);

  useEffect(() => {
    let active = true;
    void board.report().then((next) => {
      if (active) setReport(next);
    });
    return () => {
      active = false;
    };
  }, [statsRev, view.lesson?.lessonId]);

  const exercises = useMemo(() => report?.exercises ?? [], [report]);
  const allFolders = useMemo(() => view.preparation?.folders ?? [], [view.preparation]);
  const moduleFolders = useMemo(
    () => allFolders.filter((f) => folderModule(f) === surface).sort((a, b) => b.updatedAt - a.updatedAt),
    [allFolders, surface],
  );
  const subjects = useMemo(() => {
    const set = new Set<string>(PRACTICE_SUBJECTS);
    for (const f of moduleFolders) {
      if (f.subject) set.add(f.subject);
    }
    return [...set];
  }, [moduleFolders]);

  const activeSubject = subjectFilter === 'all' ? DEFAULT_PRACTICE_SUBJECT : subjectFilter;
  const dailyName = useMemo(() => defaultDailyPracticeName(surface, activeSubject), [surface, activeSubject]);
  const existingDaily = useMemo(() => moduleFolders.find((f) => f.name === dailyName), [moduleFolders, dailyName]);

  const liveTitle = hasLive ? (openItems[0]?.exerciseTitle?.trim() ?? null) : null;
  const filteredFolders = useMemo(
    () =>
      moduleFolders.filter((f) => {
        if (subjectFilter !== 'all' && (f.subject ?? DEFAULT_PRACTICE_SUBJECT) !== subjectFilter) return false;
        if (statusFilter === 'all') return true;
        const isLive = liveTitle !== null && liveTitle === f.name.trim();
        const hasData = matchingRunForFolder(f, exercises) !== undefined;
        if (statusFilter === 'live') return isLive;
        if (statusFilter === 'answered') return !isLive && hasData;
        return !isLive && !hasData;
      }),
    [moduleFolders, subjectFilter, statusFilter, liveTitle, exercises],
  );

  const activeFolder = view.prepared ?? EMPTY_PREPARED;
  const activeSummary = useMemo(
    () => allFolders.find((f) => f.id === view.preparation?.activeId),
    [allFolders, view.preparation?.activeId],
  );
  const effectivePage: Page =
    page === 'live' && !hasLive
      ? 'list'
      : page === 'detail' && activeSummary && folderModule(activeSummary) !== surface
        ? 'list'
        : page;

  if (demoMode && !hasLive) {
    return (
      <Suspense fallback={null}>
        <DemoWorkspace
          surface={surface}
          onExitDemo={() => setDemoMode(false)}
          onHideWindow={() => void run({ c: 'window.hide' })}
        />
      </Suspense>
    );
  }

  const handleOpenCapture = async () => {
    if (effectivePage === 'list') {
      if (existingDaily) {
        if (activeSummary?.id !== existingDaily.id) {
          await run({ c: 'prepared.select', folderId: existingDaily.id });
        }
        await captureScreen(true, false, { subject: activeSubject, preferDaily: false });
      } else {
        await captureScreen(true, false, { subject: activeSubject, preferDaily: true });
      }
      return;
    }
    if (!activeSummary || folderModule(activeSummary) !== surface) {
      await captureScreen(true, false, { subject: activeSubject, preferDaily: true });
      return;
    }
    await captureScreen(true, false, { subject: activeSummary.subject ?? activeSubject, preferDaily: false });
  };

  const handleOpenPaper = (fromDetail = false) => {
    setPaperNewName(dailyName);
    setPaperDefaultTarget(
      fromDetail && activeSummary && folderModule(activeSummary) === surface
        ? activeSummary.id
        : (existingDaily?.id ?? NEW_PRACTICE_TARGET),
    );
    setPaperOpen(true);
  };

  const handleCreate = async (input: { name: string; module: PracticeModule; subject?: string }) => {
    const ok = await run({
      c: 'prepared.create',
      name: input.name,
      module: input.module,
      ...(input.subject ? { subject: input.subject } : {}),
    });
    if (!ok) return;
    setCreateOpen(false);
    if (input.module !== surface) {
      await run({ c: 'window.open', kind: input.module });
    } else {
      setPage('detail');
    }
    toast(`已创建「${input.name}」`);
  };

  const handleOpenDetail = async (folder: PreparedFolderSummary) => {
    await run({ c: 'prepared.select', folderId: folder.id });
    setPage('detail');
  };

  const handlePreview = async (folder: PreparedFolderSummary) => {
    await run({ c: 'prepared.select', folderId: folder.id });
    setPreviewOpen(true);
  };

  const handleStartFolder = async (folder: PreparedFolderSummary) => {
    if (hasLive) {
      setPage('live');
      return;
    }
    const ok = await run({ c: 'prepared.publish', folderId: folder.id, startLesson: true });
    if (ok) setPage('live');
  };

  const handleStartDetail = async (problemIds?: readonly string[]) => {
    if (hasLive) {
      setPage('live');
      return;
    }
    if (!activeSummary) return;
    const ok = await run({
      c: 'prepared.publish',
      folderId: activeSummary.id,
      startLesson: true,
      ...(problemIds ? { problemIds } : {}),
    });
    if (ok) setPage('live');
  };

  const handleEndLive = async () => {
    const ok = await run({ c: 'items.close' });
    if (ok) {
      setReportExerciseId(null);
      setPage('report');
      toast('答题已结束，已生成练习报告');
    }
  };

  const handleAddDrafts = async (drafts: readonly ItemDraftInput[]) => {
    const next = appendDraftsToFolder(activeFolder, drafts);
    const ok = await run({
      c: 'prepared.save',
      ...(activeSummary ? { folderId: activeSummary.id, revision: activeSummary.revision } : {}),
      value: next,
    });
    if (ok) {
      setBankOpen(false);
      toast(`已添加 ${drafts.length} 道题`);
    }
  };

  const handleAddPaperDrafts = async (
    drafts: readonly ItemDraftInput[],
    targetId: string,
    startImmediately: boolean,
  ) => {
    if (targetId === NEW_PRACTICE_TARGET) {
      const created = await run({
        c: 'prepared.create',
        name: paperNewName || dailyName,
        module: surface,
        subject: activeSubject,
      });
      if (!created) return;
    } else if (targetId !== activeSummary?.id) {
      const selected = await run({ c: 'prepared.select', folderId: targetId });
      if (!selected) return;
    }
    const fresh = await board.getView();
    const freshFolder = fresh.prepared ?? EMPTY_PREPARED;
    const freshSummary = fresh.preparation?.folders.find((f) => f.id === fresh.preparation?.activeId);
    const next = appendDraftsToFolder(freshFolder, drafts);
    const saved = await run({
      c: 'prepared.save',
      ...(freshSummary ? { folderId: freshSummary.id, revision: freshSummary.revision } : {}),
      value: next,
    });
    if (!saved) return;
    setPaperOpen(false);
    if (startImmediately && freshSummary) {
      const published = await run({
        c: 'prepared.publish',
        folderId: freshSummary.id,
        startLesson: true,
        problemIds: drafts.map((d) => d.problemId),
      });
      if (published) {
        setPage('live');
        return;
      }
    }
    setPage('detail');
    toast(`已添加 ${drafts.length} 道题`);
  };

  const handleRemoveDraft = async (problemId: string) => {
    const next = {
      ...activeFolder,
      drafts: activeFolder.drafts.filter((d) => d.problemId !== problemId),
    };
    const ok = await run({
      c: 'prepared.save',
      ...(activeSummary ? { folderId: activeSummary.id, revision: activeSummary.revision } : {}),
      value: next,
    });
    if (ok) toast('已删除该题');
  };

  const handleSaveSettings = async (nextSettings: { timerSeconds: number | null; allowChange: boolean }) => {
    const next = { ...activeFolder, ...nextSettings };
    const ok = await run({
      c: 'prepared.save',
      ...(activeSummary ? { folderId: activeSummary.id, revision: activeSummary.revision } : {}),
      value: next,
    });
    if (ok) {
      setSettingsOpen(false);
      toast('练习设置已保存');
    }
  };

  const handleDeleteFolder = (folder: PreparedFolderSummary) => {
    setConfirm({
      title: `删除「${folder.name}」？`,
      tone: 'danger',
      body: <>删除后该练习中的 {folder.count} 道题目将被移除，且无法恢复。</>,
      actions: [
        { label: '取消', onClick: () => setConfirm(null) },
        {
          label: '确认删除',
          variant: 'danger',
          onClick: () => {
            setConfirm(null);
            void run({ c: 'prepared.delete', folderId: folder.id }).then((ok) => {
              if (ok) toast('已删除练习');
            });
          },
        },
      ],
    });
  };

  const handleTool = (action: 'back' | 'min' | 'close') => {
    if (action === 'min' || action === 'close') {
      void run({ c: 'window.hide' });
      return;
    }
    if (page === 'live' || page === 'report' || page === 'detail') {
      setPage('list');
    }
  };

  const liveDone = view.lesson?.students.filter((s) => s.openCount > 0 && s.submittedOpen >= s.openCount).length ?? 0;
  const liveTotal = view.lesson?.students.length ?? 0;

  if (page === 'live' && hasLive && view.lesson) {
    return (
      <RealLiveSession
        lesson={view.lesson}
        openItems={openItems}
        onEnd={() => void handleEndLive()}
        onTool={handleTool}
      />
    );
  }

  if (page === 'report' || (page === 'live' && !hasLive && exercises.length > 0)) {
    return (
      <Suspense fallback={null}>
        <PracticeReport
          view={view}
          initialExerciseId={page === 'live' ? null : reportExerciseId}
          onBack={() => setPage('list')}
          onTool={handleTool}
        />
      </Suspense>
    );
  }

  const quickActions =
    surface === 'interactive' ? (
      <div className="flex items-center gap-2">
        <Button type="button" size="lg" onClick={() => void handleOpenCapture()}>
          <IconScreenCapture className="size-4" />
          截图加题
        </Button>
        <Button type="button" size="lg" variant="outline" onClick={() => handleOpenPaper(effectivePage === 'detail')}>
          <IconFileText className="size-4" />
          无题练习
        </Button>
        <span aria-hidden="true" className="mx-1 h-5 w-px bg-border" />
      </div>
    ) : null;

  return (
    <div className="flex h-full flex-col bg-background text-foreground">
      <main ref={mainRef} className="scrollbar-thin overscroll-contain relative min-h-0 flex-1 overflow-y-auto">
        {hasLive && (
          <RealSessionBanner
            title={liveTitle || '随堂练习'}
            startedAt={openItems[0]?.openedAt ?? view.now}
            done={liveDone}
            total={liveTotal}
            count={openItems.length}
            onResume={() => setPage('live')}
          />
        )}

        {effectivePage === 'list' && (
          <>
            <RealListHero module={surface} />
            <RealPracticeList
              module={surface}
              folders={filteredFolders}
              liveTitle={liveTitle}
              exercises={exercises}
              onStart={(f) => void handleStartFolder(f)}
              onOpenDetail={(f) => void handleOpenDetail(f)}
              onReport={(exId) => {
                setReportExerciseId(exId);
                setPage('report');
              }}
              onPreview={(f) => void handlePreview(f)}
              onRename={setRenameTarget}
              onDelete={handleDeleteFolder}
              onResume={() => setPage('live')}
              onCreate={() => setCreateOpen(true)}
            />
          </>
        )}

        {effectivePage === 'detail' && (
          <RealPracticeDetail
            title={activeSummary?.name ?? '练习详情'}
            folder={activeFolder}
            hasLive={hasLive}
            onStart={(ids) => void handleStartDetail(ids)}
            onRemoveDraft={(id) => void handleRemoveDraft(id)}
          />
        )}
      </main>

      {page === 'list' && (
        <Header
          showBack={false}
          onTool={handleTool}
          left={
            <div className="flex items-center gap-2">
              {subjects.length > 1 && (
                <FilterSelect
                  label="科目"
                  value={subjectFilter}
                  onChange={setSubjectFilter}
                  options={[{ value: 'all', label: '全部科目' }, ...subjects.map((x) => ({ value: x, label: x }))]}
                />
              )}
              <FilterSelect
                label="状态"
                value={statusFilter}
                onChange={(v) => setStatusFilter(v as typeof statusFilter)}
                options={[
                  { value: 'all', label: '全部状态' },
                  { value: 'live', label: '作答中' },
                  { value: 'answered', label: '已答' },
                  { value: 'unanswered', label: '未答' },
                ]}
              />
            </div>
          }
          center={
            <div className="flex items-center gap-2">
              {quickActions}
              <Button type="button" size="lg" variant="default" onClick={() => setCreateOpen(true)}>
                <IconPlusMedium className="size-4" />
                创建练习
              </Button>
              <Button type="button" size="lg" variant="outline" onClick={() => setDemoMode(true)}>
                <IconBeaker className="size-3.5" />
                <span className="hidden sm:inline">演示数据</span>
              </Button>
            </div>
          }
        />
      )}

      {page === 'detail' && (
        <Header
          title={surface === 'interactive' ? '选题练习' : '编辑题目'}
          onTool={handleTool}
          center={
            <div className="flex items-center gap-2">
              <Button type="button" size="lg" variant="outline" onClick={() => void handleOpenCapture()}>
                <IconScreenCapture className="size-4" />
                截图加题
              </Button>
              <Button type="button" size="lg" variant="outline" onClick={() => setBankOpen(true)}>
                <IconBook className="size-4" />
                从题库添加
              </Button>
              <Button type="button" size="lg" variant="outline" onClick={() => handleOpenPaper(true)}>
                <IconFileText className="size-4" />
                无题练习
              </Button>
              <Button type="button" size="lg" variant="outline" onClick={() => setSettingsOpen(true)}>
                <IconSettingsSliderHor className="size-4" />
                练习设置
              </Button>
            </div>
          }
          actions={
            hasLive ? (
              <Button type="button" size="lg" onClick={() => setPage('live')} className="mr-1">
                <IconPlay className="size-3.5 fill-current" />
                返回作答
              </Button>
            ) : activeFolder.drafts.length > 0 ? (
              <Button type="button" size="lg" onClick={() => void handleStartDetail()} className="mr-1">
                <IconPlay className="size-3.5 fill-current" />
                整份开始练习
              </Button>
            ) : undefined
          }
        />
      )}

      <CreatePracticeDialog
        open={createOpen}
        defaultModule={surface}
        defaultSubject={activeSubject}
        onClose={() => setCreateOpen(false)}
        onCreate={handleCreate}
      />
      <RenameFolderDialog
        open={renameTarget !== null}
        initialName={renameTarget?.name ?? ''}
        onClose={() => setRenameTarget(null)}
        onConfirm={async (name) => {
          if (!renameTarget) return;
          const ok = await run({ c: 'prepared.rename', folderId: renameTarget.id, name });
          if (ok) {
            setRenameTarget(null);
            toast('已重命名');
          }
        }}
      />
      <SettingsDialog
        open={settingsOpen}
        timerSeconds={activeFolder.timerSeconds}
        allowChange={activeFolder.allowChange}
        onClose={() => setSettingsOpen(false)}
        onSave={handleSaveSettings}
      />
      <PaperPracticeDialog
        open={paperOpen}
        room={Math.max(1, MAX_PREPARED_ITEMS - activeFolder.drafts.length)}
        startNumber={activeFolder.drafts.length + 1}
        targets={moduleFolders.map((f) => ({ id: f.id, name: f.name, count: f.count }))}
        defaultTargetId={paperDefaultTarget}
        newPracticeName={paperNewName}
        showNewOption={!existingDaily}
        onClose={() => setPaperOpen(false)}
        onAdd={handleAddPaperDrafts}
      />
      <RealPreviewDialog
        title={activeSummary?.name ?? '试卷预览'}
        folder={previewOpen ? activeFolder : null}
        onClose={() => setPreviewOpen(false)}
      />
      {bankOpen && (
        <Suspense fallback={null}>
          <BankPicker
            room={Math.max(1, MAX_PREPARED_ITEMS - activeFolder.drafts.length)}
            onPick={(drafts) => void handleAddDrafts(drafts)}
            onClose={() => setBankOpen(false)}
          />
        </Suspense>
      )}
      <ConfirmDialog config={confirm} onClose={() => setConfirm(null)} />
    </div>
  );
}
