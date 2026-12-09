import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { RawButton } from '@/components/ui/primitives';
import { Progress } from '@/components/ui/progress';
import { IconCheckmark1, IconMaximize, IconPeople2, IconQrCode } from '@/design/icons';
import { useMemo, useState } from 'react';

import type { LessonView, StudentTile } from '../../../../shared/board-view';
import { run, toast } from '../../api';
import { Sheet } from '../../design/components';
import { QrCode } from '../../design/qr';
import { strings } from '../../strings';
import { StudentGrid } from './StudentGrid';

type SeatFilter = 'all' | 'online' | 'unjoined' | 'hand' | 'stuck' | 'submitted';

function deriveRoomCode(lesson: LessonView): string {
  let hash = 2166136261;
  const seed = `${lesson.lessonId}:${lesson.startedAt}`;
  for (let i = 0; i < seed.length; i += 1) {
    hash ^= seed.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const num = 100000 + (Math.abs(hash) % 900000);
  const str = String(num);
  return `${str.slice(0, 3)} ${str.slice(3)}`;
}

export function JoinPanel({
  lesson,
  onOpenStudent,
  onOpenJoinCode,
}: {
  readonly lesson: LessonView;
  readonly onOpenStudent: (student: StudentTile) => void;
  readonly onOpenJoinCode?: () => void;
}) {
  const { joined, roster, online, hands, stuck } = lesson.counts;
  const pendingCount = lesson.pending.length;
  const [filter, setFilter] = useState<SeatFilter>('all');
  const [approvingAll, setApprovingAll] = useState(false);
  const roomCode = useMemo(() => deriveRoomCode(lesson), [lesson]);

  const counts = useMemo(() => {
    const unjoined = lesson.students.filter((s) => s.ref === null).length;
    const submitted = lesson.students.filter((s) => s.openCount > 0 && s.submittedOpen >= s.openCount).length;
    return { unjoined, submitted };
  }, [lesson.students]);

  const filteredStudents = useMemo(() => {
    switch (filter) {
      case 'online':
        return lesson.students.filter((s) => s.ref !== null && s.online);
      case 'unjoined':
        return lesson.students.filter((s) => s.ref === null);
      case 'hand':
        return lesson.students.filter((s) => s.hand);
      case 'stuck':
        return lesson.students.filter((s) => s.stuck);
      case 'submitted':
        return lesson.students.filter((s) => s.openCount > 0 && s.submittedOpen >= s.openCount);
      default:
        return lesson.students;
    }
  }, [filter, lesson.students]);

  async function approveAllPending() {
    if (approvingAll || pendingCount === 0) return;
    setApprovingAll(true);
    try {
      for (const item of lesson.pending) {
        await run({ c: 'join.confirm', pendingId: item.pendingId, accept: true });
      }
      toast(`已全部通过 ${pendingCount} 位学生入班`);
    } finally {
      setApprovingAll(false);
    }
  }

  const filterTabs: readonly { readonly id: SeatFilter; readonly label: string; readonly count: number }[] = [
    { id: 'all', label: '全部', count: lesson.students.length },
    { id: 'online', label: '在线', count: online },
    { id: 'unjoined', label: '未加入', count: counts.unjoined },
    { id: 'hand', label: '举手', count: hands },
    { id: 'stuck', label: '求助', count: stuck },
    { id: 'submitted', label: '已交卷', count: counts.submitted },
  ];

  return (
    <div className="mx-auto grid h-full w-full max-w-[1380px] grid-cols-1 gap-6 px-5 py-4 lg:grid-cols-[340px_1fr]">
      <div className="flex flex-col gap-4">
        <section className="rounded-[24px] bg-hero p-5 text-hero-fg shadow-card" aria-label="课堂入班口令">
          <div className="flex items-center justify-between gap-2">
            <span className="inline-flex items-center gap-2 text-xs font-medium text-white/70">
              <span className="relative flex size-2">
                <span className="absolute inset-0 animate-ping rounded-full bg-live-dot opacity-75" />
                <span className="relative size-2 rounded-full bg-live-dot" />
              </span>
              学生端一键进班 / 口令入班
            </span>
            {onOpenJoinCode && (
              <RawButton
                type="button"
                onClick={onOpenJoinCode}
                className="inline-flex items-center gap-1 rounded-full bg-white/15 px-3 py-1 text-xs font-medium text-white transition hover:bg-white/25"
              >
                <IconMaximize className="size-3.5" aria-hidden="true" />
                全屏投码
              </RawButton>
            )}
          </div>
          <div className="mt-3 font-mono text-4xl font-bold tracking-[0.14em] tabular-nums">{roomCode}</div>
          <p className="mt-2 text-xs text-white/65">同班平板自动推送进入；跨班学生输入口令或扫码即进</p>
        </section>

        <section
          className="rounded-[24px] border border-line bg-surface p-5 shadow-card"
          aria-labelledby="attendance-heading"
        >
          <h2 id="attendance-heading" className="text-sm font-semibold text-muted-foreground">
            课堂出勤实况
          </h2>
          <div className="mt-2 flex items-baseline gap-2">
            <strong className="text-4xl font-bold tabular-nums">{joined}</strong>
            <span className="text-sm text-muted-foreground">{roster > 0 ? `/ ${roster} 人已入班` : '人已入班'}</span>
          </div>
          {roster > 0 && (
            <div className="mt-3">
              <Progress value={(Math.min(joined, roster) / roster) * 100} aria-label="加入进度" />
            </div>
          )}
          <div className="mt-4 grid grid-cols-3 gap-2 text-center">
            <div className="rounded-2xl bg-secondary/70 px-2 py-2.5">
              <div className="text-lg font-bold tabular-nums">{online}</div>
              <div className="text-xs text-muted-foreground">在线</div>
            </div>
            <div className="rounded-2xl bg-secondary/70 px-2 py-2.5">
              <div className="text-lg font-bold tabular-nums">{hands}</div>
              <div className="text-xs text-muted-foreground">举手</div>
            </div>
            <div className="rounded-2xl bg-secondary/70 px-2 py-2.5">
              <div className="text-lg font-bold tabular-nums">{pendingCount}</div>
              <div className="text-xs text-muted-foreground">待确认</div>
            </div>
          </div>
        </section>

        {pendingCount > 0 && (
          <section
            className="rounded-[24px] border border-line bg-surface p-5 shadow-card"
            aria-labelledby="join-requests-heading"
          >
            <div className="mb-3 flex items-center justify-between gap-2">
              <h2 id="join-requests-heading" className="text-sm font-semibold">
                待确认入班 ({pendingCount})
              </h2>
              <Button className="rounded-full" disabled={approvingAll} onClick={() => void approveAllPending()}>
                <IconCheckmark1 data-icon="inline-start" aria-hidden="true" />
                一键全部通过
              </Button>
            </div>
            <ul className="grid max-h-[260px] gap-2 overflow-auto">
              {lesson.pending.map((pending) => (
                <li
                  key={pending.pendingId}
                  className="flex items-center justify-between gap-2 rounded-2xl bg-secondary/60 px-3 py-2"
                >
                  <span className="min-w-0 truncate text-sm font-medium">
                    {pending.seat}号 {pending.name ?? ''}{' '}
                    {pending.rebind && <Badge variant="warning">{strings.rebind}</Badge>}
                  </span>
                  <div className="flex shrink-0 items-center gap-1.5">
                    <Button
                      variant="secondary"
                      onClick={() => void run({ c: 'join.confirm', pendingId: pending.pendingId, accept: false })}
                    >
                      {strings.decline}
                    </Button>
                    <Button
                      variant="default"
                      onClick={() => void run({ c: 'join.confirm', pendingId: pending.pendingId, accept: true })}
                    >
                      {strings.confirm}
                    </Button>
                  </div>
                </li>
              ))}
            </ul>
          </section>
        )}
      </div>

      <section
        className="flex min-h-0 flex-col rounded-[24px] border border-line bg-surface p-5 shadow-card"
        aria-labelledby="classroom-seats-heading"
      >
        <div className="mb-4 flex flex-wrap items-center justify-between gap-3">
          <h2 id="classroom-seats-heading" className="text-lg font-semibold">
            全班座位看板
          </h2>
          <div className="flex flex-wrap items-center gap-1.5" role="tablist" aria-label="座位状态筛选">
            {filterTabs.map((tab) => (
              <RawButton
                key={tab.id}
                type="button"
                role="tab"
                aria-selected={filter === tab.id}
                onClick={() => setFilter(tab.id)}
                className={`rounded-full px-3.5 py-1.5 text-xs font-medium transition ${
                  filter === tab.id
                    ? 'bg-primary text-primary-foreground'
                    : 'bg-secondary/70 text-muted-foreground hover:bg-secondary'
                }`}
              >
                {tab.label} {tab.count}
              </RawButton>
            ))}
          </div>
        </div>
        <div className="min-h-0 flex-1 overflow-auto">
          {filteredStudents.length > 0 ? (
            <StudentGrid students={filteredStudents} onPick={onOpenStudent} />
          ) : (
            <div className="flex h-52 flex-col items-center justify-center gap-2 text-muted-foreground">
              <IconPeople2 className="size-8 opacity-60" aria-hidden="true" />
              <p className="text-sm">
                {lesson.students.length === 0 ? '还没有学生名单，点击底部「名册」快速生成' : '当前筛选条件下暂无学生'}
              </p>
            </div>
          )}
        </div>
      </section>
    </div>
  );
}

export function JoinCodeSheet({ lesson, onClose }: { readonly lesson: LessonView; readonly onClose: () => void }) {
  const roomCode = useMemo(() => deriveRoomCode(lesson), [lesson]);
  return (
    <Sheet
      title="学生扫码 / 输入口令入班"
      size="md"
      onClose={onClose}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            {strings.close}
          </Button>
          <Button
            disabled={lesson.joinLink === null}
            onClick={() =>
              void run({ c: 'join.copyLink' }).then((copied) => {
                if (copied) toast(strings.joinLinkCopied);
              })
            }
          >
            <IconQrCode data-icon="inline-start" aria-hidden="true" />
            {strings.copyJoinLink}
          </Button>
        </>
      }
    >
      <div className="flex flex-col items-center gap-5 py-2 text-center">
        <div className="w-full rounded-2xl bg-hero px-6 py-4 text-hero-fg">
          <div className="text-xs text-white/70">6 位课堂口令</div>
          <div className="mt-1 font-mono text-5xl font-bold tracking-[0.18em] tabular-nums">{roomCode}</div>
        </div>
        {lesson.qr ? (
          <div className="qr-box">
            <QrCode rows={lesson.qr} label={strings.scanToJoin} />
          </div>
        ) : (
          <p className="muted">暂时无法生成加入二维码。</p>
        )}
      </div>
    </Sheet>
  );
}
