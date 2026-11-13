// 上课后、没在做题时：大二维码（最后一排也扫得到）、加入人数、等老师确认的座号（私密，按住看名字）、学生格子。
import { Button, Card, Chip } from '@heroui/react';
import type { LessonView, StudentTile } from '../../../../shared/board-view';
import { run, toast } from '../../api';
import { QrCode } from '../../design/qr';
import { strings } from '../../strings';
import { StudentGrid } from './StudentGrid';

export function JoinPanel(props: {
  readonly lesson: LessonView;
  readonly onOpenStudent: (student: StudentTile) => void;
}) {
  const { lesson } = props;
  return (
    <div className="join-layout">
      <div className="col join-left">
        {lesson.qr !== null && (
          <div className="qr-box">
            <QrCode rows={lesson.qr} label={strings.scanToJoin} />
          </div>
        )}
        <Button
          variant="tertiary"
          onPress={() =>
            void run({ c: 'join.copyLink' }).then((copied) => {
              if (copied) toast(strings.joinLinkCopied);
            })
          }
        >
          {strings.copyJoinLink}
        </Button>
        <div className="class-text">{strings.joined(lesson.counts.joined, lesson.counts.roster)}</div>
        {lesson.pending.length > 0 && (
          <Card variant="secondary">
            <Card.Content className="col">
              <div className="field-label">{strings.pending}</div>
              {lesson.pending.map((pending) => (
                <div key={pending.pendingId} className="row">
                  <span className="grow pending-seat">
                    {pending.seat} {pending.name ?? ''}{' '}
                    {pending.rebind && (
                      <Chip color="warning" variant="soft" size="sm">
                        {strings.rebind}
                      </Chip>
                    )}
                  </span>
                  <Button
                    variant="primary"
                    onPress={() => void run({ c: 'join.confirm', pendingId: pending.pendingId, accept: true })}
                  >
                    {strings.confirm}
                  </Button>
                  <Button
                    onPress={() => void run({ c: 'join.confirm', pendingId: pending.pendingId, accept: false })}
                    variant="tertiary"
                  >
                    {strings.decline}
                  </Button>
                </div>
              ))}
            </Card.Content>
          </Card>
        )}
      </div>
      <div className="grow">
        <StudentGrid students={lesson.students} onPick={props.onOpenStudent} />
      </div>
    </div>
  );
}
