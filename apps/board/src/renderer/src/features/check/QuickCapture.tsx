import { Button } from '@/components/ui/button';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react';
import type { ItemKind } from '@aiclass/classroom-protocol';
import { captureEditorAnchor, type CaptureSelection } from '../../../../shared/capture';
import type { BoardView } from '../../../../shared/board-view';
import {
  DEFAULT_PRACTICE_SUBJECT,
  EMPTY_PREPARED,
  MAX_PREPARED_ITEMS,
  defaultDailyPracticeName,
  folderModule,
  type PreparedIndex,
  type PreparedSet,
} from '../../../../shared/prepared';
import { board, run, toast } from '../../api';
import { Segmented } from '../../design/components';
import { directImageSrc } from '../../design/LocalImage';
import { FolderPicker } from './FolderPicker';
import { BatchFields, buildBatchItems, createBatchInput, type BatchInput } from './BatchQuestions';
import { DesktopSelection } from './DesktopSelection';
import { emptyDraft, ItemEditor, toInput, type Draft } from './ItemEditor';

type Source = NonNullable<BoardView['lastCapture']>;
type CaptureMode = 'single' | 'batch';
const NEW_DAILY_TARGET = '__new_daily__';
const QUICK_KINDS: readonly ItemKind[] = ['choice', 'multi_choice', 'true_false', 'subjective'];

function normalizeQuickKind(kind: ItemKind | undefined): ItemKind {
  return kind && QUICK_KINDS.includes(kind) ? kind : 'choice';
}

function cropRectInImage(selection: CaptureSelection, width: number, height: number) {
  const x = Math.floor((selection.x * width) / 100);
  const y = Math.floor((selection.y * height) / 100);
  const right = Math.min(width, Math.ceil(((selection.x + selection.width) * width) / 100));
  const bottom = Math.min(height, Math.ceil(((selection.y + selection.height) * height) / 100));
  return { x, y, width: Math.max(8, right - x), height: Math.max(8, bottom - y) };
}

function encodeCroppedCanvas(
  img: HTMLImageElement,
  selection: CaptureSelection,
): Promise<{ readonly bytes: Uint8Array; readonly width: number; readonly height: number }> {
  const rect = cropRectInImage(selection, img.naturalWidth, img.naturalHeight);
  const canvas = document.createElement('canvas');
  canvas.width = rect.width;
  canvas.height = rect.height;
  const ctx = canvas.getContext('2d');
  if (!ctx) return Promise.reject(new Error('无法读取截图画面'));
  ctx.drawImage(img, rect.x, rect.y, rect.width, rect.height, 0, 0, rect.width, rect.height);
  return new Promise((resolve, reject) => {
    canvas.toBlob(
      (blob) => {
        if (!blob) {
          reject(new Error('无法编码截图'));
          return;
        }
        void blob
          .arrayBuffer()
          .then((buffer) => resolve({ bytes: new Uint8Array(buffer), width: rect.width, height: rect.height }), reject);
      },
      'image/webp',
      0.92,
    );
  });
}

function CroppedCanvasPreview({
  imageRef,
  selection,
  className,
  alt,
}: {
  readonly imageRef: React.RefObject<HTMLImageElement | null>;
  readonly selection: CaptureSelection;
  readonly className: string;
  readonly alt: string;
}) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  useLayoutEffect(() => {
    const canvas = canvasRef.current;
    const image = imageRef.current;
    if (!canvas || !image || !image.complete || image.naturalWidth === 0) return;
    const rect = cropRectInImage(selection, image.naturalWidth, image.naturalHeight);
    canvas.width = rect.width;
    canvas.height = rect.height;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;
    ctx.drawImage(image, rect.x, rect.y, rect.width, rect.height, 0, 0, rect.width, rect.height);
  }, [imageRef, selection]);
  return <canvas ref={canvasRef} className={className} role="img" aria-label={alt} />;
}

export function QuickCapture({
  source,
  prepared,
  index,
  mm,
}: {
  readonly source: Source;
  readonly prepared: PreparedSet;
  readonly index: PreparedIndex | undefined;
  readonly mm: number;
}) {
  const quick = source.purpose === 'quick';
  const sourceFolderId = source.folderId ?? index?.activeId;
  const sourceFolder = index?.folders.find((f) => f.id === sourceFolderId);
  const captureModule = source.module ?? folderModule(sourceFolder);
  const captureSubject = source.subject ?? sourceFolder?.subject ?? DEFAULT_PRACTICE_SUBJECT;
  const dailyName = defaultDailyPracticeName(captureModule, captureSubject);
  const moduleFolders = useMemo(
    () => index?.folders.filter((f) => folderModule(f) === captureModule) ?? [],
    [index, captureModule],
  );
  const existingDaily = useMemo(() => moduleFolders.find((f) => f.name === dailyName), [moduleFolders, dailyName]);
  const initialTargetId = source.preferDaily
    ? (existingDaily?.id ?? NEW_DAILY_TARGET)
    : (sourceFolderId ?? existingDaily?.id ?? NEW_DAILY_TARGET);

  const [sourceAt, setSourceAt] = useState(source.at);
  const [targetId, setTargetId] = useState<string>(initialTargetId);
  const resolvedTargetId =
    targetId === NEW_DAILY_TARGET && existingDaily
      ? existingDaily.id
      : targetId !== NEW_DAILY_TARGET && !moduleFolders.some((f) => f.id === targetId)
        ? (existingDaily?.id ?? NEW_DAILY_TARGET)
        : targetId;
  const currentFolder = moduleFolders.find((f) => f.id === resolvedTargetId);
  const isNewDaily = resolvedTargetId === NEW_DAILY_TARGET;
  const count = isNewDaily ? 0 : (currentFolder?.count ?? prepared.drafts.length);
  const room = MAX_PREPARED_ITEMS - count;
  const atLimit = quick && room <= 0;
  const [selection, setSelection] = useState<CaptureSelection | null>(null);
  const [liveSelection, setLiveSelection] = useState<CaptureSelection | null>(null);
  const [mode, setMode] = useState<CaptureMode>(source.batch ? 'batch' : 'single');
  const [draft, setDraft] = useState<Draft>(() => ({
    ...emptyDraft('screenshot'),
    kind: normalizeQuickKind(source.defaultKind),
    optionCount: source.defaultOptionCount ?? 4,
  }));
  const [batch, setBatch] = useState<BatchInput>(() => createBatchInput(2));
  const [busy, setBusy] = useState(false);
  const [frameReadyAt, setFrameReadyAt] = useState<number | null>(null);
  const [viewport, setViewport] = useState(() => ({
    width: typeof window === 'undefined' ? 1920 : window.innerWidth,
    height: typeof window === 'undefined' ? 1080 : window.innerHeight,
  }));
  const frameImgRef = useRef<HTMLImageElement>(null);
  const pending = useRef(false);
  const currentSource = useRef(source.at);
  const encodedRef = useRef<{
    key: string;
    promise: Promise<{ readonly bytes: Uint8Array; readonly width: number; readonly height: number }>;
  } | null>(null);

  if (sourceAt !== source.at) {
    setSourceAt(source.at);
    setTargetId(initialTargetId);
    setSelection(null);
    setLiveSelection(null);
    setMode(source.batch ? 'batch' : 'single');
    setBusy(false);
  }

  useEffect(() => {
    currentSource.current = source.at;
    pending.current = false;
    encodedRef.current = null;
    void board.command({ c: 'capture.ready', at: source.at });
  }, [source.at]);

  useEffect(() => {
    const onResize = () => setViewport({ width: window.innerWidth, height: window.innerHeight });
    window.addEventListener('resize', onResize);
    return () => window.removeEventListener('resize', onResize);
  }, []);

  const editorOpen = quick && selection !== null;
  const activeSelection = liveSelection ?? selection;
  const frameLoaded = Boolean(source.frame && frameReadyAt === source.at);

  const selectionKey = selection
    ? `${source.at}:${selection.x.toFixed(3)}:${selection.y.toFixed(3)}:${selection.width.toFixed(3)}:${selection.height.toFixed(3)}`
    : null;

  useEffect(() => {
    if (!quick || !selection || !selectionKey || !frameLoaded || !frameImgRef.current) return;
    if (encodedRef.current?.key === selectionKey) return;
    const img = frameImgRef.current;
    encodedRef.current = {
      key: selectionKey,
      promise: encodeCroppedCanvas(img, selection),
    };
  }, [quick, selection, selectionKey, frameLoaded]);

  const finish = useCallback(() => {
    if (!pending.current) void run({ c: 'capture.finish' });
  }, []);

  const clearSelection = useCallback(() => {
    if (pending.current) return;
    setSelection(null);
    setLiveSelection(null);
    encodedRef.current = null;
  }, []);

  const commitImageOnly = useCallback(
    async (value: CaptureSelection) => {
      if (pending.current) return;
      pending.current = true;
      setBusy(true);
      const at = source.at;
      try {
        if (frameLoaded && frameImgRef.current) {
          const encoded = await encodeCroppedCanvas(frameImgRef.current, value);
          if (currentSource.current !== at) return;
          await board.commitCapture(source, encoded.bytes);
        } else {
          await board.cropCapture(source, value);
        }
        if (currentSource.current !== at) return;
        await run({ c: 'capture.finish' });
      } catch (error) {
        toast(error instanceof Error ? error.message : '截题失败，请重新框选');
      } finally {
        pending.current = false;
        setBusy(false);
      }
    },
    [frameLoaded, source],
  );

  const handleSelectComplete = useCallback(
    (value: CaptureSelection) => {
      if (pending.current || atLimit || value.width <= 0 || value.height <= 0) return;
      if (!quick) {
        void commitImageOnly(value);
        return;
      }
      setLiveSelection(null);
      setSelection(value);
      setDraft({
        ...emptyDraft('screenshot'),
        kind: normalizeQuickKind(source.defaultKind ?? draft.kind),
        optionCount: source.defaultOptionCount ?? draft.optionCount,
      });
      setBatch(createBatchInput(Math.min(2, room)));
      encodedRef.current = null;
    },
    [
      atLimit,
      commitImageOnly,
      draft.kind,
      draft.optionCount,
      quick,
      room,
      source.defaultKind,
      source.defaultOptionCount,
    ],
  );

  const previewPlaceholderUrl = '/files/0000000000000000000000000000000000000000000000000000000000000000.webp';
  const effectiveDraft = useMemo(() => ({ ...draft, figureUrl: previewPlaceholderUrl }), [draft]);
  const singleInput = useMemo(() => toInput(effectiveDraft, count), [effectiveDraft, count]);
  const batchItems = useMemo(
    () => (mode === 'batch' ? buildBatchItems(batch, room, previewPlaceholderUrl, count + 1) : []),
    [mode, batch, room, count],
  );
  const readyInputs = useMemo(
    () => (selection ? (mode === 'single' ? (singleInput ? [singleInput] : []) : batchItems) : []),
    [mode, selection, singleInput, batchItems],
  );

  const saveSelection = useCallback(
    async (finishAfter = false) => {
      if (pending.current || !selection || !readyInputs.length) return;
      pending.current = true;
      setBusy(true);
      const at = source.at;
      try {
        let committed: { readonly url: string; readonly width: number; readonly height: number } | null;
        if (frameLoaded && frameImgRef.current) {
          const encoded =
            encodedRef.current && encodedRef.current.key === selectionKey
              ? await encodedRef.current.promise
              : await encodeCroppedCanvas(frameImgRef.current, selection);
          if (currentSource.current !== at) return;
          committed = await board.commitCapture(source, encoded.bytes);
        } else {
          committed = await board.cropCapture(source, selection);
        }
        if (!committed || currentSource.current !== at) return;
        let saveFolderId: string | undefined;
        let saveRevision: number | undefined;
        let basePrepared = prepared;

        if (resolvedTargetId === NEW_DAILY_TARGET) {
          const created = await run({
            c: 'prepared.create',
            name: dailyName,
            module: captureModule,
            subject: captureSubject,
          });
          if (!created || currentSource.current !== at) return;
          const fresh = await board.getView();
          saveFolderId = fresh.preparation?.activeId;
          saveRevision = fresh.preparation?.folders.find((f) => f.id === saveFolderId)?.revision;
          basePrepared = fresh.prepared ?? EMPTY_PREPARED;
          if (saveFolderId) {
            setTargetId(saveFolderId);
            await run({ c: 'prepared.select', folderId: saveFolderId });
          }
        } else {
          saveFolderId = resolvedTargetId;
          if (saveFolderId !== sourceFolderId) {
            const selected = await run({ c: 'prepared.select', folderId: saveFolderId });
            if (!selected || currentSource.current !== at) return;
            const fresh = await board.getView();
            saveRevision = fresh.preparation?.folders.find((f) => f.id === saveFolderId)?.revision;
            basePrepared = fresh.prepared ?? EMPTY_PREPARED;
          } else {
            saveRevision = index?.folders.find((folder) => folder.id === saveFolderId)?.revision;
          }
        }

        const saved = await run({
          c: 'prepared.save',
          at: source.at,
          ...(saveFolderId ? { folderId: saveFolderId } : {}),
          ...(saveRevision === undefined ? {} : { revision: saveRevision }),
          value: {
            ...basePrepared,
            drafts: [
              ...basePrepared.drafts,
              ...readyInputs.map((item) => ({
                ...item,
                figureUrls: [committed.url],
                problemId: `shot-${crypto.randomUUID()}`,
              })),
            ],
          },
        });
        if (saved && currentSource.current === at) {
          setSelection(null);
          setLiveSelection(null);
          encodedRef.current = null;
          if (finishAfter) {
            await run({ c: 'prepared.review' });
          }
        }
      } catch (error) {
        toast(error instanceof Error ? error.message : '保存题目失败，请重试');
      } finally {
        pending.current = false;
        setBusy(false);
      }
    },
    [
      captureModule,
      captureSubject,
      dailyName,
      frameLoaded,
      index,
      prepared,
      readyInputs,
      resolvedTargetId,
      selection,
      selectionKey,
      source,
      sourceFolderId,
    ],
  );

  useEffect(() => {
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.defaultPrevented || pending.current) return;
      if (event.key === 'Escape') {
        event.preventDefault();
        if (editorOpen) clearSelection();
        else finish();
        return;
      }
      if (
        event.key === 'Enter' &&
        editorOpen &&
        readyInputs.length > 0 &&
        !(event.target instanceof HTMLTextAreaElement) &&
        !(event.target instanceof HTMLButtonElement)
      ) {
        event.preventDefault();
        void saveSelection();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [clearSelection, editorOpen, finish, readyInputs.length, saveSelection]);

  if (source.paused) {
    return (
      <section className="capture-paused-shell" aria-label="翻页继续截屏">
        <div className="bottom-dock capture-paused-bar">
          <Button size="lg" onClick={() => void run({ c: 'capture.resume', at: source.at })} disabled={busy}>
            继续截屏
          </Button>
          {quick && count > 0 && (
            <Button size="lg" variant="secondary" onClick={() => void run({ c: 'prepared.review' })} disabled={busy}>
              查看题组（{count}）
            </Button>
          )}
          <Button size="lg" variant="secondary" onClick={finish} disabled={busy}>
            {quick && count > 0 ? '退出截题' : '取消截题'}
          </Button>
        </div>
      </section>
    );
  }

  const anchor = editorOpen ? captureEditorAnchor(activeSelection, viewport.width, viewport.height, mm) : null;

  const cropPreview =
    activeSelection && frameLoaded ? (
      <CroppedCanvasPreview
        imageRef={frameImgRef}
        selection={activeSelection}
        className="shot-preview"
        alt={mode === 'batch' ? '共用截图' : '截图预览'}
      />
    ) : (
      <div className="capture-image-pending muted" role="status">
        {source.frameError ?? '正在读取画面…'}
      </div>
    );

  const modeLabel = mode === 'batch' ? '同图多题' : '设置题目';

  return (
    <section className="quick-capture" aria-label="截图加题">
      <div className="quick-capture-workspace">
        {source.frame && (
          <img
            ref={frameImgRef}
            key={source.frame.url}
            src={directImageSrc(source.frame.url)}
            crossOrigin="anonymous"
            alt=""
            aria-hidden="true"
            className="capture-frame-img"
            draggable={false}
            decoding="sync"
            onLoad={() => setFrameReadyAt(source.at)}
          />
        )}
        <div className="quick-capture-source">
          <DesktopSelection
            selection={selection}
            disabled={busy || atLimit || Boolean(source.frameError)}
            frameSize={source.frame ?? null}
            onComplete={handleSelectComplete}
            onLiveChange={(value) => {
              if (selection) setLiveSelection(value);
            }}
          />
        </div>
      </div>

      {editorOpen && anchor && (
        <section
          role="dialog"
          aria-label={modeLabel}
          data-anchor-side={anchor.side}
          className="quick-capture-editor capture-floating-editor dialog-surface"
          style={{
            left: `${anchor.left}px`,
            width: `${anchor.width}px`,
            maxHeight: `${anchor.maxHeight}px`,
            ...(anchor.top !== undefined ? { top: `${anchor.top}px` } : { bottom: `${anchor.bottom}px` }),
          }}
          onPointerDown={(event) => event.stopPropagation()}
        >
          <div className="quick-capture-editor-body">
            {mode === 'single' && (
              <ItemEditor
                compact
                plain
                index={0}
                draft={draft}
                showIndex={false}
                preview={cropPreview}
                onChange={(patch) => setDraft((previous) => ({ ...previous, ...patch }))}
                onRemove={undefined}
              />
            )}
            {mode === 'batch' && (
              <BatchFields
                compact
                preview={cropPreview}
                value={batch}
                onChange={setBatch}
                room={room}
                minCount={2}
                startNumber={count + 1}
              />
            )}
          </div>
          <div className="flex flex-wrap items-center justify-between gap-3 border-t border-border/60 px-4 py-2.5">
            <span className="text-xs font-medium text-muted-foreground">保存位置</span>
            <div className="min-w-0 flex-1">
              <Select
                value={resolvedTargetId}
                disabled={busy}
                onValueChange={(nextId) => {
                  setTargetId(nextId);
                  if (nextId !== NEW_DAILY_TARGET) {
                    void run({ c: 'prepared.select', folderId: nextId });
                  }
                }}
              >
                <SelectTrigger aria-label="保存位置" className="w-full">
                  <SelectValue />
                </SelectTrigger>
                <SelectContent>
                  {!existingDaily && <SelectItem value={NEW_DAILY_TARGET}>{dailyName}（新建）</SelectItem>}
                  {moduleFolders.map((folder) => (
                    <SelectItem key={folder.id} value={folder.id}>
                      {folder.name}（{folder.count} 题）
                    </SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
          </div>
          <footer className="quick-capture-editor-footer">
            <Segmented
              label="截题模式"
              value={mode}
              options={[
                { value: 'single', label: '单题' },
                { value: 'batch', label: '同图多题' },
              ]}
              onChange={(next) => {
                setMode(next);
                if (next === 'batch') {
                  const kind = normalizeQuickKind(draft.kind);
                  if (kind === 'choice' || kind === 'multi_choice' || kind === 'true_false' || kind === 'subjective') {
                    setBatch(
                      createBatchInput(Math.max(2, Math.min(batch.count, room)), {
                        kind,
                        optionCount: draft.optionCount,
                        firstAnswer: {
                          choice: draft.choice,
                          multi: draft.multi,
                          trueFalse: draft.trueFalse,
                        },
                      }),
                    );
                  } else if (batch.count < 2) {
                    setBatch(createBatchInput(Math.min(2, room)));
                  }
                }
              }}
            />
            <div className="dialog-actions quick-capture-editor-actions">
              <Button variant="secondary" onClick={finish} disabled={busy}>
                取消
              </Button>
              <Button variant="secondary" onClick={clearSelection} disabled={busy}>
                重选
              </Button>
              <Button
                variant="secondary"
                onClick={() => void saveSelection(false)}
                disabled={busy || !readyInputs.length}
              >
                {mode === 'single'
                  ? '添加并继续'
                  : readyInputs.length
                    ? `添加 ${readyInputs.length} 题并继续`
                    : '添加并继续'}
              </Button>
              <Button onClick={() => void saveSelection(true)} disabled={busy || !readyInputs.length}>
                完成
              </Button>
            </div>
          </footer>
        </section>
      )}

      {!editorOpen && (
        <footer className="bottom-dock quick-capture-dock" aria-label="截屏操作">
          {busy ? (
            <span className="quick-capture-hint muted" role="status">
              正在保存截图…
            </span>
          ) : source.frameError ? (
            <>
              <span className="quick-capture-hint text-destructive" role="alert">
                {source.frameError}
              </span>
              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'capture.resume', at: source.at })}>
                重试抓屏
              </Button>
              <Button size="lg" variant="secondary" onClick={finish}>
                退出截题
              </Button>
            </>
          ) : (
            <>
              {quick &&
                index &&
                (moduleFolders.length > 1 && !isNewDaily ? (
                  <FolderPicker
                    index={index}
                    module={captureModule}
                    {...(resolvedTargetId !== NEW_DAILY_TARGET ? { selectedId: resolvedTargetId } : {})}
                  />
                ) : (
                  <span className="quick-capture-hint muted">
                    {isNewDaily ? dailyName : (currentFolder?.name ?? dailyName)}
                  </span>
                ))}
              <span className="quick-capture-hint muted">
                {atLimit ? `当前文件夹已满（${MAX_PREPARED_ITEMS} 题）` : '拖动框选题目'}
              </span>
              <Button size="lg" variant="secondary" onClick={() => void run({ c: 'capture.pause', at: source.at })}>
                翻页
              </Button>
              <Button size="lg" variant="secondary" onClick={finish}>
                {quick && count > 0 ? '退出截题' : '取消截题'}
              </Button>
              {quick && count > 0 && (
                <Button size="lg" onClick={() => void run({ c: 'prepared.review' })}>
                  查看题组（{count}）
                </Button>
              )}
            </>
          )}
        </footer>
      )}
    </section>
  );
}
