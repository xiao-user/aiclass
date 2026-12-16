import { useState } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import {
  DEFAULT_PRACTICE_SUBJECT,
  PRACTICE_SUBJECTS,
  type PracticeModule,
  type PreparedSet,
} from '../../../../shared/prepared';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { RawButton } from '@/components/ui/primitives';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { ToggleGroup, ToggleGroupItem } from '@/components/ui/toggle-group';
import { IconCheckmark1, IconClock, IconPlay } from '@/design/icons';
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
  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent aria-describedby={undefined} className="sm:max-w-[520px]">
        {open && (
          <CreatePracticeBody
            defaultModule={defaultModule}
            defaultSubject={defaultSubject}
            onCancel={onClose}
            onCreate={onCreate}
          />
        )}
      </DialogContent>
    </Dialog>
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
    <>
      <DialogHeader>
        <div className="text-xs font-medium tracking-[0.16em] text-muted-foreground">新建练习</div>
        <DialogTitle className="text-lg">创建练习</DialogTitle>
      </DialogHeader>

      <div className="space-y-5 py-1">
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
                  className={`flex flex-col items-start rounded-xl border p-3.5 text-left transition ${
                    sel
                      ? 'border-primary bg-brand-3/60 ring-2 ring-primary/20'
                      : 'border-border bg-card hover:border-slate-10'
                  }`}
                >
                  <span className="flex items-center gap-2 text-sm font-semibold text-foreground">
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
          <ToggleGroup
            type="single"
            variant="outline"
            value={subject}
            onValueChange={(next) => {
              if (next) setSubject(next);
            }}
            className="flex-wrap"
          >
            {SUBJECTS.map((s) => (
              <ToggleGroupItem key={s} value={s}>
                {s}
              </ToggleGroupItem>
            ))}
          </ToggleGroup>
        </div>

        <div>
          <label htmlFor="practice-name-input" className="mb-2 block text-xs font-medium text-muted-foreground">
            练习名称
          </label>
          <Input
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
            className="h-10"
          />
        </div>
      </div>

      <DialogFooter>
        <Button type="button" size="lg" variant="secondary" onClick={onCancel}>
          取消
        </Button>
        <Button type="button" size="lg" disabled={!name.trim() || busy} onClick={() => void submit()}>
          {busy ? '创建中…' : '创建并进入'}
        </Button>
      </DialogFooter>
    </>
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
  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent aria-describedby={undefined} className="sm:max-w-[440px]">
        {open && <RenameFolderBody initialName={initialName} onCancel={onClose} onConfirm={onConfirm} />}
      </DialogContent>
    </Dialog>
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
    <>
      <DialogHeader>
        <DialogTitle className="text-lg">重命名练习</DialogTitle>
      </DialogHeader>
      <Input
        type="text"
        autoFocus
        maxLength={60}
        value={name}
        onChange={(e) => setName(e.target.value)}
        onKeyDown={(e) => {
          if (e.key === 'Enter') void submit();
        }}
        className="h-10"
      />
      <DialogFooter>
        <Button type="button" size="lg" variant="secondary" onClick={onCancel}>
          取消
        </Button>
        <Button type="button" size="lg" disabled={!name.trim() || busy} onClick={() => void submit()}>
          保存
        </Button>
      </DialogFooter>
    </>
  );
}

const TIMER_PRESETS = [
  { label: '不限时', value: 'none', seconds: null },
  { label: '1 分钟', value: '60', seconds: 60 },
  { label: '3 分钟', value: '180', seconds: 180 },
  { label: '5 分钟', value: '300', seconds: 300 },
  { label: '10 分钟', value: '600', seconds: 600 },
  { label: '15 分钟', value: '900', seconds: 900 },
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
  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent aria-describedby={undefined} className="sm:max-w-[460px]">
        {open && (
          <SettingsBody timerSeconds={timerSeconds} allowChange={allowChange} onCancel={onClose} onSave={onSave} />
        )}
      </DialogContent>
    </Dialog>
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
    <>
      <DialogHeader>
        <DialogTitle className="text-lg">练习设置</DialogTitle>
      </DialogHeader>

      <div className="space-y-5 py-1">
        <div>
          <div className="mb-2.5 flex items-center gap-1.5 text-xs font-medium text-muted-foreground">
            <IconClock className="size-3.5" /> 答题限时
          </div>
          <ToggleGroup
            type="single"
            variant="outline"
            value={seconds === null ? 'none' : String(seconds)}
            onValueChange={(next) => {
              const preset = TIMER_PRESETS.find((p) => p.value === next);
              if (preset) setSeconds(preset.seconds);
            }}
            className="flex-wrap"
          >
            {TIMER_PRESETS.map((preset) => (
              <ToggleGroupItem key={preset.value} value={preset.value}>
                {preset.label}
              </ToggleGroupItem>
            ))}
          </ToggleGroup>
        </div>

        <label className="flex cursor-pointer items-center justify-between gap-4 rounded-lg border border-border bg-slate-2 px-4 py-3">
          <div>
            <div className="text-sm font-medium text-foreground">允许学生提交后修改答案</div>
            <div className="mt-0.5 text-xs text-muted-foreground">结束答题前学生可以重新选择并覆盖提交</div>
          </div>
          <Checkbox checked={change} onCheckedChange={(checked) => setChange(checked === true)} />
        </label>
      </div>

      <DialogFooter>
        <Button type="button" size="lg" variant="secondary" onClick={onCancel}>
          取消
        </Button>
        <Button type="button" size="lg" disabled={busy} onClick={() => void submit()}>
          保存设置
        </Button>
      </DialogFooter>
    </>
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
  return (
    <Dialog open={open} onOpenChange={(next) => !next && onClose()}>
      <DialogContent
        aria-describedby={undefined}
        className="flex max-h-[min(780px,92dvh)] w-[min(660px,calc(100vw-32px))] max-w-none flex-col gap-0 overflow-hidden p-0 sm:max-w-[660px]"
      >
        {open && (
          <PaperPracticeBody
            room={room}
            startNumber={startNumber}
            targets={targets}
            defaultTargetId={defaultTargetId}
            newPracticeName={newPracticeName}
            showNewOption={showNewOption}
            onCancel={onClose}
            onAdd={onAdd}
          />
        )}
      </DialogContent>
    </Dialog>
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
      <DialogHeader className="border-b border-muted px-6 py-4 pr-14">
        <div className="text-xs text-muted-foreground">无需截图，直接点选设置题型与答案</div>
        <DialogTitle className="text-lg">无题练习</DialogTitle>
      </DialogHeader>
      <div className="scrollbar-thin overscroll-contain min-h-0 flex-1 overflow-y-auto px-6 py-5">
        <BatchFields
          value={batch}
          onChange={setBatch}
          room={room}
          minCount={1}
          startNumber={targetId === NEW_PRACTICE_TARGET ? 1 : startNumber}
        />
      </div>
      {targets && (
        <div className="flex flex-wrap items-center justify-between gap-3 border-t border-muted bg-slate-2/70 px-6 py-3">
          <span className="text-xs font-medium text-muted-foreground">保存位置</span>
          <div className="min-w-0 flex-1 sm:max-w-[420px]">
            <Select value={targetId} onValueChange={setTargetId}>
              <SelectTrigger size="lg" aria-label="保存位置" className="w-full">
                <SelectValue />
              </SelectTrigger>
              <SelectContent>
                {showNewOption && (
                  <SelectItem value={NEW_PRACTICE_TARGET}>{newPracticeName || '今日快速加题'}（新建）</SelectItem>
                )}
                {targets.map((t) => (
                  <SelectItem key={t.id} value={t.id}>
                    {t.name}
                    {t.count !== undefined ? `（${t.count} 题）` : ''}
                  </SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
        </div>
      )}
      <DialogFooter className="mx-0 mb-0 border-t border-muted px-6 py-3.5">
        <Button type="button" size="lg" variant="secondary" onClick={onCancel}>
          取消
        </Button>
        <Button
          type="button"
          size="lg"
          variant="outline"
          disabled={!built.length || busy}
          onClick={() => void submit(false)}
        >
          {busy ? '保存中…' : `添加 ${built.length || batch.count} 题并进入`}
        </Button>
        <Button type="button" size="lg" disabled={!built.length || busy} onClick={() => void submit(true)}>
          <IconPlay className="size-3.5 fill-current" />
          {busy ? '发布中…' : '添加并开始作答'}
        </Button>
      </DialogFooter>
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
  return (
    <Dialog open={folder !== null} onOpenChange={(next) => !next && onClose()}>
      <DialogContent
        aria-describedby={undefined}
        className="flex h-[min(720px,92dvh)] w-[min(760px,calc(100vw-32px))] max-w-none flex-col gap-0 overflow-hidden p-0 sm:max-w-[760px]"
      >
        {folder && (
          <>
            <DialogHeader className="border-b border-muted px-6 py-4 pr-14">
              <div className="text-xs text-muted-foreground">试卷预览 · {folder.drafts.length} 道题</div>
              <DialogTitle className="text-lg">{title}</DialogTitle>
            </DialogHeader>
            <ol className="scrollbar-thin overscroll-contain min-h-0 flex-1 space-y-3 overflow-y-auto px-6 py-5">
              {folder.drafts.length === 0 ? (
                <li className="py-16 text-center text-sm text-muted-foreground">该练习暂无题目</li>
              ) : (
                folder.drafts.map((draft: ItemDraftInput, i) => (
                  <li key={`${draft.problemId}-${i}`} className="flex gap-4 rounded-xl border border-muted p-4">
                    <span className="font-serif text-xl leading-none font-semibold text-slate-10">
                      {String(draft.printedNumber ?? i + 1).padStart(2, '0')}
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="flex flex-wrap items-center gap-2">
                        <Chip>{KIND_LABEL[draft.kind] ?? draft.kind}</Chip>
                        <span className="text-xs text-muted-foreground">答案：{formatAnswerKey(draft.key)}</span>
                      </div>
                      <div className="mt-2 text-[15px] leading-7 text-muted-foreground">
                        <MathText text={formatDraftStem(draft, i)} />
                      </div>
                      {draft.figureUrls.length > 0 && (
                        <div className="mt-2.5 flex flex-wrap gap-2">
                          {draft.figureUrls.map((url, idx) => (
                            <LocalImage
                              key={`${url}-${idx}`}
                              url={url}
                              alt={`第 ${i + 1} 题配图`}
                              className="max-h-40 rounded-lg border border-border object-contain"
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
      </DialogContent>
    </Dialog>
  );
}
