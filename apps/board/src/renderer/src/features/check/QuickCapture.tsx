import { Button } from '@/components/ui/button';
import { Field, FieldLabel } from '@/components/ui/field';
import { Checkbox } from '@/components/ui/checkbox';

import { useEffect, useRef, useState } from 'react';
import type { CaptureSelection } from '../../../../shared/capture';
import { DesktopSelection } from './DesktopSelection';
import type { BoardView } from '../../../../shared/board-view';
import { board, run, toast } from '../../api';
import { Segmented } from '../../design/components';

import { MAX_PREPARED_ITEMS, type PreparedSet, type PreparedIndex } from '../../../../shared/prepared';
import { FolderPicker } from '../prepared/FolderPicker';

type Source = NonNullable<BoardView['lastCapture']>;
export function QuickCapture({
  source,
  prepared,
  index,
  canPublish,
  editorId,
}: {
  readonly source: Source;
  readonly prepared: PreparedSet;
  readonly index: PreparedIndex | undefined;
  readonly canPublish: boolean;
  readonly editorId: number | null;
}) {
  const [sourceAt, setSourceAt] = useState(source.at);
  const [selectionEpoch, setSelectionEpoch] = useState(0);
  const editorOpen = editorId !== null;
  const [lastEditor, setLastEditor] = useState(editorId);
  if (lastEditor !== editorId) {
    setLastEditor(editorId);
    if (editorId === null) setSelectionEpoch((value) => value + 1);
  }
  const quick = source.purpose === 'quick';
  const count = prepared.drafts.length;
  const folderId = source.folderId ?? index?.activeId;
  const atLimit = quick && count >= MAX_PREPARED_ITEMS;
  const showStart = quick && count > 0 && canPublish;
  const [busy, setBusy] = useState(false);
  const [timer, setTimer] = useState(String(prepared.timerSeconds ?? 0));
  const [settingsOpen, setSettingsOpen] = useState(false);
  const [allowChange, setAllowChange] = useState(prepared.allowChange);
  const pending = useRef(false);
  const currentSource = useRef(source.at);

  if (settingsOpen && !showStart) setSettingsOpen(false);
  if (sourceAt !== source.at) {
    setSourceAt(source.at);
    setSelectionEpoch((value) => value + 1);
    setSettingsOpen(false);
    setBusy(false);
  }
  useEffect(() => {
    currentSource.current = source.at;
    pending.current = false;
    void board.command({ c: 'capture.ready', at: source.at });
  }, [source.at]);

  const select = async (value: CaptureSelection) => {
    if (pending.current || editorOpen || settingsOpen || atLimit || value.width <= 0 || value.height <= 0) return;
    pending.current = true;
    setBusy(true);
    const at = source.at;
    try {
      await board.cropCapture(source, value);
      if (currentSource.current !== at) return;
      if (!quick) await run({ c: 'capture.finish' });
    } catch (error) {
      const current = await board.getView();
      if (
        !current.captureEditor &&
        current.lastCapture?.at === at &&
        !(error instanceof Error && error.message.includes('选区已失效'))
      )
        toast(error instanceof Error ? error.message : '截题失败，请重新框选');
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  const finish = () => {
    if (!pending.current) void run({ c: 'capture.finish' });
  };
  const openSettings = () => {
    setTimer(String(prepared.timerSeconds ?? 0));
    setAllowChange(prepared.allowChange);
    setSettingsOpen(true);
  };
  const launch = async () => {
    if (pending.current || !settingsOpen || !showStart) return;
    pending.current = true;
    setBusy(true);
    try {
      const timerSeconds = Number(timer) || null;
      if (timerSeconds !== prepared.timerSeconds || allowChange !== prepared.allowChange) {
        const revision = index?.folders.find((item) => item.id === folderId)?.revision;
        const saved = await run({
          c: 'prepared.save',
          at: source.at,
          ...(folderId === undefined ? {} : { folderId }),
          ...(revision === undefined ? {} : { revision }),
          value: { ...prepared, timerSeconds, allowChange },
        });
        if (!saved) return;
      }
      if (await run({ c: 'prepared.publish', at: source.at })) await run({ c: 'capture.finish' });
    } finally {
      pending.current = false;
      setBusy(false);
    }
  };
  const escapeAction = useRef<() => void>(() => {});
  useEffect(() => {
    escapeAction.current = () => {
      if (editorOpen || pending.current) return;
      if (settingsOpen) setSettingsOpen(false);
      else finish();
    };
  });
  useEffect(() => {
    const escape = (event: KeyboardEvent) => {
      if (event.key === 'Escape' && !event.defaultPrevented) escapeAction.current();
    };
    window.addEventListener('keydown', escape);
    return () => window.removeEventListener('keydown', escape);
  }, []);

  return (
    <section className="quick-capture" aria-label="截图加题">
      <div className="quick-capture-workspace">
        <div className="quick-capture-source">
          <DesktopSelection
            key={`${source.at}:${selectionEpoch}`}
            disabled={busy || editorOpen || settingsOpen || atLimit}
            onComplete={(value) => void select(value)}
          />
        </div>
      </div>
      {!editorOpen && (
        <footer className="bottom-dock quick-capture-dock" aria-label="截屏操作">
          {settingsOpen ? (
            <>
              <div className="capture-launch-settings" inert={busy}>
                <Segmented
                  label="作答限时"
                  size="lg"
                  value={timer}
                  onChange={setTimer}
                  options={['0', '30', '60', '120', '300'].map((value) => ({
                    value,
                    label: value === '0' ? '不限时' : `${value} 秒`,
                  }))}
                />
                <Field orientation="horizontal" className="w-auto">
                  <Checkbox
                    id="check-quickcapture-1"
                    checked={allowChange}
                    onCheckedChange={(checked) => setAllowChange(checked === true)}
                  />
                  <FieldLabel htmlFor="check-quickcapture-1">允许改答</FieldLabel>
                </Field>
              </div>
              <Button size="lg" variant="secondary" onClick={() => setSettingsOpen(false)} disabled={busy}>
                返回框选
              </Button>
              <Button size="lg" onClick={() => void launch()} disabled={busy}>
                {busy ? '正在发布…' : '确认开始'}
              </Button>
            </>
          ) : busy ? (
            <span className="quick-capture-hint muted" role="status">
              正在读取截图…
            </span>
          ) : (
            <>
              {quick &&
                index &&
                (index.folders.length > 1 ? (
                  <FolderPicker index={index} {...(folderId ? { selectedId: folderId } : {})} />
                ) : (
                  <span className="quick-capture-hint muted">{index.folders[0]?.name}</span>
                ))}
              <span className="quick-capture-hint muted">
                {atLimit ? `当前文件夹已满（${MAX_PREPARED_ITEMS} 题）` : '拖动框选题目'}
              </span>
              <Button size="lg" variant="secondary" onClick={finish}>
                {quick && count > 0 ? '退出截题' : '取消截题'}
              </Button>
              {quick && count > 0 && (
                <Button size="lg" variant="secondary" onClick={() => void run({ c: 'prepared.review' })}>
                  查看备课（{count}）
                </Button>
              )}
              {showStart && (
                <Button size="lg" onClick={openSettings}>
                  开始练习（{count}）
                </Button>
              )}
            </>
          )}
        </footer>
      )}
    </section>
  );
}
