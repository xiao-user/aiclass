import { useMemo, useState, type ReactNode } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import type { PreparedSet } from '../../../../shared/prepared';
import { RawButton } from '@/components/ui/primitives';
import { IconCheckmark1, IconClose, IconFileText, IconPlay, IconTrash } from '@/design/icons';
import { LocalImage } from '@/design/LocalImage';
import { MathText } from '@/design/MathText';
import { KIND_LABEL, formatAnswerKey, formatDraftStem } from './real-adapter';
import { rangeLabel } from './types';
import { ActionButton, Chip } from './ui';

interface Props {
  title: string;
  folder: PreparedSet;
  hasLive: boolean;
  onStart: (problemIds?: readonly string[]) => void;
  onRemoveDraft: (problemId: string) => void;
}

export default function RealPracticeDetail({ title, folder, hasLive, onStart, onRemoveDraft }: Props) {
  const [picked, setPicked] = useState<string[]>([]);

  const selected = useMemo(
    () => folder.drafts.map((d) => d.problemId).filter((id) => picked.includes(id)),
    [folder.drafts, picked],
  );
  const allSelected = selected.length === folder.drafts.length && folder.drafts.length > 0;
  const total = folder.drafts.length;

  const toggle = (id: string) =>
    setPicked((prev) => (prev.includes(id) ? prev.filter((x) => x !== id) : [...prev, id]));

  const nos = (ids: string[]) =>
    ids.map((id) => {
      const idx = folder.drafts.findIndex((d) => d.problemId === id);
      return folder.drafts[idx]?.printedNumber ?? idx + 1;
    });

  return (
    <div className="mx-auto max-w-[1180px] space-y-6 px-5 pt-8 pb-28 md:px-8 md:pt-12">
      <section className="flex flex-wrap items-end justify-between gap-6">
        <div>
          <h1 className="font-serif text-[32px] leading-tight font-semibold md:text-[36px]">{title}</h1>
          <div className="mt-3 flex flex-wrap items-center gap-3 text-sm text-muted-foreground">
            <span>共 {total} 道题</span>
            <span className="h-3 w-px bg-line" />
            <span>{folder.timerSeconds ? `限时 ${Math.round(folder.timerSeconds / 60)} 分钟` : '不限时'}</span>
            <span className="h-3 w-px bg-line" />
            <span>{folder.allowChange ? '允许修改答案' : '提交后锁定'}</span>
          </div>
        </div>
      </section>

      {total > 0 && (
        <div className="flex flex-wrap items-center gap-2">
          <Pill onClick={() => setPicked(allSelected ? [] : folder.drafts.map((d) => d.problemId))}>
            {allSelected ? '取消全选' : '全选'}
          </Pill>
        </div>
      )}

      {total === 0 && (
        <div className="grid place-items-center rounded-[28px] border border-dashed border-line bg-surface/60 py-20 text-center">
          <IconFileText className="size-8 text-faint" />
          <p className="mt-3 text-sm text-muted-foreground">
            还没有题目，点击底部栏「截图加题」「从题库添加」或「无题练习」
          </p>
        </div>
      )}

      <ol className="space-y-3">
        {folder.drafts.map((draft: ItemDraftInput, k) => {
          const isSel = selected.includes(draft.problemId);
          return (
            <li
              key={`${draft.problemId}-${k}`}
              className={`animate-rise flex flex-wrap items-center gap-x-5 gap-y-4 rounded-[24px] border bg-surface p-4 shadow-card transition md:flex-nowrap md:py-5 md:pr-7 md:pl-3 ${
                isSel ? 'border-primary ring-4 ring-primary/15' : 'border-line'
              }`}
              style={{ animationDelay: `${k * 30}ms` }}
            >
              <RawButton
                type="button"
                onClick={() => toggle(draft.problemId)}
                aria-pressed={isSel}
                aria-label={`${isSel ? '取消选择' : '选择'}第 ${k + 1} 题`}
                className="group flex min-w-0 flex-1 items-center gap-4 rounded-2xl p-1 text-left"
              >
                <span className="grid size-11 shrink-0 place-items-center">
                  <span
                    className={`grid size-6 place-items-center rounded-lg border-2 transition ${
                      isSel
                        ? 'border-primary bg-primary text-primary-foreground'
                        : 'border-faint/70 group-hover:border-primary'
                    }`}
                  >
                    {isSel && <IconCheckmark1 className="size-4" strokeWidth={3.5} />}
                  </span>
                </span>
                <span className="font-serif text-[34px] leading-none font-semibold text-ink">
                  {String(draft.printedNumber ?? k + 1).padStart(2, '0')}
                </span>
                <span className="min-w-0 flex-1">
                  <span className="flex flex-wrap items-center gap-2 text-xs text-muted-foreground">
                    <Chip>{KIND_LABEL[draft.kind] ?? draft.kind}</Chip>
                    <span>答案：{formatAnswerKey(draft.key)}</span>
                  </span>
                  <span className="mt-2 line-clamp-2 block text-[15px] leading-7 text-ink-2">
                    <MathText text={formatDraftStem(draft, k)} />
                  </span>
                  {draft.figureUrls.length > 0 && (
                    <span className="mt-2 flex flex-wrap gap-2">
                      {draft.figureUrls.map((url, idx) => (
                        <LocalImage
                          key={`${url}-${idx}`}
                          url={url}
                          alt={`第 ${k + 1} 题缩略图`}
                          className="h-16 rounded-xl border border-line object-contain"
                        />
                      ))}
                    </span>
                  )}
                </span>
              </RawButton>

              <div className="flex w-full items-center justify-end gap-2.5 md:w-auto">
                <RawButton
                  type="button"
                  aria-label="删除此题"
                  title="删除此题"
                  onClick={() => onRemoveDraft(draft.problemId)}
                  className="grid size-10 place-items-center rounded-full border border-line text-ink-2 transition hover:border-wrong/40 hover:bg-wrong-soft hover:text-wrong"
                >
                  <IconTrash className="size-4" />
                </RawButton>
                <ActionButton
                  variant="accent"
                  disabled={hasLive}
                  onClick={() => onStart([draft.problemId])}
                  icon={<IconPlay className="size-3.5 fill-current" />}
                >
                  开始作答
                </ActionButton>
              </div>
            </li>
          );
        })}
      </ol>

      {selected.length > 0 && (
        <div className="pointer-events-none sticky bottom-4 z-10 flex justify-center">
          <div className="animate-rise pointer-events-auto flex w-full max-w-[860px] flex-wrap items-center gap-x-5 gap-y-3 rounded-[24px] bg-hero px-5 py-3.5 text-hero-fg shadow-pop">
            <div className="min-w-0 flex-1">
              <div className="flex items-baseline gap-2">
                <span className="text-lg font-semibold tabular-nums">已选 {selected.length} 题</span>
                <span className="truncate text-sm text-white/55">第 {rangeLabel(nos(selected))} 题</span>
              </div>
            </div>
            <div className="flex items-center gap-2">
              <RawButton
                type="button"
                onClick={() => setPicked([])}
                aria-label="取消选择"
                className="grid size-10 place-items-center rounded-full text-white/70 transition hover:bg-white/10 hover:text-white"
              >
                <IconClose className="size-4" />
              </RawButton>
              <RawButton
                type="button"
                disabled={hasLive}
                onClick={() => onStart(selected)}
                className="flex items-center gap-1.5 rounded-full bg-primary py-2.5 pr-5 pl-4 text-sm font-semibold text-primary-foreground shadow-accent transition hover:brightness-110 disabled:opacity-40"
              >
                <IconPlay className="size-3.5 fill-current" />
                {selected.length === total
                  ? '整份开始'
                  : selected.length === 1
                    ? '开始作答'
                    : `一起作答 ${selected.length} 题`}
              </RawButton>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function Pill({ children, onClick, disabled }: { children: ReactNode; onClick: () => void; disabled?: boolean }) {
  return (
    <RawButton
      type="button"
      onClick={onClick}
      disabled={disabled}
      className="rounded-full bg-surface px-4 py-2 text-sm font-medium text-ink-2 ring-1 ring-line transition ring-inset hover:text-ink hover:ring-faint disabled:opacity-40"
    >
      {children}
    </RawButton>
  );
}

export function appendDraftsToFolder(folder: PreparedSet, next: readonly ItemDraftInput[]): PreparedSet {
  return {
    ...folder,
    drafts: [...folder.drafts, ...next],
  };
}
