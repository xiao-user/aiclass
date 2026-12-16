import type { StudentTile } from '../../../../shared/board-view';
import { strings } from '../../strings';

export function studentTileStatus(student: StudentTile, classroom: boolean): { tone: string; text: string } {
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
    <ul className="grid grid-cols-[repeat(auto-fill,minmax(124px,1fr))] gap-3" role="list">
      {props.students.map((student) => {
        const { tone, text } = studentTileStatus(student, props.onPick !== undefined);
        const disabled = props.onPick === undefined || student.ref === null;
        return (
          <li key={student.seat}>
            <button
              type="button"
              className={`tile tile-${tone} flex min-h-[88px] w-full flex-col items-start justify-between rounded-2xl border border-border/60 px-3.5 py-3 text-left transition hover:border-primary/40`}
              disabled={disabled}
              onClick={() => props.onPick?.(student)}
              aria-label={`${student.seat} 号 ${student.name} ${text}`.trim()}
            >
              <div className="flex w-full items-center justify-between gap-2">
                <span className="font-mono text-xl font-bold tabular-nums">{student.seat}</span>
                {text !== '' && (
                  <span className="rounded-full bg-background/70 px-2 py-0.5 text-[11px] font-medium">{text}</span>
                )}
              </div>
              <span className="mt-2 w-full truncate text-sm font-medium">{student.name}</span>
            </button>
          </li>
        );
      })}
    </ul>
  );
}
