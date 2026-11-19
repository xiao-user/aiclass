import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Field } from '@/components/ui/field';
import './assets';

import { lazy, Suspense, useEffect, useRef, useState, type ReactNode } from 'react';
import type { LessonView } from '../../../../shared/board-view';
import { compileExpression } from '../../../../shared/expression';
import { board, toast } from '../../api';
import { Segmented, Sheet } from '../../design/components';
import { strings } from '../../strings';
import type { CanvasApi } from './ExcalidrawHost';
import { imageDataUrl, svgDataUrl } from './images';
import { axesShapes, numberLineShapes, plotShapes, tianzigeShapes, type Axes } from './teaching/shapes';

const ExcalidrawHost = lazy(() => import('./ExcalidrawHost'));
const loadFormula = () => import('./teaching/formula');

const UNIT = 40;
const RANGES = [
  { value: '5', label: '±5' },
  { value: '10', label: '±10' },
] as const;

function axesFor(range: number): Axes {
  const yRange = Math.round(range * 0.7);
  return { center: [0, 0], unit: (UNIT * 5) / range, xMin: -range, xMax: range, yMin: -yRange, yMax: yRange };
}

function latestItem(lesson: LessonView) {
  return [...lesson.items].sort((a, b) => b.openedAt - a.openedAt)[0];
}

export function CanvasBoard(props: {
  readonly lesson: LessonView | null;
  readonly scope: string;
  readonly windowControls?: ReactNode;
}) {
  const { lesson } = props;
  const [api, setApi] = useState<CanvasApi | null>(null);
  const [sheet, setSheet] = useState<'formula' | 'plot' | null>(null);
  const delivered = useRef(new Set<string>());
  const ready = api !== null;

  useEffect(() => {
    if (api === null) return undefined;
    let live = true;
    let draining = false;
    let requested = false;
    const drain = async () => {
      requested = true;
      if (draining) return;
      draining = true;
      try {
        while (live && requested) {
          requested = false;
          const images = await board.canvasInbox(props.scope);
          if (!live) return;
          for (const image of images) {
            if (delivered.current.has(image.id)) continue;
            api.addImage({
              dataUrl: svgDataUrl(image.svg),
              mimeType: 'image/svg+xml',
              width: image.width,
              height: image.height,
            });
            delivered.current.add(image.id);
          }
          await board.canvasAck(
            props.scope,
            images.map((image) => image.id),
          );
        }
      } catch {
        if (live) toast('画布内容暂未送达，重新打开画布后重试');
      } finally {
        draining = false;
      }
    };
    const off = board.onCanvasInbox((scope) => {
      if (scope === props.scope) void drain();
    });
    const visible = () => {
      if (!document.hidden) void drain();
    };
    document.addEventListener('visibilitychange', visible);
    void drain();
    return () => {
      live = false;
      off();
      document.removeEventListener('visibilitychange', visible);
    };
  }, [api, props.scope]);

  const insertItem = async () => {
    const item = lesson === null ? undefined : latestItem(lesson);
    if (api === null) return;
    if (item === undefined) {
      toast(strings.canvasNoItem);
      return;
    }
    const options = item.options
      .filter((option) => option.text !== '')
      .map((option) => `${option.key.toUpperCase()}. ${option.text}`);
    const text = [item.stem, ...options].filter((line) => line.trim() !== '').join('\n');
    if (text !== '') api.addText(text);
    for (const url of item.figureUrls) {
      const image = await imageDataUrl(url);
      api.addImage({ dataUrl: image.dataUrl, mimeType: 'image/png', width: image.width, height: image.height });
    }
  };

  return (
    <div className="canvas-page">
      <div className="canvas-host">
        <Suspense fallback={<div className="stage-center muted">{strings.canvasLoading}</div>}>
          <ExcalidrawHost
            scope={props.scope}
            windowControls={props.windowControls}
            canInsertItem={ready && lesson !== null}
            onTool={(tool) => {
              if (api === null) return;
              switch (tool) {
                case 'grid':
                  api.setGrid(!api.grid());
                  break;
                case 'axes':
                  api.addShapes([{ shapes: axesShapes(axesFor(5)), background: true }]);
                  break;
                case 'numberLine':
                  api.addShapes([{ shapes: numberLineShapes([0, 0], UNIT * 1.5, -6, 6), background: true }]);
                  break;
                case 'tianzige':
                  api.addShapes([{ shapes: tianzigeShapes([0, 0], 120, 8, 2), background: true }]);
                  break;
                case 'item':
                  void insertItem();
                  break;
                case 'formula':
                  setSheet('formula');
                  break;
                case 'plot':
                  setSheet('plot');
                  break;
              }
            }}
            onReady={(next) => {
              setApi(next);
            }}
          />
        </Suspense>
      </div>
      {sheet === 'formula' && api !== null && <FormulaSheet api={api} onClose={() => setSheet(null)} />}
      {sheet === 'plot' && api !== null && <PlotSheet api={api} onClose={() => setSheet(null)} />}
    </div>
  );
}

function FormulaSheet(props: { readonly api: CanvasApi; readonly onClose: () => void }) {
  const [latex, setLatex] = useState('');
  const [preview, setPreview] = useState<{ svg: string; width: number; height: number } | null>(null);
  useEffect(() => {
    let live = true;
    void loadFormula().then(({ renderFormula }) => {
      if (live) setPreview(renderFormula(latex));
    });
    return () => {
      live = false;
    };
  }, [latex]);
  return (
    <Sheet
      title={strings.canvasFormula}
      size="md"
      onClose={props.onClose}
      footer={
        <div className="row grow">
          <Button variant="secondary" onClick={props.onClose}>
            关闭
          </Button>
          <span className="grow" />
          <Button
            variant="default"
            onClick={() => {
              if (preview === null) {
                toast(strings.formulaBad);
                return;
              }
              props.api.addImage({ dataUrl: svgDataUrl(preview.svg), mimeType: 'image/svg+xml', ...preview });
              props.onClose();
            }}
            disabled={latex.trim() === ''}
          >
            {strings.insert}
          </Button>
        </div>
      }
    >
      <Field>
        <Input
          aria-label={strings.canvasFormula}
          value={latex}
          maxLength={500}
          onChange={(event) => setLatex(event.target.value)}
          placeholder={strings.formulaPlaceholder}
          id="input-canvasboard-1"
        />
      </Field>
      {preview !== null && <img className="formula-preview" src={svgDataUrl(preview.svg)} alt={latex} />}
    </Sheet>
  );
}

function PlotSheet(props: { readonly api: CanvasApi; readonly onClose: () => void }) {
  const [expression, setExpression] = useState('');
  const [range, setRange] = useState<(typeof RANGES)[number]['value']>('5');
  return (
    <Sheet
      title={strings.canvasPlot}
      size="md"
      onClose={props.onClose}
      footer={
        <div className="row grow">
          <Button variant="secondary" onClick={props.onClose}>
            关闭
          </Button>
          <Segmented label={strings.plotRange} value={range} options={RANGES} onChange={setRange} />
          <span className="grow" />
          <Button
            variant="default"
            onClick={() => {
              const f = compileExpression(expression.replace(/^\s*y\s*=/i, ''), ['x']);
              if (f === undefined) {
                toast(strings.plotBad);
                return;
              }
              const axes = axesFor(Number(range));
              props.api.addShapes([
                { shapes: axesShapes(axes), background: true },
                { shapes: plotShapes((x) => f({ x }), axes), background: false },
              ]);
              props.onClose();
            }}
            disabled={expression.trim() === ''}
          >
            {strings.insert}
          </Button>
        </div>
      }
    >
      <div className="row">
        <span className="class-text">y =</span>
        <Field>
          <Input
            className="grow"
            aria-label={strings.canvasPlot}
            value={expression}
            maxLength={200}
            onChange={(event) => setExpression(event.target.value)}
            placeholder={strings.plotPlaceholder}
            id="input-canvasboard-2"
          />
        </Field>
      </div>
    </Sheet>
  );
}
