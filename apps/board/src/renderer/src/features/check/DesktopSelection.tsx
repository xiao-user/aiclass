import { useState, type CSSProperties } from 'react';
import ReactCrop, { type PercentCrop } from 'react-image-crop';
import 'react-image-crop/dist/ReactCrop.css';
import type { CaptureSelection } from '../../../../shared/capture';

const cropStyle = {
  '--rc-drag-handle-size': 'calc(var(--mm) * 20)',
  '--rc-drag-handle-mobile-size': 'calc(var(--mm) * 32)',
  '--rc-drag-handle-bg-colour': 'var(--accent)',
  '--rc-focus-color': 'var(--ring)',
} as CSSProperties;

export function DesktopSelection({
  disabled,
  onComplete,
}: {
  readonly disabled: boolean;
  readonly onComplete: (value: CaptureSelection) => void;
}) {
  const [crop, setCrop] = useState<PercentCrop>();
  return (
    <>
      <ReactCrop
        style={cropStyle}
        className="quick-capture-crop"
        {...(crop ? { crop } : {})}
        onChange={(_, value) => setCrop(value)}
        onComplete={(_, value) => onComplete(value)}
        minWidth={32}
        minHeight={32}
        disabled={disabled}
        ariaLabels={{
          cropArea: '题目选区',
          nwDragHandle: '调整左上角',
          nDragHandle: '调整上边',
          neDragHandle: '调整右上角',
          eDragHandle: '调整右边',
          seDragHandle: '调整右下角',
          sDragHandle: '调整下边',
          swDragHandle: '调整左下角',
          wDragHandle: '调整左边',
        }}
      >
        <div className="capture-desktop" aria-label="当前桌面选区" />
      </ReactCrop>
      <div
        className="quick-capture-shade"
        aria-hidden="true"
        style={
          crop
            ? {
                clipPath: `polygon(evenodd, 0% 0%, 100% 0%, 100% 100%, 0% 100%, 0% 0%, ${crop.x}% ${crop.y}%, ${crop.x}% ${crop.y + crop.height}%, ${crop.x + crop.width}% ${crop.y + crop.height}%, ${crop.x + crop.width}% ${crop.y}%, ${crop.x}% ${crop.y}%)`,
              }
            : {}
        }
      />
    </>
  );
}
