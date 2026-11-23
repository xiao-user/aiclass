import { Empty, EmptyHeader, EmptyMedia, EmptyTitle } from '@/components/ui/empty';
import { Button } from '@/components/ui/button';
import { Card } from '@/components/ui/card';
import { Field, FieldLabel } from '@/components/ui/field';
import { Checkbox } from '@/components/ui/checkbox';
import { IconBook, IconFolder1, IconFolderOpen, IconScreenCapture, IconPencilLine } from '@/design/icons';

import { useLayoutEffect, useRef, useState } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import type { BoardView } from '../../../../shared/board-view';
import { EMPTY_PREPARED, MAX_PREPARED_ITEMS } from '../../../../shared/prepared';
import { captureScreen, run, useBoardView } from '../../api';
import { Segmented, Sheet } from '../../design/components';
import { WindowControls, WindowDragHint } from '../../design/WindowControls';
import { BankPicker } from '../check/BankPicker';
import { emptyDraft, fromPrepared, ItemEditor, toInput, type Draft } from '../check/ItemEditor';
import { PreparedQuestion } from './PreparedQuestion';
import { FolderNameForm } from './FolderNameForm';
import { MathText } from '../../design/MathText';
import { strings } from '../../strings';

export function PreparedApp() {
  const view = useBoardView();
  if (!view?.preparation) return null;
  return <PreparedWorkspace key={view.preparation.activeId} view={view} />;
}

function PreparedWorkspace({ view }: { readonly view: BoardView }) {
  const [sending, setSending] = useState(false);
  const [selectedId, setSelectedId] = useState<string>();
  const [action, setAction] = useState<'delete' | 'bank' | null>(null);
  const [editing, setEditing] = useState<{ index: number; draft: Draft } | null>(null);
  const [removed, setRemoved] = useState<{ index: number; item: ItemDraftInput } | null>(null);
  const [busy, setBusy] = useState(false);
  const pending = useRef(false);
  const selectedFolder = useRef<HTMLButtonElement>(null);
  const selectedQuestion = useRef<HTMLButtonElement>(null);
  useLayoutEffect(() => {
    selectedFolder.current?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
  }, []);
  useLayoutEffect(() => {
    selectedQuestion.current?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
    if (selectedId)
      document.getElementById(`prepared-question-${selectedId}`)?.scrollIntoView({ block: 'start', inline: 'nearest' });
  }, [selectedId, view.prepared?.drafts.length]);
  if (!view.preparation) return null;
  const library = view.preparation;
  const folder = library.folders.find((item) => item.id === library.activeId)!;
  const prepared = view.prepared ?? EMPTY_PREPARED;
  const selectedIndex = Math.max(
    0,
    prepared.drafts.findIndex((item) => item.problemId === selectedId),
  );
  const live = view.lesson !== null && !view.lesson.ended;
  const execute = async (task: () => Promise<boolean>) => {
    if (pending.current) return false;
    pending.current = true;
    setBusy(true);
    try {
      return await task();
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  const save = (drafts: readonly ItemDraftInput[]) =>
    execute(() =>
      run({ c: 'prepared.save', folderId: folder.id, revision: folder.revision, value: { ...prepared, drafts } }),
    );
  return (
    <div className="app prepared-app">
      <div className="prepared-browser" key={folder.id}>
        <section className="prepared-library" aria-label="备课资料">
          <aside className="prepared-folders" aria-label="备课文件夹">
            <h2 className="prepared-rail-title">文件夹</h2>
            <nav className="prepared-folder-list" aria-label="文件夹列表">
              {library.folders.map((item) => (
                <Button
                  key={item.id}
                  variant={item.id === folder.id ? 'secondary' : 'ghost'}
                  className="prepared-folder-select"
                  aria-label={`${item.name}（${item.count}）`}
                  ref={item.id === folder.id ? selectedFolder : undefined}
                  aria-pressed={item.id === folder.id}
                  onClick={() => void run({ c: 'prepared.select', folderId: item.id })}
                  disabled={busy}
                >
                  {item.id === folder.id ? <IconFolderOpen aria-hidden="true" /> : <IconFolder1 aria-hidden="true" />}
                  <span className="prepared-folder-name" title={item.name}>
                    {item.name}
                  </span>
                  <span className="prepared-folder-count">{item.count}</span>
                </Button>
              ))}
            </nav>
            <div className="prepared-folder-actions" role="group" aria-label="文件夹操作">
              <FolderNameForm
                create
                initialName={new Date().toLocaleDateString('zh-CN')}
                busy={busy}
                onSave={(name) => execute(() => run({ c: 'prepared.create', name }))}
              />
              <FolderNameForm
                initialName={folder.name}
                busy={busy}
                onSave={(name) => execute(() => run({ c: 'prepared.rename', folderId: folder.id, name }))}
              />
              <Button variant="secondary" onClick={() => setAction('delete')} disabled={busy}>
                删除文件夹
              </Button>
            </div>
          </aside>
          <section className="prepared-outline" aria-labelledby="prepared-outline-title">
            <h2 className="prepared-rail-title" id="prepared-outline-title">
              题目目录
            </h2>
            <nav className="prepared-question-list" aria-label="题目目录">
              {prepared.drafts.map((item, index) => {
                const kind = strings.kinds[item.kind];
                const summary =
                  item.source === 'screenshot'
                    ? `${kind.endsWith('题') ? kind : `${kind}题`}-截图题`
                    : item.stem || kind;
                return (
                  <Button
                    key={item.problemId}
                    variant="ghost"
                    className="prepared-question-item"
                    aria-label={`预览第 ${index + 1} 题`}
                    aria-pressed={index === selectedIndex}
                    ref={index === selectedIndex ? selectedQuestion : undefined}
                    onClick={() => {
                      if (selectedId === item.problemId)
                        document
                          .getElementById(`prepared-question-${item.problemId}`)
                          ?.scrollIntoView({ block: 'start', inline: 'nearest' });
                      else setSelectedId(item.problemId);
                    }}
                  >
                    <span className="prepared-index">{String(index + 1).padStart(2, '0')}</span>
                    <span className="prepared-question-summary">
                      <MathText text={summary} />
                    </span>
                  </Button>
                );
              })}
            </nav>
          </section>
        </section>
        <section className="prepared-preview" aria-label="题目预览">
          {!prepared.drafts.length ? (
            <Empty className="prepared-empty">
              <EmptyHeader>
                <EmptyMedia variant="icon">
                  <IconBook aria-hidden="true" />
                </EmptyMedia>
                <EmptyTitle>还没有题目</EmptyTitle>
              </EmptyHeader>
            </Empty>
          ) : (
            <div className="prepared-detail">
              {prepared.drafts.map((item, index) => (
                <Card
                  key={item.problemId}
                  id={`prepared-question-${item.problemId}`}
                  className="prepared-question bg-background"
                  role="article"
                  aria-label={`第 ${index + 1} 题`}
                >
                  <PreparedQuestion
                    item={item}
                    index={index}
                    actions={
                      <>
                        <Button
                          variant="secondary"
                          onClick={() => setEditing({ index, draft: fromPrepared(item) })}
                          disabled={busy}
                          aria-label={`编辑第 ${index + 1} 题`}
                        >
                          编辑
                        </Button>
                        <Button
                          variant="ghost"
                          onClick={() =>
                            void save(prepared.drafts.filter((_, i) => i !== index)).then((ok) => {
                              if (ok) setRemoved({ index, item });
                            })
                          }
                          disabled={busy}
                          aria-label={`移除第 ${index + 1} 题`}
                        >
                          移除
                        </Button>
                      </>
                    }
                  />
                </Card>
              ))}
            </div>
          )}
        </section>
      </div>
      <footer className="prepared-footer window-footer">
        <div className="prepared-footer-send">
          {removed && (
            <Button
              size="lg"
              variant="secondary"
              onClick={() => {
                const next = [...prepared.drafts];
                next.splice(Math.min(removed.index, next.length), 0, removed.item);
                void save(next).then((ok) => {
                  if (ok) setRemoved(null);
                });
              }}
              disabled={busy || prepared.drafts.length >= MAX_PREPARED_ITEMS}
            >
              撤销移除
            </Button>
          )}
          <Button
            size="lg"
            variant="default"
            onClick={() => setSending(true)}
            disabled={busy || !prepared.drafts.length}
          >
            发送题目
          </Button>
          <WindowDragHint />
        </div>
        <nav className="prepared-add-tools" aria-label="添加题目">
          <Button
            size="lg"
            variant="secondary"
            onClick={() => setAction('bank')}
            disabled={busy || prepared.drafts.length >= MAX_PREPARED_ITEMS}
          >
            <IconBook aria-hidden="true" />
            从题库添加
          </Button>
          <Button
            size="lg"
            variant="secondary"
            onClick={() => void captureScreen()}
            disabled={busy || prepared.drafts.length >= MAX_PREPARED_ITEMS}
          >
            <IconScreenCapture aria-hidden="true" />
            截图添加
          </Button>
          <Button
            size="lg"
            variant="secondary"
            onClick={() => setEditing({ index: -1, draft: emptyDraft('live') })}
            disabled={busy || prepared.drafts.length >= MAX_PREPARED_ITEMS}
          >
            <IconPencilLine aria-hidden="true" />
            现场添加
          </Button>
        </nav>
        <WindowControls view={view} />
      </footer>
      {action === 'bank' && (
        <BankPicker
          room={MAX_PREPARED_ITEMS - prepared.drafts.length}
          onClose={() => setAction(null)}
          onPick={(picked) => {
            const next = [
              ...prepared.drafts,
              ...picked.filter((item) => !prepared.drafts.some((old) => old.problemId === item.problemId)),
            ];
            void save(next).then((ok) => {
              if (ok) setAction(null);
            });
          }}
        />
      )}
      {action === 'delete' && (
        <Sheet
          title={`删除“${folder.name}”？`}
          onClose={() => setAction(null)}
          size="md"
          className="prepared-confirm-dialog dialog-surface"
          footer={
            <>
              <Button variant="secondary" onClick={() => setAction(null)} disabled={busy}>
                取消
              </Button>

              <Button
                variant="destructive"
                onClick={() =>
                  void execute(() => run({ c: 'prepared.delete', folderId: folder.id })).then((ok) => {
                    if (ok) setAction(null);
                  })
                }
                disabled={busy}
              >
                删除
              </Button>
            </>
          }
        >
          <div>文件夹和其中 {folder.count} 道备课题目将被移除，已发送的课堂记录保留。</div>
        </Sheet>
      )}
      {editing && (
        <Sheet
          title={editing.index < 0 ? '添加题目' : '编辑备课题目'}
          onClose={() => setEditing(null)}
          className="prepared-editor-dialog dialog-surface"
          footer={
            <>
              <Button variant="secondary" onClick={() => setEditing(null)} disabled={busy}>
                取消
              </Button>

              <Button
                variant="default"
                onClick={() => {
                  const input = toInput(editing.draft, Math.max(0, editing.index));
                  if (!input) return;
                  const next =
                    editing.index < 0
                      ? [
                          ...prepared.drafts,
                          { ...input, problemId: `live-${crypto.randomUUID()}`, source: 'teacher' as const },
                        ]
                      : prepared.drafts.map((item, i) =>
                          i === editing.index ? { ...input, problemId: item.problemId } : item,
                        );
                  void save(next).then((ok) => {
                    if (ok) {
                      setSelectedId(next[editing.index < 0 ? next.length - 1 : editing.index]!.problemId);
                      setEditing(null);
                    }
                  });
                }}
                disabled={busy || !toInput(editing.draft, 0)}
              >
                保存题目
              </Button>
            </>
          }
        >
          <ItemEditor
            plain
            index={Math.max(0, editing.index)}
            draft={editing.draft}
            showIndex={false}
            onChange={(patch) => setEditing({ ...editing, draft: { ...editing.draft, ...patch } })}
            onRemove={undefined}
          />
        </Sheet>
      )}
      {sending && (
        <SendFolder
          key={folder.id}
          folderId={folder.id}
          revision={folder.revision}
          name={folder.name}
          prepared={prepared}
          live={live}
          onClose={() => setSending(false)}
        />
      )}
    </div>
  );
}

function SendFolder({
  folderId,
  revision,
  name,
  prepared,
  live,
  onClose,
}: {
  readonly folderId: string;
  readonly revision: number;
  readonly name: string;
  readonly prepared: import('../../../../shared/prepared').PreparedSet;
  readonly live: boolean;
  readonly onClose: () => void;
}) {
  const [timer, setTimer] = useState(String(prepared.timerSeconds ?? 0));
  const [allowChange, setAllowChange] = useState(prepared.allowChange);
  const [busy, setBusy] = useState(false);
  const pending = useRef(false);
  return (
    <Sheet
      title={live ? `发送“${name}”` : '当前不在课堂，是否进入课堂并发送？'}
      onClose={onClose}
      size="md"
      className="prepared-confirm-dialog dialog-surface"
      footer={
        <>
          <Button variant="secondary" onClick={onClose} disabled={busy}>
            取消
          </Button>

          <Button
            variant="default"
            onClick={() => {
              if (pending.current) return;
              pending.current = true;
              setBusy(true);
              void run({
                c: 'prepared.save',
                folderId,
                revision,
                value: { ...prepared, timerSeconds: timer === '0' ? null : Number(timer), allowChange },
              })
                .then(async (saved) => {
                  if (saved && (await run({ c: 'prepared.publish', folderId, startLesson: !live }))) onClose();
                })
                .finally(() => {
                  pending.current = false;
                  setBusy(false);
                });
            }}
            disabled={busy || !prepared.drafts.length}
          >
            {live ? '确认发送全部题目' : '进入课堂并发送'}
          </Button>
        </>
      }
    >
      <div>共 {prepared.drafts.length} 道题</div>
      <Segmented
        wrap
        label="作答限时"
        value={timer}
        onChange={setTimer}
        options={['0', '60', '300', '600', '1200', '2400'].map((value) => ({
          value,
          label: value === '0' ? '不限时' : `${Number(value) / 60} 分钟`,
        }))}
      />
      <Field orientation="horizontal">
        <Checkbox
          id="check-preparedapp-1"
          checked={allowChange}
          onCheckedChange={(checked) => setAllowChange(checked === true)}
        />
        <FieldLabel htmlFor="check-preparedapp-1">允许改答</FieldLabel>
      </Field>
    </Sheet>
  );
}
