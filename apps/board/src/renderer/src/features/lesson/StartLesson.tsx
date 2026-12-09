import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { RawButton } from '@/components/ui/primitives';
import { Textarea } from '@/components/ui/textarea';
import { Field, FieldDescription, FieldError, FieldLabel } from '@/components/ui/field';
import { IconPlay, IconRadio, IconRotateCcw, IconSettingsSliderHor, IconUserAdd, IconUsers } from '@/design/icons';

import { useEffect, useId, useMemo, useState } from 'react';
import type { DiscoveredClass } from '../../../../shared/ipc-contract';
import type { BoardView } from '../../../../shared/board-view';
import { MAX_ROSTER_TEXT, planRosterAddition } from '../../../../shared/roster-input';
import { board, run, toast } from '../../api';
import { Sheet } from '../../design/components';
import { strings } from '../../strings';

function defaultLessonTitle(): string {
  const now = new Date();
  return `${now.getMonth() + 1}月${now.getDate()}日 课堂`;
}

function buildSeatRosterText(existingSeats: ReadonlySet<string>, targetCount: number): string {
  const lines: string[] = [];
  for (let i = 1; i <= targetCount; i += 1) {
    const seat = String(i);
    if (!existingSeats.has(seat)) lines.push(`${seat} ${seat}号学生`);
  }
  return lines.join('\n');
}

export function StartLesson({ view }: { readonly view: BoardView }) {
  const [title, setTitle] = useState('');
  const [editing, setEditing] = useState(false);
  const [bank, setBank] = useState(false);
  const [starting, setStarting] = useState(false);
  const [generating, setGenerating] = useState(false);
  const roster = view.roster;
  const live = view.lesson !== null && !view.lesson.ended;
  const [classes, setClasses] = useState<readonly DiscoveredClass[]>([]);
  const [error, setError] = useState<string | null>(null);
  const cloud = view.classroomConnection !== undefined;

  useEffect(() => {
    if (cloud) return;
    let mounted = true;
    const refresh = async () => {
      const answer = await board.bank({ q: 'classes' });
      if (!mounted) return;
      if (answer.ok && answer.q === 'classes') {
        setClasses(answer.classes);
        setError(null);
      } else if (!answer.ok) setError(answer.error);
    };
    void refresh();
    const timer = setInterval(() => {
      void refresh();
    }, 15_000);
    return () => {
      mounted = false;
      clearInterval(timer);
    };
  }, [cloud, view.gateway?.url]);

  async function quickGenerateSeats(count: number) {
    if (generating) return;
    const existing = new Set(roster.students.map((s) => s.seat));
    const text = buildSeatRosterText(existing, count);
    if (!text) {
      toast(`已包含 1–${count} 号全部座位`);
      return;
    }
    setGenerating(true);
    try {
      const ok = await run({
        c: 'roster.set',
        text,
        ...(roster.className ? {} : { className: '默认班级' }),
      });
      if (ok) toast(`已补齐至 ${count} 人座位表`);
    } finally {
      setGenerating(false);
    }
  }

  async function startNow() {
    if (starting) return;
    setStarting(true);
    try {
      await run({ c: 'lesson.start', title: title.trim() || defaultLessonTitle() });
    } finally {
      setStarting(false);
    }
  }

  return (
    <div className="mx-auto flex h-full w-full max-w-[920px] flex-col items-center justify-center px-6 py-8">
      <div className="w-full rounded-[28px] border border-line bg-surface p-8 shadow-card md:p-10">
        <div className="flex flex-wrap items-start justify-between gap-4">
          <div>
            <div className="inline-flex items-center gap-2 rounded-full bg-primary-soft px-3.5 py-1 text-sm font-medium text-primary">
              <IconRadio className="size-4" aria-hidden="true" />
              {cloud ? '云课堂已就绪' : '课堂模式'}
            </div>
            <h2 className="mt-3 font-serif text-3xl font-semibold md:text-4xl">
              {roster.className || '准备开始新课堂'}
            </h2>
            <p className="mt-1.5 text-base text-muted-foreground">
              {roster.students.length > 0
                ? `当前班级在册 ${roster.students.length} 名学生 · 开课后自动生成 6 位课堂口令与大屏二维码`
                : '点下方一键生成标准座号，或导入班级姓名表即可开始上课'}
            </p>
          </div>
          <div className="flex items-center gap-2">
            <Button variant="secondary" size="lg" className="rounded-full" onClick={() => setEditing(true)}>
              <IconUserAdd data-icon="inline-start" aria-hidden="true" />
              名册管理 ({roster.students.length})
            </Button>
            {!cloud && (
              <Button variant="secondary" size="lg" className="rounded-full" onClick={() => setBank(true)}>
                <IconSettingsSliderHor data-icon="inline-start" aria-hidden="true" />
                连接设置
              </Button>
            )}
          </div>
        </div>

        {!cloud && classes.length > 0 && (
          <div className="mt-6 grid grid-cols-1 gap-3 sm:grid-cols-2">
            {classes.map((group) => {
              const selected =
                roster.school === group.school && roster.grade === group.grade && roster.className === group.className;
              return (
                <RawButton
                  key={`${group.school}:${group.grade}:${group.className}`}
                  type="button"
                  aria-pressed={selected}
                  className={`flex flex-col items-start gap-1 rounded-2xl border p-4 text-left transition ${
                    selected ? 'border-primary bg-primary-soft/60' : 'border-line bg-secondary/50 hover:bg-secondary'
                  }`}
                  onClick={() =>
                    void run({
                      c: 'class.select',
                      school: group.school,
                      grade: group.grade,
                      className: group.className,
                    })
                  }
                >
                  <span className="text-xs text-muted-foreground">{group.school}</span>
                  <strong className="text-lg font-semibold">
                    {group.grade === 'grade7' ? '七年级' : group.grade === 'grade8' ? '八年级' : '九年级'} ·{' '}
                    {group.className}
                  </strong>
                  <span className="text-sm text-primary">{group.students.length} 人在线</span>
                </RawButton>
              );
            })}
          </div>
        )}
        {!cloud && classes.length === 0 && error && <p className="mt-4 text-sm text-muted-foreground">{error}</p>}

        {roster.students.length === 0 && !live && (
          <div className="mt-6 flex flex-wrap items-center gap-3 rounded-2xl bg-secondary/60 px-5 py-4">
            <IconUsers className="size-5 text-primary" aria-hidden="true" />
            <span className="text-sm font-medium">大屏零打字建座：</span>
            {[30, 40, 50].map((count) => (
              <Button
                key={count}
                type="button"
                variant="secondary"
                className="rounded-full"
                disabled={generating}
                onClick={() => void quickGenerateSeats(count)}
              >
                一键生成 1–{count} 号
              </Button>
            ))}
          </div>
        )}

        {!live && (
          <div className="mt-6">
            <Field>
              <Input
                aria-label={strings.titlePlaceholder}
                value={title}
                maxLength={40}
                onChange={(event) => setTitle(event.target.value)}
                placeholder={`本节标题（留空默认「${defaultLessonTitle()}」）`}
                className="h-12 rounded-2xl px-4 text-base"
                id="input-startlesson-1"
              />
            </Field>
          </div>
        )}

        <div className="mt-7 flex flex-wrap items-center justify-between gap-4">
          {view.resumable ? (
            <Button
              variant="secondary"
              size="lg"
              className="h-13 rounded-full px-6 text-base font-semibold"
              onClick={() => void run({ c: 'lesson.resume' })}
            >
              <IconRotateCcw data-icon="inline-start" aria-hidden="true" />
              {strings.resume}
            </Button>
          ) : (
            <span className="text-sm text-muted-foreground">学生平板登录后将自动发现本班课堂，无需手动配置</span>
          )}
          {!live && (
            <Button
              variant="default"
              size="lg"
              className="h-13 rounded-full px-8 text-base font-semibold shadow-sm"
              disabled={starting}
              onClick={() => void startNow()}
            >
              <IconPlay data-icon="inline-start" aria-hidden="true" />
              {starting ? '正在开课…' : '立即上课'}
            </Button>
          )}
        </div>
      </div>

      {editing && <RosterEditor roster={roster} allowClassEdit={!live} onClose={() => setEditing(false)} />}
      {bank && <GatewayEditor url={view.gateway?.url ?? ''} onClose={() => setBank(false)} />}
    </div>
  );
}

export function RosterEditor(props: {
  readonly roster: BoardView['roster'];
  readonly onClose: () => void;
  readonly allowClassEdit: boolean;
}) {
  const id = useId();
  const [className, setClassName] = useState(props.roster.className);
  const [text, setText] = useState('');
  const [saving, setSaving] = useState(false);
  const addition = useMemo(() => planRosterAddition(text, props.roster.students), [text, props.roster.students]);
  const count = 'students' in addition ? addition.students.length : 0;

  const fillQuickSeats = (target: number) => {
    const existing = new Set(props.roster.students.map((s) => s.seat));
    setText(buildSeatRosterText(existing, target));
  };

  const save = async () => {
    if (saving || count === 0) return;
    setSaving(true);
    const saved = await run({ c: 'roster.set', text, ...(props.allowClassEdit ? { className } : {}) });
    if (saved) props.onClose();
    else setSaving(false);
  };

  return (
    <Sheet
      title="班级名册与座号"
      size="md"
      onClose={props.onClose}
      footer={
        <>
          <Button variant="secondary" onClick={props.onClose} disabled={saving}>
            关闭
          </Button>
          <Button onClick={() => void save()} disabled={saving || count === 0}>
            {saving ? '正在添加…' : count > 0 ? `添加 ${count} 人` : '添加学生'}
          </Button>
        </>
      }
    >
      {props.allowClassEdit && (
        <Field>
          <FieldLabel htmlFor={`${id}-class`}>{strings.classNamePlaceholder}</FieldLabel>
          <Input
            value={className}
            maxLength={40}
            onChange={(event) => setClassName(event.target.value)}
            id={`${id}-class`}
          />
        </Field>
      )}
      <div className="flex flex-wrap items-center gap-2">
        <span className="text-xs text-muted-foreground">快速填充座号：</span>
        {[30, 40, 50].map((n) => (
          <Button key={n} type="button" variant="secondary" onClick={() => fillQuickSeats(n)}>
            1–{n} 号
          </Button>
        ))}
      </div>
      <Field>
        <FieldLabel htmlFor={`${id}-names`}>学生姓名</FieldLabel>
        <Textarea
          value={text}
          onChange={(event) => setText(event.target.value)}
          maxLength={MAX_ROSTER_TEXT}
          className="max-h-44"
          placeholder="输入姓名，或从表格粘贴名单"
          aria-invalid={'error' in addition || undefined}
          aria-describedby={`${id}-hint${'error' in addition ? ` ${id}-error` : ''}`}
          id={`${id}-names`}
        />
        <FieldDescription id={`${id}-hint`}>一行一个姓名，座号自动分配。表格带座号也可以直接贴。</FieldDescription>
        {'error' in addition && <FieldError id={`${id}-error`}>{addition.error}</FieldError>}
        {count === 0 && text.trim() && !('error' in addition) && (
          <FieldDescription role="status">没有新的学生可添加</FieldDescription>
        )}
      </Field>
    </Sheet>
  );
}

function GatewayEditor(props: { readonly url: string; readonly onClose: () => void }) {
  const [url, setUrl] = useState(props.url);
  const [token, setToken] = useState('');
  return (
    <Sheet
      title={strings.bankTitle}
      size="md"
      onClose={props.onClose}
      footer={
        <>
          <Button variant="secondary" onClick={props.onClose}>
            关闭
          </Button>
          <Button
            variant="default"
            onClick={() => {
              void run({ c: 'gateway.set', url, token }).then((ok) => {
                if (ok) props.onClose();
              });
            }}
            disabled={url.trim() === ''}
          >
            {strings.save}
          </Button>
        </>
      }
    >
      <Field>
        <FieldLabel htmlFor="input-startlesson-4">{strings.bankUrl}</FieldLabel>
        <Input
          value={url}
          maxLength={200}
          onChange={(event) => setUrl(event.target.value)}
          placeholder={strings.bankUrlPlaceholder}
          id="input-startlesson-4"
        />
      </Field>
      <Field>
        <FieldLabel htmlFor="input-startlesson-5">{strings.bankToken}</FieldLabel>
        <Input
          type="password"
          value={token}
          maxLength={200}
          onChange={(event) => setToken(event.target.value)}
          id="input-startlesson-5"
        />
      </Field>
    </Sheet>
  );
}
