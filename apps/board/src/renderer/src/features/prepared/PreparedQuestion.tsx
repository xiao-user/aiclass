import { Badge } from '@/components/ui/badge';
import { CardContent } from '@/components/ui/card';
import type { ReactNode } from 'react';
import type { ItemDraftInput } from '../../../../shared/commands';
import { LocalImage } from '../../design/LocalImage';
import { MathText } from '../../design/MathText';
import { strings } from '../../strings';

export function PreparedQuestion({
  item,
  index,
  actions,
}: {
  readonly item: ItemDraftInput;
  readonly index: number;
  readonly actions: ReactNode;
}) {
  const source =
    item.source === 'screenshot'
      ? strings.sourceScreen
      : item.source === 'bank'
        ? strings.bankTitle
        : item.source === 'ai_variant'
          ? 'AI 变式'
          : item.printedNumber !== undefined
            ? '线下教案'
            : strings.sourceLive;
  return (
    <CardContent className="prepared-question-content">
      <header className="prepared-question-heading">
        <div>
          <h3>第 {item.printedNumber ?? index + 1} 题</h3>
          <Badge variant="secondary">{strings.kinds[item.kind]}</Badge>
          <Badge variant="outline">{source}</Badge>
        </div>
      </header>
      {item.stem && (
        <div className="prepared-stem">
          <MathText text={item.stem} />
        </div>
      )}
      {item.figureUrls.map((url, i) => (
        <LocalImage
          key={url}
          url={url}
          alt={`第 ${index + 1} 题配图 ${i + 1}`}
          className="prepared-figure"
          lazy={index > 0}
        />
      ))}
      <div className="prepared-options">
        {item.options
          .filter((option) => option.text.trim())
          .map((option) => (
            <div key={option.key} className="prepared-option">
              <span className="prepared-option-key">{option.key.toUpperCase()}</span>
              <MathText text={option.text} />
            </div>
          ))}
      </div>
      <div className="prepared-question-footer">
        <span className="muted prepared-answer">
          {item.key.keyStatus === 'unconfirmed' ? '答案待核对' : <MathText text={`答案：${item.key.answerLabel}`} />}
        </span>
        {actions && <div className="prepared-preview-actions">{actions}</div>}
      </div>
    </CardContent>
  );
}
