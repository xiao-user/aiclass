import type { ItemView } from '../../../../shared/board-view';
import { AnswerBarChart } from '../report/Charts';

export function Distribution({ item }: { readonly item: ItemView }) {
  const rows = item.distribution ?? [];
  const total = Math.max(
    1,
    rows.reduce((sum, row) => sum + row.count, 0),
  );
  return (
    <div
      className="dist"
      data-compact={item.kind === 'choice' || item.kind === 'true_false' || undefined}
      role="table"
      aria-label="作答分布"
    >
      {rows.map((row) => (
        <div key={row.label} className="dist-row" data-correct={row.correct === true || undefined} role="row">
          <span className="dist-label" role="cell">
            {row.label}
            {row.correct === true && <span aria-label="答对">✓</span>}
          </span>
          <div className="dist-bar-cell" role="cell">
            <AnswerBarChart
              answer={row.label}
              count={row.count}
              total={total}
              tone={row.correct === true ? 'success' : row.correct === false ? 'warning' : 'primary'}
              label={row.correct === true ? '答对' : row.correct === false ? '答错' : '未统一判定'}
            />
          </div>
          <span className="dist-count" role="cell">
            {row.count}
            <span className="dist-pct">{Math.round((row.count / total) * 100)}%</span>
          </span>
        </div>
      ))}
    </div>
  );
}
