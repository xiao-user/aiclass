import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Progress } from '@/components/ui/progress';
import { UsersRound } from 'lucide-react';

import type { LessonView, StudentTile } from '../../../../shared/board-view';
import { run, toast } from '../../api';
import { Sheet } from '../../design/components';
import { QrCode } from '../../design/qr';
import { strings } from '../../strings';
import { StudentGrid } from './StudentGrid';

export function JoinPanel({
  lesson,
  onOpenStudent,
}: {
  readonly lesson: LessonView;
  readonly onOpenStudent: (student: StudentTile) => void;
}) {
  const { joined, roster, online } = lesson.counts;
  return (
    <div className="classroom-overview">
      <section className="classroom-attendance" aria-labelledby="attendance-heading">
        <div className="attendance-progress">
          <h2 id="attendance-heading">学生入班</h2>
          <div className="attendance-count">
            <strong>{joined}</strong>
            <span>{roster > 0 ? `/ ${roster} 人已加入` : '人已加入'}</span>
          </div>
          {roster > 0 && <Progress value={(Math.min(joined, roster) / roster) * 100} aria-label="加入进度" />}
        </div>
        <div className="attendance-status">
          <div>
            <span className="attendance-dot" data-online={online > 0 || undefined} aria-hidden="true" />
            <strong>{online}</strong>
            <span className="attendance-label">在线</span>
          </div>
          <div>
            <strong>{lesson.pending.length}</strong>
            <span className="attendance-label">待确认</span>
          </div>
        </div>
      </section>
      {lesson.pending.length > 0 && (
        <section className="classroom-requests" aria-labelledby="join-requests-heading">
          <h2 id="join-requests-heading">待确认入班</h2>
          <ul>
            {lesson.pending.map((pending) => (
              <li key={pending.pendingId} className="row wrap">
                <span className="grow">
                  {pending.seat} {pending.name ?? ''}{' '}
                  {pending.rebind && <Badge variant="warning">{strings.rebind}</Badge>}
                </span>
                <Button
                  variant="secondary"
                  onClick={() => void run({ c: 'join.confirm', pendingId: pending.pendingId, accept: false })}
                >
                  {strings.decline}
                </Button>
                <Button
                  variant="default"
                  onClick={() => void run({ c: 'join.confirm', pendingId: pending.pendingId, accept: true })}
                >
                  {strings.confirm}
                </Button>
              </li>
            ))}
          </ul>
        </section>
      )}
      <section className="classroom-seats" aria-labelledby="classroom-seats-heading">
        <div className="section-heading">
          <h2 id="classroom-seats-heading">全班座位</h2>
          {lesson.students.length > 0 && <span className="muted">{lesson.students.length} 个座位</span>}
        </div>
        {lesson.students.length > 0 ? (
          <StudentGrid students={lesson.students} onPick={onOpenStudent} />
        ) : (
          <div className="classroom-empty">
            <UsersRound aria-hidden="true" />
            <p>还没有学生名单</p>
            <span>在底部补充学生，或让学生扫码加入。</span>
          </div>
        )}
      </section>
    </div>
  );
}

export function JoinCodeSheet({ lesson, onClose }: { readonly lesson: LessonView; readonly onClose: () => void }) {
  return (
    <Sheet
      title={strings.scanToJoin}
      size="md"
      onClose={onClose}
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            {strings.close}
          </Button>
          <Button
            disabled={lesson.joinLink === null}
            onClick={() =>
              void run({ c: 'join.copyLink' }).then((copied) => {
                if (copied) toast(strings.joinLinkCopied);
              })
            }
          >
            {strings.copyJoinLink}
          </Button>
        </>
      }
    >
      {lesson.qr ? (
        <div className="qr-box">
          <QrCode rows={lesson.qr} label={strings.scanToJoin} />
        </div>
      ) : (
        <p className="muted">暂时无法生成加入二维码。</p>
      )}
    </Sheet>
  );
}
