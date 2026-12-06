import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { board, run, useBoardView } from '../../api';
import { MAX_PREPARED_ITEMS } from '../../../../shared/prepared';
import { LocalImage } from '../../design/LocalImage';
import { BatchFields, emptyBatch, parseBatch } from './BatchQuestions';
import type { BoardView } from '../../../../shared/board-view';
import { emptyDraft, ItemEditor, toInput, type Draft } from './ItemEditor';

export function CaptureEditorApp() {
  const view = useBoardView();
  if (!view?.captureEditor || !view.lastCapture) return null;
  return <CaptureEditor key={view.captureEditor.at} view={view} editor={view.captureEditor} />;
}
function CaptureEditor({
  view,
  editor,
}: {
  readonly view: BoardView;
  readonly editor: NonNullable<BoardView['captureEditor']>;
}) {
  const [draft, setDraft] = useState<Draft>(() => ({ ...emptyDraft('screenshot'), kind: editor.kind }));
  const [batch, setBatch] = useState(emptyBatch);
  const multiple = view.lastCapture?.batch === true;
  const [busy, setBusy] = useState(false);
  const pending = useRef(false);
  const body = useRef<HTMLDivElement>(null);
  const image = editor.image;
  const effective = { ...draft, figureUrl: image?.url ?? null };
  const count = view.prepared?.drafts.length ?? 0;
  const input = toInput(effective, count);
  const parsed = multiple && image ? parseBatch(batch, MAX_PREPARED_ITEMS - count, image.url) : null;
  const inputs = multiple ? (parsed?.items ?? []) : input ? [input] : [];
  const close = () => run({ c: 'capture.editor.close', at: editor.at });
  useEffect(() => {
    const escape = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && !pending.current) {
        event.preventDefault();
        void close();
      }
    };
    window.addEventListener('keydown', escape);
    return () => window.removeEventListener('keydown', escape);
  });
  useLayoutEffect(() => {
    const content = body.current;
    const dialog = content?.parentElement;
    if (!content || !dialog) return;
    let previous = '';
    let frame = 0;
    const measure = () => {
      const height = Math.ceil(dialog.getBoundingClientRect().height + content.scrollHeight - content.clientHeight);
      const width = innerWidth;
      const key = `${width}:${height}`;
      if (height <= 0 || key === previous) return;
      previous = key;
      void board.command({ c: 'capture.editor.size', at: editor.at, width, height }).catch(console.error);
    };
    const observer = new ResizeObserver(() => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(measure);
    });
    for (const element of [dialog, content, ...dialog.children, ...content.children]) observer.observe(element);
    measure();
    return () => {
      observer.disconnect();
      cancelAnimationFrame(frame);
    };
  }, [editor.at, image?.url, editor.error, draft.kind, batch]);
  const save = async () => {
    const source = view.lastCapture;
    const prepared = view.prepared;
    if (pending.current || !source || !prepared || !image || !inputs.length) return;
    pending.current = true;
    setBusy(true);
    try {
      const folderId = source.folderId ?? view.preparation?.activeId;
      const revision = view.preparation?.folders.find((folder) => folder.id === folderId)?.revision;
      if (
        await run({
          c: 'prepared.save',
          at: source.at,
          ...(folderId ? { folderId } : {}),
          ...(revision === undefined ? {} : { revision }),
          value: {
            ...prepared,
            drafts: [
              ...prepared.drafts,
              ...inputs.map((item) => ({ ...item, problemId: `shot-${crypto.randomUUID()}` })),
            ],
          },
        })
      )
        await close();
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  return (
    <>
      <section
        role="dialog"
        aria-label={multiple ? '同图多题' : '设置题目'}
        className="quick-capture-editor dialog-surface"
      >
        <header className="quick-capture-editor-heading">
          <h2>{multiple ? '同图多题' : '设置题目'}</h2>
          <Badge variant="secondary">截图题</Badge>
        </header>
        <div ref={body} className="quick-capture-editor-body">
          {!image && (
            <div
              className="capture-image-pending muted"
              style={{ aspectRatio: `${editor.width} / ${editor.height}` }}
              role={editor.error ? 'alert' : 'status'}
            >
              {editor.error ?? '正在读取截图…'}
            </div>
          )}
          {!editor.error && multiple && (
            <>
              {image && (
                <LocalImage
                  className="shot-preview batch-capture-preview"
                  url={image.url}
                  alt="共用截图"
                  dimensions={image}
                />
              )}
              <BatchFields
                value={batch}
                onChange={setBatch}
                paper={false}
                items={parsed?.items ?? []}
                error={parsed?.error ?? ''}
              />
            </>
          )}
          {!editor.error && !multiple && (
            <ItemEditor
              compact
              plain
              index={0}
              draft={effective}
              showIndex={false}
              figureSize={{ width: editor.width, height: editor.height }}
              onChange={(patch) => setDraft((previous) => ({ ...previous, ...patch }))}
              onRemove={undefined}
            />
          )}
        </div>
        <div className="dialog-actions quick-capture-editor-actions">
          <Button variant="secondary" onClick={() => void close()} disabled={busy}>
            {editor.error ? '重新框选' : '取消'}
          </Button>
          {!editor.error && (
            <Button onClick={() => void save()} disabled={busy || !image || !inputs.length}>
              {multiple ? (inputs.length ? `添加 ${inputs.length} 题并继续` : '添加题目') : '添加并继续'}
            </Button>
          )}
        </div>
      </section>
    </>
  );
}
