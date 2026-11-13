// 匿名分布：条形 + 人数 + 百分比；揭晓后正确的那一条标"✓"，不只靠颜色区分（D 的 US-6）。
import type { ItemView } from '../../../../shared/board-view';

export function Distribution({ item }: { readonly item: ItemView }) {
  const rows = item.distribution ?? [];
  const total = Math.max(
    1,
    rows.reduce((sum, row) => sum + row.count, 0),
  );
  const max = Math.max(1, ...rows.map((row) => row.count));
  return (
    <div className="dist" role="table">
      {rows.map((row) => {
        const tone = row.correct === true ? 'good' : row.correct === false ? 'corrective' : 'plain';
        return (
          <div key={row.label} className="dist-row" role="row">
            <span className="dist-label" role="cell">
              {row.label}
              {row.correct === true && ' ✓'}
            </span>
            <span className="dist-bar-track" role="cell">
              <span className={`dist-bar dist-${tone}`} style={{ width: `${(row.count / max) * 100}%` }} />
            </span>
            <span className="dist-count" role="cell">
              {row.count}
              <span className="dist-pct">{Math.round((row.count / total) * 100)}%</span>
            </span>
          </div>
        );
      })}
    </div>
  );
}
