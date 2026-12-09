import { join } from 'node:path';
import { MAX_ROSTER_NAME, ROSTER_SEAT } from '../../../shared/roster-input';
import { SecureJsonFile, type SecretBox } from './secure-file';

export interface RosterEntry {
  readonly seat: string;
  readonly name: string;
  readonly deviceId?: string;
}

export interface Roster {
  readonly school?: string;
  readonly grade?: string;
  readonly className: string;
  readonly students: readonly RosterEntry[];
}

export const EMPTY_ROSTER: Roster = { className: '', students: [] };

export function validateRoster(roster: Roster): string | undefined {
  const seats = new Set<string>();
  for (const student of roster.students) {
    if (!ROSTER_SEAT.test(student.seat)) return `座号不对：${student.seat}`;
    if (student.name.trim() === '' || student.name.length > MAX_ROSTER_NAME) return `名字不对：${student.seat}`;
    if (seats.has(student.seat)) return `座号重复：${student.seat}`;
    seats.add(student.seat);
  }
  return undefined;
}

export interface Binding {
  readonly seat: string;
  readonly installId: string;
  readonly bindingKey: string;
  readonly boundAt: number;
}

interface StoredData {
  readonly roster: Roster;
  readonly bindings: readonly Binding[];
}

export class ClassStore {
  private readonly file: SecureJsonFile<StoredData>;
  private data: StoredData;

  private constructor(file: SecureJsonFile<StoredData>, data: StoredData) {
    this.file = file;
    this.data = data;
  }

  static async open(root: string, box: SecretBox): Promise<ClassStore> {
    const file = new SecureJsonFile<StoredData>(join(root, 'class.bin'), box);
    return new ClassStore(file, (await file.read()) ?? { roster: EMPTY_ROSTER, bindings: [] });
  }

  static async readRoster(root: string, box: SecretBox): Promise<Roster> {
    const file = new SecureJsonFile<StoredData>(join(root, 'class.bin'), box);
    const roster = (await file.read(false))?.roster ?? EMPTY_ROSTER;
    const error = validateRoster(roster);
    if (error) throw new Error(error);
    return roster;
  }

  get roster(): Roster {
    return this.data.roster;
  }

  async setRoster(roster: Roster): Promise<void> {
    const error = validateRoster(roster);
    if (error !== undefined) throw new Error(error);
    const seats = new Set(roster.students.map((student) => student.seat));
    await this.save({
      roster,
      bindings: this.data.bindings.filter(
        (binding) =>
          seats.has(binding.seat) &&
          roster.className === this.data.roster.className &&
          roster.school === this.data.roster.school &&
          roster.grade === this.data.roster.grade,
      ),
    });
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

  bind(binding: Binding): Promise<void> {
    const rest = this.data.bindings.filter((b) => b.seat !== binding.seat && b.installId !== binding.installId);
    return this.save({ roster: this.data.roster, bindings: [...rest, binding] });
  }

  get bindings(): readonly Binding[] {
    return this.data.bindings;
  }

  private async save(data: StoredData): Promise<void> {
    await this.file.write(data);
    this.data = data;
  }
}
