import { useEffect, useRef, useState } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import {
  DEFAULT_PRACTICE_SUBJECT,
  PRACTICE_SUBJECTS,
  type PracticeModule,
  type PreparedSet,
} from '../../../../shared/prepared';
import { RawButton, RawDialog, RawInput, RawSelect } from '@/components/ui/primitives';
import { IconCheckmark1, IconChevronDown, IconClock, IconClose, IconPlay } from '@/design/icons';
import { LocalImage } from '@/design/LocalImage';
import { MathText } from '@/design/MathText';
import { BatchFields, buildBatchItems, createBatchInput, type BatchInput } from '@/features/check/BatchQuestions';
import { KIND_LABEL, formatAnswerKey, formatDraftStem } from './real-adapter';
import { Chip } from './ui';

const SUBJECTS = PRACTICE_SUBJECTS;

export function CreatePracticeDialog({
  open,
  defaultModule,
  defaultSubject = DEFAULT_PRACTICE_SUBJECT,
  onClose,
  onCreate,
}: {
  open: boolean;
  defaultModule: PracticeModule;
  defaultSubject?: string;
  onClose: () => void;
  onCreate: (input: { name: string; module: PracticeModule; subject?: string }) => Promise<void>;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    else if (!open && d.open) d.close();
  }, [open]);

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="create-practice-title"
      className="m-auto w-[min(520px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop"
    >
      {open && (
        <CreatePracticeBody
          defaultModule={defaultModule}
          defaultSubject={defaultSubject}
          onCancel={() => ref.current?.close()}
          onCreate={onCreate}
        />
      )}
    </RawDialog>
  );
}

function CreatePracticeBody({
  defaultModule,
  defaultSubject,
  onCancel,
  onCreate,
}: {
  defaultModule: PracticeModule;
  defaultSubject: string;
  onCancel: () => void;
  onCreate: (input: { name: string; module: PracticeModule; subject?: string }) => Promise<void>;
}) {
  const [module, setModule] = useState<PracticeModule>(defaultModule);
  const [subject, setSubject] = useState<string>(defaultSubject);
  const [name, setName] = useState('');
  const [busy, setBusy] = useState(false);

  const submit = async () => {
    const trimmed = name.trim();
    if (!trimmed || busy) return;
    setBusy(true);
    try {
      await onCreate({ name: trimmed, module, subject });
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="p-6 md:p-8">
      <div className="flex items-start justify-between gap-4">
        <div>
          <div className="text-xs font-medium tracking-[0.16em] text-muted-foreground">新建练习</div>
          <h2 id="create-practice-title" className="mt-1 font-serif text-[22px] font-semibold">
            创建练习
          </h2>
        </div>
        <form method="dialog">
          <RawButton
            type="submit"
            aria-label="关闭"
            className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
          >
            <IconClose className="size-4" />
          </RawButton>
        </form>
      </div>

      <div className="mt-6 space-y-5">
        <div>
          <div className="mb-2 text-xs font-medium text-muted-foreground">练习类型</div>
          <div className="grid grid-cols-2 gap-2.5">
            {(
              [
                { id: 'quiz', title: '随堂测练', desc: '整份发布，统一计时统计' },
                { id: 'interactive', title: '互动答题', desc: '逐题或选题互动，随时截图加题' },
              ] as const
            ).map((item) => {
              const sel = module === item.id;
              return (
                <RawButton
                  key={item.id}
                  type="button"
                  aria-pressed={sel}
                  onClick={() => setModule(item.id)}
                  className={`flex flex-col items-start rounded-2xl border p-4 text-left transition ${
                    sel
                      ? 'border-primary bg-primary-soft/60 ring-2 ring-primary/20'
                      : 'border-line bg-surface hover:border-faint'
                  }`}
                >
                  <span className="flex items-center gap-2 text-[15px] font-semibold text-ink">
                    {item.title}
                    {sel && <IconCheckmark1 className="size-4 text-primary" />}
                  </span>
                  <span className="mt-1 text-xs text-muted-foreground">{item.desc}</span>
                </RawButton>
              );
            })}
          </div>
        </div>

        <div>
          <div className="mb-2 text-xs font-medium text-muted-foreground">科目</div>
          <div className="flex flex-wrap gap-2">
            {SUBJECTS.map((s) => {
              const sel = subject === s;
              return (
                <RawButton
                  key={s}
                  type="button"
                  aria-pressed={sel}
                  onClick={() => setSubject(s)}
                  className={`rounded-full px-4 py-1.5 text-sm font-medium transition ${
                    sel
                      ? 'bg-hero text-hero-fg'
                      : 'border border-line bg-surface text-ink-2 hover:border-faint hover:text-ink'
                  }`}
                >
                  {s}
                </RawButton>
              );
            })}
          </div>
        </div>

        <div>
          <label htmlFor="practice-name-input" className="mb-2 block text-xs font-medium text-muted-foreground">
            练习名称
          </label>
          <RawInput
            id="practice-name-input"
            type="text"
            autoFocus
            maxLength={60}
            value={name}
            onChange={(e) => setName(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === 'Enter') void submit();
            }}
            placeholder={module === 'quiz' ? '例如：一元二次方程 · 随堂检测' : '例如：课堂互动快问快答'}
            className="w-full rounded-2xl border border-line bg-paper px-4 py-3 text-[15px] text-ink outline-none transition placeholder:text-faint focus:border-primary focus:ring-2 focus:ring-primary/20"
          />
        </div>
      </div>

      <div className="mt-7 flex justify-end gap-2 border-t border-line-2 pt-5">
        <RawButton
          type="button"
          onClick={onCancel}
          className="rounded-full px-5 py-2.5 text-sm font-medium text-ink-2 transition hover:bg-line-2"
        >
          取消
        </RawButton>
        <RawButton
          type="button"
          disabled={!name.trim() || busy}
          onClick={() => void submit()}
          className="rounded-full bg-primary px-6 py-2.5 text-sm font-semibold text-primary-foreground shadow-accent transition hover:brightness-110 disabled:opacity-40"
        >
          {busy ? '创建中…' : '创建并进入'}
        </RawButton>
      </div>
    </div>
  );
}

export function RenameFolderDialog({
  open,
  initialName,
  onClose,
  onConfirm,
}: {
  open: boolean;
  initialName: string;
  onClose: () => void;
  onConfirm: (name: string) => Promise<void>;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    else if (!open && d.open) d.close();
  }, [open]);

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="rename-practice-title"
      className="m-auto w-[min(460px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop"
    >
      {open && (
        <RenameFolderBody initialName={initialName} onCancel={() => ref.current?.close()} onConfirm={onConfirm} />
      )}
    </RawDialog>
  );
}

function RenameFolderBody({
  initialName,
  onCancel,
  onConfirm,
}: {
  initialName: string;
  onCancel: () => void;
  onConfirm: (name: string) => Promise<void>;
}) {
  const [name, setName] = useState(initialName);
  const [busy, setBusy] = useState(false);

  const submit = async () => {
    const trimmed = name.trim();
    if (!trimmed || busy) return;
    setBusy(true);
    try {
      await onConfirm(trimmed);
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="p-6 md:p-7">
      <h2 id="rename-practice-title" className="font-serif text-xl font-semibold">
        重命名练习
      </h2>
      <RawInput
        type="text"
        autoFocus
        maxLength={60}
        value={name}
        onChange={(e) => setName(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Enter') void submit();
        }}
        className="mt-4 w-full rounded-2xl border border-line bg-paper px-4 py-3 text-[15px] text-ink outline-none focus:border-primary focus:ring-2 focus:ring-primary/20"
      />
      <div className="mt-6 flex justify-end gap-2">
        <RawButton
          type="button"
          onClick={onCancel}
          className="rounded-full px-5 py-2.5 text-sm font-medium text-ink-2 transition hover:bg-line-2"
        >
          取消
        </RawButton>
        <RawButton
          type="button"
          disabled={!name.trim() || busy}
          onClick={() => void submit()}
          className="rounded-full bg-primary px-6 py-2.5 text-sm font-semibold text-primary-foreground transition hover:brightness-110 disabled:opacity-40"
        >
          保存
        </RawButton>
      </div>
    </div>
  );
}

const TIMER_PRESETS = [
  { label: '不限时', seconds: null },
  { label: '1 分钟', seconds: 60 },
  { label: '3 分钟', seconds: 180 },
  { label: '5 分钟', seconds: 300 },
  { label: '10 分钟', seconds: 600 },
  { label: '15 分钟', seconds: 900 },
] as const;

export function SettingsDialog({
  open,
  timerSeconds,
  allowChange,
  onClose,
  onSave,
}: {
  open: boolean;
  timerSeconds: number | null;
  allowChange: boolean;
  onClose: () => void;
  onSave: (next: { timerSeconds: number | null; allowChange: boolean }) => Promise<void>;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    else if (!open && d.open) d.close();
  }, [open]);

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="settings-title"
      className="m-auto w-[min(480px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop"
    >
      {open && (
        <SettingsBody
          timerSeconds={timerSeconds}
          allowChange={allowChange}
          onCancel={() => ref.current?.close()}
          onSave={onSave}
        />
      )}
    </RawDialog>
  );
}

function SettingsBody({
  timerSeconds,
  allowChange,
  onCancel,
  onSave,
}: {
  timerSeconds: number | null;
  allowChange: boolean;
  onCancel: () => void;
  onSave: (next: { timerSeconds: number | null; allowChange: boolean }) => Promise<void>;
}) {
  const [seconds, setSeconds] = useState<number | null>(timerSeconds);
  const [change, setChange] = useState(allowChange);
  const [busy, setBusy] = useState(false);

  const submit = async () => {
    if (busy) return;
    setBusy(true);
    try {
      await onSave({ timerSeconds: seconds, allowChange: change });
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="p-6 md:p-8">
      <div className="flex items-center justify-between">
        <h2 id="settings-title" className="font-serif text-xl font-semibold">
          练习设置
        </h2>
        <form method="dialog">
          <RawButton
            type="submit"
            aria-label="关闭"
            className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
          >
            <IconClose className="size-4" />
          </RawButton>
        </form>
      </div>

      <div className="mt-6 space-y-6">
        <div>
          <div className="mb-2.5 flex items-center gap-1.5 text-xs font-medium text-muted-foreground">
            <IconClock className="size-3.5" /> 答题限时
          </div>
          <div className="grid grid-cols-3 gap-2">
            {TIMER_PRESETS.map((preset) => {
              const sel = seconds === preset.seconds;
              return (
                <RawButton
                  key={preset.label}
                  type="button"
                  aria-pressed={sel}
                  onClick={() => setSeconds(preset.seconds)}
                  className={`rounded-2xl border py-2.5 text-sm font-medium transition ${
                    sel
                      ? 'border-primary bg-primary-soft text-primary'
                      : 'border-line bg-surface text-ink-2 hover:border-faint'
                  }`}
                >
                  {preset.label}
                </RawButton>
              );
            })}
          </div>
        </div>

        <div className="flex items-center justify-between rounded-2xl border border-line bg-paper px-4 py-3.5">
          <div>
            <div className="text-sm font-medium text-ink">允许学生提交后修改答案</div>
            <div className="mt-0.5 text-xs text-muted-foreground">结束答题前学生可以重新选择并覆盖提交</div>
          </div>
          <RawButton
            type="button"
            role="switch"
            aria-checked={change}
            onClick={() => setChange((v) => !v)}
            className={`relative h-7 w-12 shrink-0 rounded-full transition ${change ? 'bg-primary' : 'bg-line'}`}
          >
            <span
              className={`absolute top-0.5 left-0.5 size-6 rounded-full bg-white shadow-sm transition-transform ${
                change ? 'translate-x-5' : 'translate-x-0'
              }`}
            />
          </RawButton>
        </div>
      </div>

      <div className="mt-7 flex justify-end gap-2 border-t border-line-2 pt-5">
        <RawButton
          type="button"
          onClick={onCancel}
          className="rounded-full px-5 py-2.5 text-sm font-medium text-ink-2 transition hover:bg-line-2"
        >
          取消
        </RawButton>
        <RawButton
          type="button"
          disabled={busy}
          onClick={() => void submit()}
          className="rounded-full bg-primary px-6 py-2.5 text-sm font-semibold text-primary-foreground transition hover:brightness-110 disabled:opacity-40"
        >
          保存设置
        </RawButton>
      </div>
    </div>
  );
}

export const NEW_PRACTICE_TARGET = '__new__';

export function PaperPracticeDialog({
  open,
  room,
  startNumber,
  targets,
  defaultTargetId,
  newPracticeName,
  showNewOption = true,
  onClose,
  onAdd,
}: {
  open: boolean;
  room: number;
  startNumber: number;
  targets?: readonly { readonly id: string; readonly name: string; readonly count?: number }[];
  defaultTargetId?: string;
  newPracticeName?: string;
  showNewOption?: boolean;
  onClose: () => void;
  onAdd: (drafts: readonly ItemDraftInput[], targetId: string, startImmediately: boolean) => Promise<void>;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (open && !d.open) d.showModal();
    else if (!open && d.open) d.close();
  }, [open]);

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="paper-dialog-title"
      className="m-auto max-h-[min(780px,92dvh)] w-[min(660px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop open:flex open:flex-col"
    >
      {open && (
        <PaperPracticeBody
          room={room}
          startNumber={startNumber}
          targets={targets}
          defaultTargetId={defaultTargetId}
          newPracticeName={newPracticeName}
          showNewOption={showNewOption}
          onCancel={() => ref.current?.close()}
          onAdd={onAdd}
        />
      )}
    </RawDialog>
  );
}

function PaperPracticeBody({
  room,
  startNumber,
  targets,
  defaultTargetId,
  newPracticeName,
  showNewOption,
  onCancel,
  onAdd,
}: {
  room: number;
  startNumber: number;
  targets?: readonly { readonly id: string; readonly name: string; readonly count?: number }[] | undefined;
  defaultTargetId?: string | undefined;
  newPracticeName?: string | undefined;
  showNewOption: boolean;
  onCancel: () => void;
  onAdd: (drafts: readonly ItemDraftInput[], targetId: string, startImmediately: boolean) => Promise<void>;
}) {
  const [batch, setBatch] = useState<BatchInput>(() => createBatchInput(1));
  const [targetId, setTargetId] = useState<string>(defaultTargetId ?? NEW_PRACTICE_TARGET);
  const [busy, setBusy] = useState(false);

  const built = buildBatchItems(batch, room, null, targetId === NEW_PRACTICE_TARGET ? 1 : startNumber);

  const submit = async (startImmediately: boolean) => {
    if (!built.length || busy) return;
    setBusy(true);
    try {
      await onAdd(built, targetId, startImmediately);
    } finally {
      setBusy(false);
    }
  };

  return (
    <>
      <header className="flex items-center justify-between gap-4 border-b border-line-2 px-6 py-5 md:px-8">
        <div>
          <div className="text-xs text-muted-foreground">无需截图，直接点选设置题型与答案</div>
          <h2 id="paper-dialog-title" className="mt-1 font-serif text-xl font-semibold">
            无题练习
          </h2>
        </div>
        <form method="dialog">
          <RawButton
            type="submit"
            aria-label="关闭"
            className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
          >
            <IconClose className="size-4" />
          </RawButton>
        </form>
      </header>
      <div className="scrollbar-thin overscroll-contain min-h-0 flex-1 overflow-y-auto px-6 py-5 md:px-8">
        <BatchFields
          value={batch}
          onChange={setBatch}
          room={room}
          minCount={1}
          startNumber={targetId === NEW_PRACTICE_TARGET ? 1 : startNumber}
        />
      </div>
      {targets && (
        <div className="flex flex-wrap items-center justify-between gap-3 border-t border-line-2 bg-paper/70 px-6 py-3 md:px-8">
          <span className="text-xs font-medium text-muted-foreground">保存位置</span>
          <span className="relative min-w-0 flex-1 sm:max-w-[420px]">
            <RawSelect
              value={targetId}
              onChange={(e) => setTargetId(e.target.value)}
              aria-label="保存位置"
              className="w-full appearance-none rounded-full border border-line bg-surface py-1.5 pr-9 pl-4 text-sm font-medium text-ink shadow-xs outline-none transition hover:border-faint focus-visible:ring-2 focus-visible:ring-primary/40"
            >
              {showNewOption && (
                <option value={NEW_PRACTICE_TARGET}>{newPracticeName || '今日快速加题'}（新建）</option>
              )}
              {targets.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.name}
                  {t.count !== undefined ? `（${t.count} 题）` : ''}
                </option>
              ))}
            </RawSelect>
            <IconChevronDown className="pointer-events-none absolute top-1/2 right-3 size-4 -translate-y-1/2 text-muted-foreground" />
          </span>
        </div>
      )}
      <footer className="flex flex-wrap items-center justify-end gap-2 border-t border-line-2 bg-paper/70 px-6 py-4 md:px-8">
        <RawButton
          type="button"
          onClick={onCancel}
          className="rounded-full px-5 py-2.5 text-sm font-medium text-ink-2 transition hover:bg-line-2"
        >
          取消
        </RawButton>
        <RawButton
          type="button"
          disabled={!built.length || busy}
          onClick={() => void submit(false)}
          className="rounded-full border border-line bg-surface px-5 py-2.5 text-sm font-semibold text-ink transition hover:border-faint hover:bg-line-2/50 disabled:opacity-40"
        >
          {busy ? '保存中…' : `添加 ${built.length || batch.count} 题并进入`}
        </RawButton>
        <RawButton
          type="button"
          disabled={!built.length || busy}
          onClick={() => void submit(true)}
          className="flex items-center gap-1.5 rounded-full bg-primary px-6 py-2.5 text-sm font-semibold text-primary-foreground shadow-accent transition hover:brightness-110 disabled:opacity-40"
        >
          <IconPlay className="size-3.5 fill-current" />
          {busy ? '发布中…' : '添加并开始作答'}
        </RawButton>
      </footer>
    </>
  );
}

export function RealPreviewDialog({
  title,
  folder,
  onClose,
}: {
  title: string;
  folder: PreparedSet | null;
  onClose: () => void;
}) {
  const ref = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    const d = ref.current;
    if (!d) return;
    if (folder && !d.open) d.showModal();
    else if (!folder && d.open) d.close();
  }, [folder]);

  return (
    <RawDialog
      ref={ref}
      onClose={onClose}
      onClick={(e) => e.target === ref.current && ref.current?.close()}
      aria-labelledby="real-preview-title"
      className="m-auto h-[min(720px,92dvh)] w-[min(760px,calc(100vw-32px))] overflow-hidden rounded-[28px] border border-line bg-surface p-0 text-ink shadow-pop open:flex open:flex-col"
    >
      {folder && (
        <>
          <header className="flex items-center justify-between gap-4 border-b border-line-2 px-6 py-5 md:px-8">
            <div>
              <div className="text-xs text-muted-foreground">试卷预览 · {folder.drafts.length} 道题</div>
              <h2 id="real-preview-title" className="mt-1 font-serif text-xl font-semibold">
                {title}
              </h2>
            </div>
            <form method="dialog">
              <RawButton
                type="submit"
                aria-label="关闭预览"
                autoFocus
                className="grid size-10 place-items-center rounded-full bg-line-2 text-ink-2 transition hover:bg-line hover:text-ink"
              >
                <IconClose className="size-4" />
              </RawButton>
            </form>
          </header>
          <ol className="scrollbar-thin overscroll-contain min-h-0 flex-1 space-y-3 overflow-y-auto px-6 py-6 md:px-8">
            {folder.drafts.length === 0 ? (
              <li className="py-16 text-center text-sm text-muted-foreground">该练习暂无题目</li>
            ) : (
              folder.drafts.map((draft: ItemDraftInput, i) => (
                <li key={`${draft.problemId}-${i}`} className="flex gap-4 rounded-2xl border border-line-2 p-4">
                  <span className="font-serif text-xl leading-none font-semibold text-faint">
                    {String(draft.printedNumber ?? i + 1).padStart(2, '0')}
                  </span>
                  <div className="min-w-0 flex-1">
                    <div className="flex flex-wrap items-center gap-2">
                      <Chip>{KIND_LABEL[draft.kind] ?? draft.kind}</Chip>
                      <span className="text-xs text-muted-foreground">答案：{formatAnswerKey(draft.key)}</span>
                    </div>
                    <div className="mt-2 text-[15px] leading-7 text-ink-2">
                      <MathText text={formatDraftStem(draft, i)} />
                    </div>
                    {draft.figureUrls.length > 0 && (
                      <div className="mt-2.5 flex flex-wrap gap-2">
                        {draft.figureUrls.map((url, idx) => (
                          <LocalImage
                            key={`${url}-${idx}`}
                            url={url}
                            alt={`第 ${i + 1} 题配图`}
                            className="max-h-40 rounded-xl border border-line object-contain"
                          />
                        ))}
                      </div>
                    )}
                  </div>
                </li>
              ))
            )}
          </ol>
        </>
      )}
    </RawDialog>
  );
}
