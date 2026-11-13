// 画布本体：Excalidraw（MIT，ADR-4）。整个大屏端只有这个文件碰 Excalidraw 的接口；
// 别处用的是下面的 CanvasApi（我们自己的小接口），升级 Excalidraw 时只改这里。
// 只用它的公开接口：excalidrawAPI、updateScene、addFiles、onChange、exportToBlob、convertToExcalidrawElements。
import '@excalidraw/excalidraw/index.css';
import {
  CaptureUpdateAction,
  Excalidraw,
  FONT_FAMILY,
  convertToExcalidrawElements,
  exportToBlob,
  getCommonBounds,
  getSceneVersion,
  viewportCoordsToSceneCoords,
} from '@excalidraw/excalidraw';
import type { ExcalidrawElementSkeleton } from '@excalidraw/excalidraw/data/transform';
import type { ExcalidrawElement, FileId } from '@excalidraw/excalidraw/element/types';
import type { AppState, BinaryFiles, DataURL, ExcalidrawImperativeAPI } from '@excalidraw/excalidraw/types';
import { useEffect, useRef } from 'react';
import { boundsOf, translate, type Box, type Point, type Shape } from './teaching/shapes';

/** 一起放上去的一层图形。背景（坐标系、数轴、田字格）锁住、放在最底下，笔在上面写不会拖动它。 */
export interface ShapeLayer {
  readonly shapes: readonly Shape[];
  readonly background: boolean;
}

/**
 * 往画布上放东西都不叠在已有的内容上：画布空着就放在看得见的区域中间，否则接在已有内容的下面，
 * 放完把视图滚过去。一次放的几层（函数图的坐标系和曲线）作为一个整体排位置，彼此不错开。
 */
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
  /** 整个画面导出成 PNG（投屏用）；画布是空的返回 null。 */
  exportPng(): Promise<{ readonly bytes: Uint8Array; readonly width: number; readonly height: number } | null>;
  /** 画的内容变了才通知（选中、滚动、缩放不算）。 */
  onContentChange(listener: () => void): () => void;
}

/** 关掉画布再打开，内容还在（只在内存里：这节课里一直在，关了大屏端就没了）。 */
let saved: { elements: readonly ExcalidrawElement[]; files: BinaryFiles; grid: boolean } | undefined;

/**
 * exportToBlob 的类型声明指向没有发布的 @excalidraw/utils，类型解析不出来（成了 any）；
 * 按它的文档写下我们用到的参数，别处照常有类型检查。
 */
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
/** 新放的东西和已有内容之间留的空（画布坐标）。 */
const GAP = 60;

function newId(): string {
  return Array.from(crypto.getRandomValues(new Uint8Array(10)), (b) => b.toString(16).padStart(2, '0')).join('');
}

function toSkeleton(shape: Shape, groupId: string, locked: boolean): ExcalidrawElementSkeleton {
  const common = { groupIds: [groupId], locked, roughness: 0, strokeColor: shape.color ?? INK };
  switch (shape.type) {
    case 'line':
    case 'arrow':
      // Excalidraw 的点类型带品牌标记（LocalPoint），普通的 [x, y] 数组运行时一样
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
  /** 一块 width × height 的东西放哪儿（左上角）：画布空着放中间，否则接在已有内容下面、左右居中。 */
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
    api.scrollToContent([...below, ...above], { animate: true });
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
      // 太大的图缩到看得见的区域的 70% 以内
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

export default function ExcalidrawHost(props: { readonly onReady: (api: CanvasApi) => void }) {
  const apiRef = useRef<ExcalidrawImperativeAPI | null>(null);
  const { onReady } = props;
  useEffect(
    () => () => {
      const api = apiRef.current;
      if (api !== null) {
        saved = {
          elements: api.getSceneElementsIncludingDeleted(),
          files: api.getFiles(),
          grid: api.getAppState().gridModeEnabled,
        };
      }
    },
    [],
  );
  return (
    <div className="excalidraw-host">
      <Excalidraw
        langCode="zh-CN"
        theme="light"
        initialData={
          saved === undefined
            ? { appState: { gridModeEnabled: false } }
            : { elements: saved.elements, files: saved.files, appState: { gridModeEnabled: saved.grid } }
        }
        excalidrawAPI={(api) => {
          apiRef.current = api;
          // Excalidraw 在自己构造时就回调这里：等这一轮渲染结束再通知外面（不在别人的渲染里改状态）
          queueMicrotask(() => onReady(canvasApi(api)));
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
    </div>
  );
}
