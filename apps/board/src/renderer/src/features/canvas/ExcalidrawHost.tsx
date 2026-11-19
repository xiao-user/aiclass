import '@excalidraw/excalidraw/index.css';
import {
  CaptureUpdateAction,
  Excalidraw,
  FONT_FAMILY,
  MainMenu,
  convertToExcalidrawElements,
  exportToBlob,
  getCommonBounds,
  getSceneVersion,
  viewportCoordsToSceneCoords,
} from '@excalidraw/excalidraw';
import type { ExcalidrawElementSkeleton } from '@excalidraw/excalidraw/data/transform';
import type { ExcalidrawElement, FileId } from '@excalidraw/excalidraw/element/types';
import type {
  AppState,
  BinaryFiles,
  DataURL,
  ExcalidrawImperativeAPI,
  ExcalidrawProps,
} from '@excalidraw/excalidraw/types';
import { Fragment, useEffect, useRef, useState, type ComponentType, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { strings } from '../../strings';
import { useTheme } from '../../design/useTheme';
import { boundsOf, translate, type Box, type Point, type Shape } from './teaching/shapes';

export interface ShapeLayer {
  readonly shapes: readonly Shape[];
  readonly background: boolean;
}

export type TeachingTool = 'grid' | 'axes' | 'numberLine' | 'tianzige' | 'item' | 'formula' | 'plot';

const TEACHING_TOOLS = [
  { id: 'grid', label: strings.canvasGrid, path: 'M4 8h16M4 16h16M8 4v16M16 4v16' },
  { id: 'axes', label: strings.canvasAxes, path: 'M4 12h16l-3-3m3 3-3 3M12 20V4L9 7m3-3 3 3' },
  { id: 'numberLine', label: strings.canvasNumberLine, path: 'M3 12h18l-3-3m3 3-3 3M6 9v6m5-6v6m5-6v6' },
  { id: 'tianzige', label: strings.canvasTianzige, path: 'M4 4h16v16H4ZM12 4v16M4 12h16' },
  { id: 'item', label: strings.canvasItem, path: 'M6 3h9l4 4v14H6ZM14 3v5h5M9 12h7M9 16h5' },
  { id: 'formula', label: strings.canvasFormula, path: 'M19 4H7l6 8-6 8h12M4 4v16' },
  { id: 'plot', label: strings.canvasPlot, path: 'M3 18h18M7 21V3M4 5c4 0 4 12 8 12s4-12 8-12' },
] as const;

const TeachingExcalidraw = Excalidraw as ComponentType<
  ExcalidrawProps & { readonly aiclassExtraTools: (state: AppState) => ReactNode }
>;

export interface CanvasApi {
  addShapes(layers: readonly ShapeLayer[]): void;
  addImage(image: {
    readonly dataUrl: string;
    readonly mimeType: 'image/png' | 'image/svg+xml';
    readonly width: number;
    readonly height: number;
  }): void;
  addText(text: string): void;
  grid(): boolean;
  setGrid(on: boolean): void;
  exportPng(): Promise<{ readonly bytes: Uint8Array; readonly width: number; readonly height: number } | null>;
  onContentChange(listener: () => void): () => void;
}

let saved: { scope: string; elements: readonly ExcalidrawElement[]; files: BinaryFiles; grid: boolean } | undefined;

const exportPngBlob = exportToBlob as unknown as (options: {
  readonly elements: readonly ExcalidrawElement[];
  readonly appState: Partial<AppState>;
  readonly files: BinaryFiles;
  readonly mimeType: 'image/png';
  readonly maxWidthOrHeight: number;
}) => Promise<Blob>;

const INK = '#1e1e1e';
const MAX_EXPORT = 1920;
const TEXT_SIZE = 28;
const GAP = 60;

function newId(): string {
  return Array.from(crypto.getRandomValues(new Uint8Array(10)), (b) => b.toString(16).padStart(2, '0')).join('');
}

function toSkeleton(shape: Shape, groupId: string, locked: boolean): ExcalidrawElementSkeleton {
  const common = { groupIds: [groupId], locked, roughness: 0, strokeColor: shape.color ?? INK };
  switch (shape.type) {
    case 'line':
    case 'arrow':
      return {
        ...common,
        type: shape.type,
        x: shape.x,
        y: shape.y,
        points: shape.points.map(([x, y]) => [x, y]),
        strokeWidth: shape.strokeWidth ?? 2,
        strokeStyle: shape.dashed === true ? 'dashed' : 'solid',
        roundness: null,
        startArrowhead: null,
        endArrowhead: shape.type === 'arrow' ? 'arrow' : null,
      } as unknown as ExcalidrawElementSkeleton;
    case 'text':
      return {
        ...common,
        type: 'text',
        x: shape.x,
        y: shape.y,
        text: shape.text,
        fontSize: shape.fontSize,
        fontFamily: FONT_FAMILY.Nunito,
      };
    case 'rectangle':
      return {
        ...common,
        type: 'rectangle',
        x: shape.x,
        y: shape.y,
        width: shape.width,
        height: shape.height,
        strokeWidth: 1,
        roundness: null,
        backgroundColor: 'transparent',
      };
  }
}

function canvasApi(api: ExcalidrawImperativeAPI): CanvasApi {
  const center = (): Point => {
    const state = api.getAppState();
    const { x, y } = viewportCoordsToSceneCoords(
      { clientX: state.offsetLeft + state.width / 2, clientY: state.offsetTop + state.height / 2 },
      state,
    );
    return [x, y];
  };
  const spotFor = (width: number, height: number): Point => {
    const existing = api.getSceneElements();
    if (existing.length === 0) {
      const [cx, cy] = center();
      return [cx - width / 2, cy - height / 2];
    }
    const [minX, , maxX, maxY] = getCommonBounds(existing);
    return [(minX + maxX) / 2 - width / 2, maxY + GAP];
  };
  const append = (layers: readonly { elements: readonly ExcalidrawElement[]; below: boolean }[]) => {
    const existing = api.getSceneElementsIncludingDeleted();
    const below = layers.filter((layer) => layer.below).flatMap((layer) => layer.elements);
    const above = layers.filter((layer) => !layer.below).flatMap((layer) => layer.elements);
    api.updateScene({ elements: [...below, ...existing, ...above], captureUpdate: CaptureUpdateAction.IMMEDIATELY });
    api.scrollToContent([...below, ...above], {
      fitToViewport: true,
      viewportZoomFactor: 0.8,
      maxZoom: api.getAppState().zoom.value,
      animate: true,
    });
  };
  const place = (box: Box): Point => {
    const [x, y] = spotFor(box.width, box.height);
    return [x - box.x, y - box.y];
  };
  return {
    addShapes(layers) {
      const box = boundsOf(layers.flatMap((layer) => layer.shapes));
      if (box === null) return;
      const [dx, dy] = place(box);
      const groupId = newId();
      append(
        layers.map((layer) => ({
          elements: convertToExcalidrawElements(
            translate(layer.shapes, dx, dy).map((shape) => toSkeleton(shape, groupId, layer.background)),
          ),
          below: layer.background,
        })),
      );
    },
    addImage(image) {
      const state = api.getAppState();
      const fit = Math.min(
        1,
        (state.width * 0.7) / state.zoom.value / image.width,
        (state.height * 0.7) / state.zoom.value / image.height,
      );
      const width = image.width * fit;
      const height = image.height * fit;
      const fileId = newId() as FileId;
      api.addFiles([{ id: fileId, dataURL: image.dataUrl as DataURL, mimeType: image.mimeType, created: Date.now() }]);
      const [x, y] = spotFor(width, height);
      append([
        { elements: convertToExcalidrawElements([{ type: 'image', x, y, width, height, fileId }]), below: false },
      ]);
    },
    addText(text) {
      const box = boundsOf([{ type: 'text', x: 0, y: 0, text, fontSize: TEXT_SIZE }]);
      if (box === null) return;
      const [x, y] = place(box);
      append([
        {
          elements: convertToExcalidrawElements([
            { type: 'text', x, y, text, fontSize: TEXT_SIZE, fontFamily: FONT_FAMILY.Nunito, strokeColor: INK },
          ]),
          below: false,
        },
      ]);
    },
    grid: () => api.getAppState().gridModeEnabled,
    setGrid(on) {
      api.updateScene({ appState: { gridModeEnabled: on }, captureUpdate: CaptureUpdateAction.NEVER });
    },
    async exportPng() {
      const elements = api.getSceneElements();
      if (elements.length === 0) return null;
      const blob = await exportPngBlob({
        elements,
        appState: { ...api.getAppState(), exportBackground: true, exportWithDarkMode: false },
        files: api.getFiles(),
        mimeType: 'image/png',
        maxWidthOrHeight: MAX_EXPORT,
      });
      const bitmap = await createImageBitmap(blob);
      const size = { width: bitmap.width, height: bitmap.height };
      bitmap.close();
      return { bytes: new Uint8Array(await blob.arrayBuffer()), ...size };
    },
    onContentChange(listener) {
      let version = getSceneVersion(api.getSceneElementsIncludingDeleted());
      return api.onChange((elements) => {
        const next = getSceneVersion(elements);
        if (next === version) return;
        version = next;
        listener();
      });
    },
  };
}

export default function ExcalidrawHost(props: {
  readonly onReady: (api: CanvasApi) => void;
  readonly scope: string;
  readonly onTool: (tool: TeachingTool) => void;
  readonly canInsertItem: boolean;
  readonly windowControls?: ReactNode;
}) {
  const { resolved } = useTheme();
  const apiRef = useRef<ExcalidrawImperativeAPI | null>(null);
  const hostRef = useRef<HTMLDivElement | null>(null);
  const [uiContainer, setUiContainer] = useState<HTMLElement | null>(null);
  const { onReady } = props;
  useEffect(
    () => () => {
      const api = apiRef.current;
      if (api !== null) {
        saved = {
          scope: props.scope,
          elements: api.getSceneElementsIncludingDeleted(),
          files: api.getFiles(),
          grid: api.getAppState().gridModeEnabled,
        };
      }
    },
    [props.scope],
  );
  return (
    <div ref={hostRef} className="excalidraw-host">
      <TeachingExcalidraw
        aiclassExtraTools={(state) => (
          <>
            {TEACHING_TOOLS.map(({ id, label, path }) => (
              <Fragment key={id}>
                {id === 'item' && <MainMenu.Separator />}
                <MainMenu.Item
                  icon={
                    <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.5" aria-hidden="true">
                      <path d={path} strokeLinecap="round" strokeLinejoin="round" />
                    </svg>
                  }
                  disabled={id === 'item' && !props.canInsertItem}
                  selected={id === 'grid' && state.gridModeEnabled}
                  aria-pressed={id === 'grid' ? state.gridModeEnabled : undefined}
                  onSelect={() => props.onTool(id)}
                >
                  {label}
                </MainMenu.Item>
              </Fragment>
            ))}
            <MainMenu.Separator />
          </>
        )}
        langCode="zh-CN"
        theme={resolved}
        initialData={
          saved === undefined || saved.scope !== props.scope
            ? { appState: { gridModeEnabled: false } }
            : { elements: saved.elements, files: saved.files, appState: { gridModeEnabled: saved.grid } }
        }
        excalidrawAPI={(api) => {
          apiRef.current = api;
          queueMicrotask(() => {
            setUiContainer(hostRef.current?.querySelector<HTMLElement>('.excalidraw') ?? null);
            onReady(canvasApi(api));
          });
        }}
        UIOptions={{
          canvasActions: {
            loadScene: false,
            saveToActiveFile: false,
            export: false,
            saveAsImage: false,
            toggleTheme: false,
            changeViewBackgroundColor: false,
            clearCanvas: true,
          },
        }}
        handleKeyboardGlobally={false}
      />
      {uiContainer !== null &&
        props.windowControls &&
        createPortal(<div className="canvas-window-layer">{props.windowControls}</div>, uiContainer)}
    </div>
  );
}
