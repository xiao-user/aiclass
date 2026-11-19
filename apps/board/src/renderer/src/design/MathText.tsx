import { memo, useEffect, useState } from 'react';
import type { FormulaImage } from '../features/canvas/teaching/formula';

const loadRenderer = () => import('../features/canvas/teaching/formula');
const cache = new Map<string, FormulaImage | null>();

const Formula = memo(function Formula({ latex, display }: { readonly latex: string; readonly display: boolean }) {
  const [formula, setFormula] = useState<FormulaImage | null | undefined>(() => cache.get(latex));
  useEffect(() => {
    let live = true;
    if (cache.has(latex)) {
      setFormula(cache.get(latex));
      return undefined;
    }
    void loadRenderer()
      .then(({ renderFormula }) => {
        const result = renderFormula(latex, 1);
        if (cache.size >= 256) cache.clear();
        cache.set(latex, result);
        if (live) setFormula(result);
      })
      .catch(() => {
        if (live) setFormula(null);
      });
    return () => {
      live = false;
    };
  }, [latex]);
  if (formula == null) return <span>{latex}</span>;
  return (
    <span
      className={display ? 'math-formula math-display' : 'math-formula'}
      role="img"
      aria-label={latex}
      style={{
        maskImage: `url("data:image/svg+xml,${encodeURIComponent(formula.svg)}")`,
        width: `${formula.width / 16}em`,
        height: `${formula.height / 16}em`,
      }}
    />
  );
});

export const MathText = memo(function MathText({ text }: { readonly text: string }) {
  const parts = text.split(/(\$\$[\s\S]+?\$\$|(?<!\\)\$[^\n$]+?(?<!\\)\$|\\\([\s\S]+?\\\)|\\\[[\s\S]+?\\\])/g);
  return (
    <span className="math-text">
      {parts.map((part, index) => {
        const display = part.startsWith('$$') || part.startsWith('\\[');
        const math = part.startsWith('$') || part.startsWith('\\(') || part.startsWith('\\[');
        return math ? (
          <Formula
            key={`${index}:${part}`}
            latex={part.slice(display || part.startsWith('\\') ? 2 : 1, display || part.startsWith('\\') ? -2 : -1)}
            display={display}
          />
        ) : (
          <span key={index}>{part}</span>
        );
      })}
    </span>
  );
});
