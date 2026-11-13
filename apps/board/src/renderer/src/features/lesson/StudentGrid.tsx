// 学生格子：大屏全班看得见，所以格子里只有座号和状态（在线、举手、卡住、交了几道），不显示对错（D 的 US-8）。
// 名字只在老师点开某个格子时出现。
import type { StudentTile } from '../../../../shared/board-view';
import { strings } from '../../strings';

function status(student: StudentTile): { tone: string; text: string } {
  if (student.ref === null || !student.online) return { tone: 'off', text: strings.offline };
  if (student.presence !== 'active') return { tone: 'left', text: strings.left };
  if (student.stuck) return { tone: 'stuck', text: strings.stuck };
  if (student.hand) return { tone: 'hand', text: strings.hand };
  if (student.openCount > 0 && student.submittedOpen >= student.openCount)
    return { tone: 'done', text: strings.submitted };
  if (student.openCount > 0 && student.submittedOpen > 0)
    return { tone: 'partial', text: `${student.submittedOpen}/${student.openCount}` };
  return { tone: 'on', text: '' };
}

export function StudentGrid(props: {
  readonly students: readonly StudentTile[];
  readonly onPick?: (student: StudentTile) => void;
}) {
  return (
    <div className="grid" role="list">
      {props.students.map((student) => {
        const { tone, text } = status(student);
        return (
          <button
            key={student.seat}
            type="button"
            role="listitem"
            className={`tile tile-${tone}`}
            disabled={props.onPick === undefined || student.ref === null}
            onClick={() => props.onPick?.(student)}
            aria-label={`${student.seat} ${text}`}
          >
            <span className="tile-seat">{student.seat}</span>
            {text !== '' && <span className="tile-status">{text}</span>}
          </button>
        );
      })}
    </div>
  );
}
