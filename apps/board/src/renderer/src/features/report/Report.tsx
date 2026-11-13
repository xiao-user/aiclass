// 本节报告（D 的 US-7）：每题正确率；学生 × 知识点热力图在私密区；全班最弱的知识点可以一键推荐课后练（US-11）。
import { Button } from '@heroui/react';
import { useEffect, useState } from 'react';
import type { LessonReport } from '../../../../shared/board-view';
import { board, run } from '../../api';
import { HoldToReveal, Sheet } from '../../design/components';
import { kpName } from '../../data/knowledge-points';
import { strings } from '../../strings';

export function ReportSheet({ onClose }: { readonly onClose: () => void }) {
  const [report, setReport] = useState<LessonReport | null>(null);
  useEffect(() => {
    void board.report().then(setReport);
  }, []);
  const graded = report?.items.filter((item) => item.rate !== null) ?? [];
  return (
    <Sheet title={strings.reportTitle} onClose={onClose}>
      {report === null || graded.length === 0 ? (
        <div className="muted">{strings.noReport}</div>
      ) : (
        <>
          <div className="col">
            <div className="field-label">{strings.reportItems}</div>
            {report.items.map((item, index) => (
              <div key={item.itemId} className="row report-row">
                <span className="report-index">{index + 1}</span>
                <span className="grow report-stem">{item.stem === '' ? strings.kinds[item.kind] : item.stem}</span>
                <span className="report-rate">{item.rate === null ? '—' : `${Math.round(item.rate * 100)}%`}</span>
              </div>
            ))}
          </div>
          {report.heatmap.kps.length > 0 && (
            <HoldToReveal label={strings.reportHeatmap}>
              <table className="heatmap teacher-text">
                <thead>
                  <tr>
                    <th />
                    {report.heatmap.kps.map((kp) => (
                      <th key={kp}>{kpName(kp)}</th>
                    ))}
                  </tr>
                </thead>
                <tbody>
                  {report.heatmap.rows.map((row) => (
                    <tr key={row.seat}>
                      <th>
                        {row.seat} {row.name}
                      </th>
                      {row.cells.map((cell, index) => (
                        <td
                          key={index}
                          className={
                            cell === null
                              ? 'heat-none'
                              : cell[0] === cell[1]
                                ? 'heat-good'
                                : cell[0] === 0
                                  ? 'heat-low'
                                  : 'heat-mid'
                          }
                        >
                          {cell === null ? '' : `${cell[0]}/${cell[1]}`}
                        </td>
                      ))}
                    </tr>
                  ))}
                </tbody>
              </table>
            </HoldToReveal>
          )}
          {report.weakest !== null && (
            <div className="row">
              <span className="grow" />
              <Button variant="primary" onPress={() => void run({ c: 'practice.suggest', kp: report.weakest!.kp })}>
                {strings.suggestPractice(kpName(report.weakest.kp))}
              </Button>
            </div>
          )}
        </>
      )}
    </Sheet>
  );
}
