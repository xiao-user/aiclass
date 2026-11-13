// 名册（座号 + 显示名）和设备绑定（座号 ↔ 学生端安装 ID + 绑定密钥）。都只存在大屏本机，加密（ADR-7、G 第 3 节）。
// 网络上从不出现名字：学生端只知道本节的匿名代号，名字由大屏用名册换算。
import { join } from 'node:path';
import { SecureJsonFile, type SecretBox } from './secure-file';

export interface RosterEntry {
  readonly seat: string;
  readonly name: string;
}

export interface Roster {
  readonly className: string;
  readonly students: readonly RosterEntry[];
}

export const EMPTY_ROSTER: Roster = { className: '', students: [] };

const SEAT = /^[0-9]{1,3}$/;
const MAX_NAME = 20;

/** 规范座号：去掉前导零（"07" 和 "7" 是同一个座号）。 */
export function normalizeSeat(seat: string): string {
  return String(Number.parseInt(seat, 10));
}

/**
 * 从粘贴的文字导入名册：每行"座号 姓名"，分隔用空格、逗号或制表符都行；第一行是表头就跳过。
 * 返回能用的条目和出错的行号，交给老师确认后再保存。
 */
export function parseRosterText(text: string): { students: RosterEntry[]; errors: { line: number; text: string }[] } {
  const students: RosterEntry[] = [];
  const errors: { line: number; text: string }[] = [];
  const seats = new Set<string>();
  text.split(/\r?\n/).forEach((raw, index) => {
    const line = raw.trim();
    if (line === '') return;
    const match = /^(\d{1,3})[\s,，\t]+(.+)$/.exec(line);
    if (match === null) {
      if (index === 0) return; // 表头
      errors.push({ line: index + 1, text: line });
      return;
    }
    const seat = normalizeSeat(match[1]!);
    const name = match[2]!.trim();
    if (name.length === 0 || name.length > MAX_NAME || seats.has(seat)) {
      errors.push({ line: index + 1, text: line });
      return;
    }
    seats.add(seat);
    students.push({ seat, name });
  });
  students.sort((a, b) => Number(a.seat) - Number(b.seat));
  return { students, errors };
}

export function validateRoster(roster: Roster): string | undefined {
  const seats = new Set<string>();
  for (const student of roster.students) {
    if (!SEAT.test(student.seat)) return `座号不对：${student.seat}`;
    if (student.name.trim() === '' || student.name.length > MAX_NAME) return `名字不对：${student.seat}`;
    if (seats.has(student.seat)) return `座号重复：${student.seat}`;
    seats.add(student.seat);
  }
  return undefined;
}

export interface Binding {
  readonly seat: string;
  readonly installId: string;
  /** base64url，43 位；学生端存在钥匙串，之后用 HMAC(bindingKey, lessonId) 证明身份。 */
  readonly bindingKey: string;
  readonly boundAt: number;
}

interface StoredData {
  readonly roster: Roster;
  readonly bindings: readonly Binding[];
}

/** 名册和绑定放在同一个加密文件里，一起读一起写。 */
export class ClassStore {
  private readonly file: SecureJsonFile<StoredData>;
  private data: StoredData;

  constructor(root: string, box: SecretBox) {
    this.file = new SecureJsonFile<StoredData>(join(root, 'class.bin'), box);
    this.data = this.file.read() ?? { roster: EMPTY_ROSTER, bindings: [] };
  }

  get roster(): Roster {
    return this.data.roster;
  }

  setRoster(roster: Roster): void {
    const error = validateRoster(roster);
    if (error !== undefined) throw new Error(error);
    // 名册里删掉的座号，绑定也一起删
    const seats = new Set(roster.students.map((student) => student.seat));
    this.save({ roster, bindings: this.data.bindings.filter((binding) => seats.has(binding.seat)) });
  }

  nameOf(seat: string): string | undefined {
    return this.data.roster.students.find((student) => student.seat === seat)?.name;
  }

  bindingByInstall(installId: string): Binding | undefined {
    return this.data.bindings.find((binding) => binding.installId === installId);
  }

  bindingBySeat(seat: string): Binding | undefined {
    return this.data.bindings.find((binding) => binding.seat === seat);
  }

  /** 绑定（同一个座号或同一台设备之前的绑定会被替换）。 */
  bind(binding: Binding): void {
    const rest = this.data.bindings.filter((b) => b.seat !== binding.seat && b.installId !== binding.installId);
    this.save({ roster: this.data.roster, bindings: [...rest, binding] });
  }

  unbind(seat: string): void {
    this.save({ roster: this.data.roster, bindings: this.data.bindings.filter((binding) => binding.seat !== seat) });
  }

  get bindings(): readonly Binding[] {
    return this.data.bindings;
  }

  private save(data: StoredData): void {
    this.file.write(data);
    this.data = data;
  }
}
