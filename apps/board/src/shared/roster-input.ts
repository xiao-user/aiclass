export const MAX_ROSTER_TEXT = 20_000;
export const MAX_ROSTER_NAME = 20;
export const ROSTER_SEAT = /^\d{1,3}$/;

type Student = { readonly seat: string; readonly name: string };
type Addition = { readonly students: readonly Student[] } | { readonly error: string };

export function normalizeSeat(seat: string): string {
  return String(Number.parseInt(seat, 10));
}

export function planRosterAddition(text: string, existing: readonly Student[]): Addition {
  const occupied = new Map(existing.map((student) => [normalizeSeat(student.seat), student.name]));
  const drafts: { seat?: string; name: string }[] = [];
  let first = true;
  for (const [index, raw] of text.split(/\r?\n/).entries()) {
    const line = raw.trim();
    if (line === '') continue;
    const header = first && /^(?:(?:座号|学号)[\s,，]+)?姓名$/.test(line);
    first = false;
    if (header) continue;
    const match = /^(\d+)[\s,，]+(.+)$/.exec(line);
    const name = (match?.[2] ?? line).trim();
    if ((match && !ROSTER_SEAT.test(match[1]!)) || /^\d+$/.test(line))
      return { error: `第 ${index + 1} 行请填写姓名，座号可填 1–3 位数字。` };
    if (name.includes('\t')) return { error: `第 ${index + 1} 行请只保留姓名，或座号和姓名两列。` };
    if (name.length > MAX_ROSTER_NAME) return { error: `第 ${index + 1} 行姓名超过 ${MAX_ROSTER_NAME} 个字符。` };
    if (!match) {
      drafts.push({ name });
      continue;
    }
    const seat = normalizeSeat(match[1]!);
    const occupant = occupied.get(seat);
    if (occupant === name) continue;
    if (occupant !== undefined) return { error: `第 ${index + 1} 行的 ${seat} 号座位已被使用。可删掉座号自动分配。` };
    occupied.set(seat, name);
    drafts.push({ seat, name });
  }

  const students: Student[] = [];
  let next = 1;
  for (const draft of drafts) {
    if (draft.seat !== undefined) {
      students.push({ seat: draft.seat, name: draft.name });
      continue;
    }
    while (occupied.has(String(next))) next++;
    if (next > 999) return { error: '没有可分配的座号。' };
    students.push({ seat: String(next++), name: draft.name });
  }
  return { students };
}
