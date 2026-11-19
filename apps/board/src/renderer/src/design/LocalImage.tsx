import { useEffect, useRef, useState } from 'react';
import { board } from '../api';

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
  const placeholder = useRef<HTMLSpanElement>(null);
  const [near, setNear] = useState(() => !lazy || !('IntersectionObserver' in window));
  const [loaded, setLoaded] = useState<{ url: string; src: string } | null>(null);
  const [failed, setFailed] = useState<string | null>(null);
  useEffect(() => {
    if (!lazy || near || !placeholder.current) return;
    const observer = new IntersectionObserver(
      (entries) => {
        if (entries.some((entry) => entry.isIntersecting)) {
          setNear(true);
          observer.disconnect();
        }
      },
      { rootMargin: '50% 0px' },
    );
    observer.observe(placeholder.current);
    return () => observer.disconnect();
  }, [lazy, near]);
  useEffect(() => {
    if (lazy && !near) return;
    let live = true;
    void board.imagePreview(url).then(
      (src) => {
        if (live) setLoaded({ url, src });
      },
      () => {
        if (live) setFailed(url);
      },
    );
    return () => {
      live = false;
    };
  }, [url, lazy, near]);
  if (failed === url) return <span role="alert">图片无法读取，请重新截图</span>;
  if (loaded?.url !== url)
    return (
      <span
        ref={placeholder}
        role="status"
        {...(className === undefined ? {} : { className })}
        {...(dimensions === undefined ? {} : { style: { aspectRatio: `${dimensions.width} / ${dimensions.height}` } })}
      >
        正在读取截图…
      </span>
    );
  return (
    <img
      src={loaded.src}
      data-file-url={url}
      alt={alt}
      decoding="async"
      loading={lazy ? 'lazy' : 'eager'}
      {...dimensions}
      {...(className === undefined ? {} : { className })}
      {...(draggable === undefined ? {} : { draggable })}
    />
  );
}
