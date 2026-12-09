import { useEffect, useRef, useState } from 'react';
import type { ExerciseStatistics } from '../../../../shared/exercise-statistics';
import type { PracticeModule, PreparedFolderSummary } from '../../../../shared/prepared';
import { RawButton } from '@/components/ui/primitives';
import {
  IconBarChart,
  IconCalendarClock,
  IconEye,
  IconFileText,
  IconListChecks,
  IconMoreHorizontal,
  IconPencilLine,
  IconPlay,
  IconPlusMedium,
  IconTrash,
} from '@/design/icons';
import { formatTimestamp, matchingRunForFolder } from './real-adapter';
import { fmtTime, percentage } from './types';
import { ActionButton, coverForSubject, useElapsed } from './ui';

export function RealListHero({ module }: { module: PracticeModule }) {
  return (
    <div className="mx-auto flex max-w-[1180px] flex-wrap items-end justify-between gap-6 px-5 pt-8 md:px-8 md:pt-12">
      <h1 className="font-serif text-[34px] leading-tight font-semibold md:text-[40px]">
        {module === 'quiz' ? '随堂测练' : '互动答题'}
      </h1>
    </div>
  );
}

export function RealSessionBanner({
  title,
  startedAt,
  done,
  total,
  count,
  onResume,
}: {
  title: string;
  startedAt: number;
  done: number;
  total: number;
  count: number;
  onResume: () => void;
}) {
  const elapsed = useElapsed(startedAt);
  return (
    <div className="mx-auto max-w-[1180px] px-5 pt-6 md:px-8">
      <div className="animate-rise flex flex-wrap items-center gap-x-5 gap-y-3 rounded-[22px] bg-hero px-5 py-4 text-hero-fg shadow-card md:px-6">
        <span className="relative flex size-2.5">
          <span className="absolute inset-0 animate-ping rounded-full bg-live-dot opacity-70" />
          <span className="relative size-2.5 rounded-full bg-live-dot" />
        </span>
        <div className="min-w-0 flex-1">
          <div className="truncate font-medium">
            正在作答 · {title}
            <span className="ml-2 text-white/55">{count} 道题</span>
          </div>
          <div className="mt-0.5 text-xs text-white/55 tabular-nums">
            已提交 {done}/{total} 人 · 计时 {fmtTime(elapsed)}
          </div>
        </div>
        <RawButton
          type="button"
          onClick={onResume}
          className="rounded-full bg-white px-5 py-2 text-sm font-semibold text-hero transition hover:bg-white/90"
        >
          返回作答
        </RawButton>
      </div>
    </div>
  );
}

export interface RealListHandlers {
  onStart: (folder: PreparedFolderSummary) => void;
  onOpenDetail: (folder: PreparedFolderSummary) => void;
  onReport: (exerciseId: string) => void;
  onPreview: (folder: PreparedFolderSummary) => void;
  onRename: (folder: PreparedFolderSummary) => void;
  onDelete: (folder: PreparedFolderSummary) => void;
  onResume: () => void;
  onCreate: () => void;
}

export default function RealPracticeList({
  module,
  folders,
  liveTitle,
  exercises,
  ...handlers
}: {
  module: PracticeModule;
  folders: readonly PreparedFolderSummary[];
  liveTitle: string | null;
  exercises: readonly ExerciseStatistics[];
} & RealListHandlers) {
  return (
    <div className="mx-auto max-w-[1180px] px-5 pt-6 pb-16 md:px-8 md:pt-8">
      {folders.length ? (
        <ul className="space-y-3">
          {folders.map((folder, i) => (
            <li key={folder.id} className="animate-rise" style={{ animationDelay: `${i * 40}ms` }}>
              <RealPracticeCard
                module={module}
                folder={folder}
                isLive={liveTitle !== null && liveTitle.trim() === folder.name.trim()}
                run={matchingRunForFolder(folder, exercises)}
                {...handlers}
              />
            </li>
          ))}
        </ul>
      ) : (
        <div className="grid place-items-center rounded-[28px] border border-dashed border-line bg-surface/60 py-20 text-center">
          <IconFileText className="size-8 text-faint" />
          <p className="mt-3 text-sm text-muted-foreground">暂无{module === 'quiz' ? '随堂测练' : '互动答题'}</p>
          <RawButton
            type="button"
            onClick={handlers.onCreate}
            className="mt-5 flex items-center gap-1.5 rounded-full bg-primary px-5 py-2 text-sm font-semibold text-primary-foreground shadow-accent transition hover:brightness-110"
          >
            <IconPlusMedium className="size-4" />
            创建练习
          </RawButton>
        </div>
      )}
    </div>
  );
}

function RealPracticeCard({
  module,
  folder,
  isLive,
  run,
  onStart,
  onOpenDetail,
  onReport,
  onPreview,
  onRename,
  onDelete,
  onResume,
}: {
  module: PracticeModule;
  folder: PreparedFolderSummary;
  isLive: boolean;
  run?: ExerciseStatistics | undefined;
} & Omit<RealListHandlers, 'onCreate'>) {
  const cover = coverForSubject(folder.subject);
  const interactive = module === 'interactive';
  const hasData = run !== undefined;
  const [menu, setMenu] = useState(false);
  const menuRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!menu) return;
    const close = (e: PointerEvent) => !menuRef.current?.contains(e.target as Node) && setMenu(false);
    document.addEventListener('pointerdown', close);
    return () => document.removeEventListener('pointerdown', close);
  }, [menu]);

  const item = (fn: () => void) => () => {
    setMenu(false);
    fn();
  };

  const statusTone = isLive
    ? 'bg-primary text-primary-foreground'
    : hasData
      ? 'bg-correct-soft text-correct'
      : 'bg-line-2 text-muted-foreground';
  const statusLabel = isLive ? '作答中' : hasData ? '已答' : '未答';
  const accuracy = run ? percentage(run.right, run.right + run.wrong + run.missing) : null;

  return (
    <article
      className={`relative flex flex-wrap items-center gap-5 rounded-[24px] border bg-surface p-4 pr-5 shadow-card transition md:flex-nowrap md:gap-6 md:p-5 md:pr-6 ${
        isLive ? 'border-primary/40 ring-4 ring-primary/10' : 'border-line'
      } ${menu ? 'z-20' : ''}`}
    >
      <RawButton
        type="button"
        onClick={() => onOpenDetail(folder)}
        aria-label={`进入 ${folder.name}`}
        className={`relative grid h-[88px] w-[120px] shrink-0 place-items-center overflow-hidden rounded-2xl text-white transition hover:brightness-105 ${cover.bgClass}`}
      >
        <span className="cover-dots absolute inset-0 opacity-20" />
        <span className="absolute -right-6 -bottom-8 size-24 rounded-full bg-white/15" />
        <span className="relative font-serif text-[34px] font-semibold">{cover.glyph}</span>
      </RawButton>

      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-2.5">
          <RawButton
            type="button"
            onClick={() => onOpenDetail(folder)}
            className="truncate text-left text-[19px] font-semibold text-ink transition hover:text-primary"
          >
            {folder.name}
          </RawButton>
          <span className={`flex items-center gap-1.5 rounded-full px-2.5 py-0.5 text-xs font-medium ${statusTone}`}>
            {isLive && <span className="size-1.5 animate-pulse rounded-full bg-white" />}
            {statusLabel}
          </span>
        </div>
        <div className="mt-2.5 flex flex-wrap items-center gap-x-4 gap-y-1.5 text-sm text-muted-foreground">
          <span>{folder.count} 道题</span>
          {folder.updatedAt > 0 && (
            <span className="flex items-center gap-1.5 tabular-nums">
              <IconCalendarClock className="size-3.5" />
              {formatTimestamp(folder.updatedAt)}
            </span>
          )}
          {run && accuracy !== null && (
            <span className="flex items-center gap-3 text-ink-2">
              <span className="h-3 w-px bg-line" />
              正确率 <b className="font-semibold text-ink">{accuracy}%</b>
              <span className="text-muted-foreground">提交 {run.participants} 人</span>
            </span>
          )}
        </div>
      </div>

      <div className="flex w-full items-center justify-end gap-2 md:w-auto">
        {interactive ? (
          <ActionButton
            variant="outline"
            onClick={() => onOpenDetail(folder)}
            icon={<IconListChecks className="size-4" />}
          >
            选题练习
          </ActionButton>
        ) : (
          <ActionButton
            variant="outline"
            onClick={() => onOpenDetail(folder)}
            icon={<IconPencilLine className="size-4" />}
          >
            编辑题目
          </ActionButton>
        )}
        {isLive ? (
          <ActionButton variant="accent" onClick={onResume} icon={<IconPlay className="size-3.5 fill-current" />}>
            返回作答
          </ActionButton>
        ) : hasData && run ? (
          <ActionButton variant="ink" onClick={() => onReport(run.id)} icon={<IconBarChart className="size-4" />}>
            查看报告
          </ActionButton>
        ) : (
          <ActionButton
            variant="accent"
            disabled={folder.count === 0}
            onClick={() => onStart(folder)}
            icon={<IconPlay className="size-3.5 fill-current" />}
          >
            开始练习
          </ActionButton>
        )}
        <div ref={menuRef} className="relative">
          <RawButton
            type="button"
            aria-label="更多操作"
            aria-haspopup="menu"
            aria-expanded={menu}
            onClick={() => setMenu((v) => !v)}
            className="grid size-10 place-items-center rounded-full text-ink-2 transition hover:bg-line-2"
          >
            <IconMoreHorizontal className="size-5" />
          </RawButton>
          {menu && (
            <div
              role="menu"
              className="animate-rise absolute top-full right-0 mt-2 w-48 rounded-2xl border border-line bg-surface p-1.5 shadow-pop"
            >
              <MenuItem icon={<IconEye className="size-4" />} onClick={item(() => onPreview(folder))}>
                预览题目
              </MenuItem>
              <MenuItem icon={<IconPencilLine className="size-4" />} onClick={item(() => onRename(folder))}>
                重命名
              </MenuItem>
              <MenuItem
                icon={<IconTrash className="size-4" />}
                danger
                disabled={isLive}
                onClick={item(() => onDelete(folder))}
              >
                删除练习
              </MenuItem>
            </div>
          )}
        </div>
      </div>
    </article>
  );
}

function MenuItem({
  children,
  icon,
  onClick,
  danger,
  disabled,
}: {
  children: React.ReactNode;
  icon: React.ReactNode;
  onClick: () => void;
  danger?: boolean;
  disabled?: boolean;
}) {
  return (
    <RawButton
      role="menuitem"
      type="button"
      disabled={disabled}
      onClick={onClick}
      className={`flex w-full items-center gap-2.5 rounded-xl px-3 py-2.5 text-left text-sm transition disabled:pointer-events-none disabled:opacity-40 ${
        danger ? 'text-wrong hover:bg-wrong-soft' : 'text-ink-2 hover:bg-line-2'
      }`}
    >
      {icon}
      {children}
    </RawButton>
  );
}
