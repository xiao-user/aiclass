import { useEffect, useState } from 'react';
import { board } from '../api';

export function directImageSrc(url: string): string {
  if (!url.startsWith('/')) return url;
  return window.location.origin === 'app://board' ? url : `app://board${url}`;
}

export function LocalImage({
  url,
  alt,
  className,
  draggable,
  dimensions,
  lazy = false,
}: {
  readonly url: string;
  readonly alt: string;
  readonly className?: string;
  readonly draggable?: boolean;
  readonly dimensions?: { readonly width: number; readonly height: number };
  readonly lazy?: boolean;
}) {
  const [fallback, setFallback] = useState<{ url: string; src: string } | null>(null);
  const [failed, setFailed] = useState<string | null>(null);
  const [needFallback, setNeedFallback] = useState<string | null>(null);

  useEffect(() => {
    if (needFallback !== url) return;
    let live = true;
    void board.imagePreview(url).then(
      (src) => {
        if (live) setFallback({ url, src });
      },
      () => {
        if (live) setFailed(url);
      },
    );
    return () => {
      live = false;
    };
  }, [url, needFallback]);

  if (failed === url) return <span role="alert">图片无法读取，请重新截图</span>;
  const src = fallback?.url === url ? fallback.src : directImageSrc(url);
  return (
    <img
      src={src}
      crossOrigin="anonymous"
      data-file-url={url}
      alt={alt}
      decoding="async"
      loading={lazy ? 'lazy' : 'eager'}
      fetchPriority={lazy ? 'low' : 'high'}
      onError={() => {
        if (needFallback !== url) setNeedFallback(url);
        else setFailed(url);
      }}
      {...dimensions}
      {...(className === undefined ? {} : { className })}
      {...(draggable === undefined ? {} : { draggable })}
    />
  );
}
