import type { StudentTile } from '../../../../shared/board-view';
import { strings } from '../../strings';

function status(student: StudentTile, classroom: boolean): { tone: string; text: string } {
  if (classroom && student.ref === null) return { tone: 'unjoined', text: '未加入' };
  if (student.ref === null || !student.online) return { tone: 'off', text: classroom ? '离线' : strings.offline };
  if (student.presence !== 'active') return { tone: 'left', text: strings.left };
  if (student.stuck) return { tone: 'stuck', text: strings.stuck };
  if (student.hand) return { tone: 'hand', text: strings.hand };
  if (student.openCount > 0 && student.submittedOpen >= student.openCount)
    return { tone: 'done', text: strings.submitted };
  if (student.openCount > 0 && student.submittedOpen > 0)
    return { tone: 'partial', text: `${student.submittedOpen}/${student.openCount}` };
  return { tone: 'on', text: classroom ? '在线' : '' };
}

export function StudentGrid(props: {
  readonly students: readonly StudentTile[];
  readonly onPick?: (student: StudentTile) => void;
}) {
  return (
    <ul className="student-grid" role="list">
      {props.students.map((student) => {
        const { tone, text } = status(student, props.onPick !== undefined);
        return (
          <li key={student.seat}>
            <button
              type="button"
              className={`tile tile-${tone}`}
              disabled={props.onPick === undefined || student.ref === null}
              onClick={() => props.onPick?.(student)}
              aria-label={`${student.seat} 号座位 ${text}`.trim()}
            >
              <span className="tile-seat">{student.seat}</span>
              {text !== '' && <span className="tile-status">{text}</span>}
            </button>
          </li>
        );
      })}
    </ul>
  );
}
