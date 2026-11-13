// 画布页（D 的 US-13、US-14）：Excalidraw 自带笔、荧光笔、橡皮、形状、文字、激光笔、撤销；
// 上面一条是我们加的教学工具（方格、坐标系、数轴、田字格、插入题目、公式、函数图）和"投到平板"。
// Excalidraw 和 MathJax 都很大，用到时才加载：打开大屏端不等它们。
// 字体路径必须在 Excalidraw 的代码执行之前设好：它在模块加载时就按这个全局变量算好字体地址。
// 放在主包里（启动时就执行），不能放进 ExcalidrawHost——打包后同一个块里，被引入的 Excalidraw 先于这句执行。
import './assets';
import { Button, Chip, Input, TextField } from '@heroui/react';
import { lazy, Suspense, useEffect, useState } from 'react';
import type { LessonView } from '../../../../shared/board-view';
import { compileExpression } from '../../../../shared/expression';
import { board, run, toast } from '../../api';
import { Segmented, Sheet } from '../../design/components';
import { strings } from '../../strings';
import type { CanvasApi } from './ExcalidrawHost';
import { imageDataUrl, svgDataUrl } from './images';
import { takeCanvasInbox } from './inbox';
import { axesShapes, numberLineShapes, plotShapes, tianzigeShapes, type Axes } from './teaching/shapes';
import { Throttle } from './throttle';

const ExcalidrawHost = lazy(() => import('./ExcalidrawHost'));
const loadFormula = () => import('./teaching/formula');

const UNIT = 40;
const RANGES = [
  { value: '5', label: '±5' },
  { value: '10', label: '±10' },
] as const;

/** 坐标系：x 从 -range 到 range，y 取它的七成；原点在 (0, 0)，放上画布时再整体挪到空地方。 */
function axesFor(range: number): Axes {
  const yRange = Math.round(range * 0.7);
  return { center: [0, 0], unit: (UNIT * 5) / range, xMin: -range, xMax: range, yMin: -yRange, yMax: yRange };
}

/** 这节课最近发的一道题：题干 + 选项写成文字，配图单独放。 */
function latestItem(lesson: LessonView) {
  return [...lesson.items].sort((a, b) => b.openedAt - a.openedAt)[0];
}

export function CanvasBoard(props: { readonly lesson: LessonView; readonly onExit: () => void }) {
  const { lesson } = props;
  const [api, setApi] = useState<CanvasApi | null>(null);
  const [sheet, setSheet] = useState<'formula' | 'plot' | null>(null);
  const [grid, setGrid] = useState(false);
  const projecting = lesson.projecting;
  const ready = api !== null;

  // 投屏：开着的时候，画的内容一变就（最快每秒一张）推给学生平板
  useEffect(() => {
    if (api === null || !projecting) return undefined;
    const throttle = new Throttle(async () => {
      const png = await api.exportPng();
      if (png !== null) await board.setScene(png.bytes, png.width, png.height, true);
    }, 1000);
    const off = api.onContentChange(() => throttle.schedule());
    throttle.schedule();
    return () => {
      off();
      throttle.dispose();
    };
  }, [api, projecting]);

  const exit = () => {
    if (projecting) void run({ c: 'scene.clear' });
    props.onExit();
  };

  const insertItem = async () => {
    const item = latestItem(lesson);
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
      <header className="canvas-bar row wrap">
        <Button
          isDisabled={!ready}
          onPress={() => {
            api?.setGrid(!grid);
            setGrid(!grid);
          }}
          variant="tertiary"
        >
          {grid ? `✓ ${strings.canvasGrid}` : strings.canvasGrid}
        </Button>
        <Button
          isDisabled={!ready}
          onPress={() => api?.addShapes([{ shapes: axesShapes(axesFor(5)), background: true }])}
          variant="tertiary"
        >
          {strings.canvasAxes}
        </Button>
        <Button
          isDisabled={!ready}
          onPress={() => api?.addShapes([{ shapes: numberLineShapes([0, 0], UNIT * 1.5, -6, 6), background: true }])}
          variant="tertiary"
        >
          {strings.canvasNumberLine}
        </Button>
        <Button
          isDisabled={!ready}
          onPress={() => api?.addShapes([{ shapes: tianzigeShapes([0, 0], 120, 8, 2), background: true }])}
          variant="tertiary"
        >
          {strings.canvasTianzige}
        </Button>
        <Button isDisabled={!ready} onPress={() => void insertItem()} variant="tertiary">
          {strings.canvasItem}
        </Button>
        <Button isDisabled={!ready} onPress={() => setSheet('formula')} variant="tertiary">
          {strings.canvasFormula}
        </Button>
        <Button isDisabled={!ready} onPress={() => setSheet('plot')} variant="tertiary">
          {strings.canvasPlot}
        </Button>
        <span className="grow" />
        {projecting && (
          <Chip color="success" variant="soft" size="lg">
            {strings.canvasProjecting}
          </Chip>
        )}
        <Button
          variant={projecting ? 'tertiary' : 'primary'}
          isDisabled={!ready}
          onPress={() => {
            if (projecting) {
              void run({ c: 'scene.clear' });
              return;
            }
            // 先推一张：之后画的每一笔由上面的效果接着推
            void api?.exportPng().then((png) => {
              if (png === null) toast(strings.canvasNoItem);
              else void board.setScene(png.bytes, png.width, png.height, true);
            });
          }}
        >
          {projecting ? strings.canvasStopProject : strings.canvasProject}
        </Button>
        <Button variant="ghost" onPress={exit}>
          {strings.close}
        </Button>
      </header>
      <div className="canvas-host">
        <Suspense fallback={<div className="stage-center muted">{strings.canvasLoading}</div>}>
          <ExcalidrawHost
            onReady={(next) => {
              // 别处送来的东西（学生的作答）：画布好了就放上去
              for (const image of takeCanvasInbox()) {
                next.addImage({ dataUrl: svgDataUrl(image.svg), mimeType: 'image/svg+xml', ...image });
              }
              setGrid(next.grid());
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
    <Sheet title={strings.canvasFormula} size="md" onClose={props.onClose}>
      <TextField
        fullWidth
        variant="secondary"
        aria-label={strings.canvasFormula}
        value={latex}
        maxLength={500}
        onChange={setLatex}
      >
        <Input placeholder={strings.formulaPlaceholder} />
      </TextField>
      {preview !== null && <img className="formula-preview" src={svgDataUrl(preview.svg)} alt={latex} />}
      <div className="row">
        <span className="grow" />
        <Button
          variant="primary"
          isDisabled={latex.trim() === ''}
          onPress={() => {
            if (preview === null) {
              toast(strings.formulaBad);
              return;
            }
            props.api.addImage({ dataUrl: svgDataUrl(preview.svg), mimeType: 'image/svg+xml', ...preview });
            props.onClose();
          }}
        >
          {strings.insert}
        </Button>
      </div>
    </Sheet>
  );
}

function PlotSheet(props: { readonly api: CanvasApi; readonly onClose: () => void }) {
  const [expression, setExpression] = useState('');
  const [range, setRange] = useState<(typeof RANGES)[number]['value']>('5');
  return (
    <Sheet title={strings.canvasPlot} size="md" onClose={props.onClose}>
      <div className="row">
        <span className="class-text">y =</span>
        <TextField
          fullWidth
          className="grow"
          variant="secondary"
          aria-label={strings.canvasPlot}
          value={expression}
          maxLength={200}
          onChange={setExpression}
        >
          <Input placeholder={strings.plotPlaceholder} />
        </TextField>
      </div>
      <div className="row">
        <Segmented label={strings.plotRange} value={range} options={RANGES} onChange={setRange} />
        <span className="grow" />
        <Button
          variant="primary"
          isDisabled={expression.trim() === ''}
          onPress={() => {
            const f = compileExpression(expression.replace(/^\s*y\s*=/i, ''), ['x']);
            if (f === undefined) {
              toast(strings.plotBad);
              return;
            }
            // 坐标系和曲线一起放：作为一个整体排位置，彼此不错开
            const axes = axesFor(Number(range));
            props.api.addShapes([
              { shapes: axesShapes(axes), background: true },
              { shapes: plotShapes((x) => f({ x }), axes), background: false },
            ]);
            props.onClose();
          }}
        >
          {strings.insert}
        </Button>
      </div>
    </Sheet>
  );
}
