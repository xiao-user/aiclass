import { Table, TableHeader, TableBody, TableRow, TableHead, TableCell } from '@/components/ui/table';
import { Button } from '@/components/ui/button';

import { run, useBoardView } from '../../api';
import { HoldToReveal, Sheet } from '../../design/components';
import { kpName } from '../../data/knowledge-points';
import { strings } from '../../strings';
import { MathText } from '../../design/MathText';
import { useLessonReport } from './useLessonReport';

export function ReportSheet({ onClose }: { readonly onClose: () => void }) {
  const view = useBoardView();
  const { report, error, loading, retry } = useLessonReport(view);
  return (
    <Sheet
      title={strings.reportTitle}
      className="dialog-surface"
      onClose={onClose}
      footer={
        <>
          {report?.weakest && view?.lesson?.ended === false && (
            <Button variant="default" onClick={() => void run({ c: 'practice.suggest', kp: report.weakest!.kp })}>
              {strings.suggestPractice(kpName(report.weakest.kp))}
            </Button>
          )}

          <Button variant="secondary" onClick={onClose}>
            关闭
          </Button>
        </>
      }
    >
      {loading ? (
        <div>正在读取统计…</div>
      ) : error ? (
        <div className="row">
          <span>{error}</span>
          <Button variant="secondary" onClick={retry}>
            重试
          </Button>
        </div>
      ) : report === null || report.items.length === 0 ? (
        <div className="muted">{strings.noReport}</div>
      ) : (
        <>
          <div className="col">
            <div className="field-label">{strings.reportItems}</div>
            {report.items.map((item, index) => (
              <div key={item.itemId} className="row report-row">
                <span className="report-index">{index + 1}</span>
                <span className="grow report-stem">
                  <MathText text={item.stem === '' ? strings.kinds[item.kind] : item.stem} />
                </span>
                <span className="report-rate">{item.rate === null ? '—' : `${Math.round(item.rate * 100)}%`}</span>
              </div>
            ))}
          </div>

          {report.heatmap.kps.length > 0 && (
            <HoldToReveal label={strings.reportHeatmap}>
              <Table className="heatmap teacher-text">
                <TableHeader>
                  <TableRow>
                    <TableHead />
                    {report.heatmap.kps.map((kp) => (
                      <TableHead key={kp}>{kpName(kp)}</TableHead>
                    ))}
                  </TableRow>
                </TableHeader>
                <TableBody>
                  {report.heatmap.rows.map((row) => (
                    <TableRow key={row.seat}>
                      <TableHead>
                        {row.seat} {row.name}
                      </TableHead>
                      {row.cells.map((cell, index) => (
                        <TableCell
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
                        </TableCell>
                      ))}
                    </TableRow>
                  ))}
                </TableBody>
              </Table>
            </HoldToReveal>
          )}
        </>
      )}
    </Sheet>
  );
}
