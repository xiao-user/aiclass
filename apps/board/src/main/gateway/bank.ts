// 课前备好的题（F 第 7.1、7.2 节）：题库的题 + 网关给的答案键 → 发题用的草稿（ItemDraftInput）。
// 配图先下载存进中枢的文件库（/files/<sha256>.png），上课时学生端从大屏取，不需要外网。
import type { AnswerKey, KeyStatus } from '@aiclass/classroom-protocol';
import type { ItemDraftInput } from '../../shared/commands';
import { sniffImage } from '../hub/store/file-store';
import type { BankKey, BankProblem, GatewayClient } from './client';

/** 协议的长度上限（spec：选项 500 字、解析 4000 字、题干 4000 字）。超了截断并标出来，不让整道题发不出去。 */
const clip = (text: string, max: number): string => (text.length <= max ? text : `${text.slice(0, max - 1)}…`);

const STATUS: Readonly<Record<BankKey['answerStatus'], KeyStatus>> = {
  corroborated: 'corroborated',
  verified: 'verified',
  // 没法印证的答案先当"未确认"：只记活动，老师在出题界面勾"核对过"才算客观证据（D 第 6 节）
  reference: 'unconfirmed',
};

function answerKeyOf(key: BankKey): AnswerKey {
  const keyStatus = STATUS[key.answerStatus];
  const answerLabel = clip(key.answerLabel, 200);
  if (key.kind === 'choice') return { kind: 'choice', option: key.option ?? '', answerLabel, keyStatus };
  return { kind: key.kind, text: key.text ?? '', answerLabel, keyStatus };
}

/** 一道题库题 → 发题草稿；题型和答案对不上（选择题的答案不是选项）时返回 undefined。 */
export function draftFromBank(
  problem: BankProblem,
  key: BankKey,
  figureUrls: readonly string[],
): ItemDraftInput | undefined {
  const choice = problem.type === 'choice';
  if (choice !== (key.kind === 'choice')) return undefined;
  if (choice && !problem.options.some((option) => option.key === key.option)) return undefined;
  return {
    kind: choice ? 'choice' : key.kind === 'number' ? 'number' : 'expression',
    source: 'bank',
    problemId: problem.id,
    problemType: choice ? 'choice' : 'fill',
    stem: clip(problem.stem, 4000),
    options: choice
      ? problem.options.slice(0, 8).map((option) => ({ key: option.key, text: clip(option.text, 500) }))
      : [],
    figureUrls: figureUrls.slice(0, 6),
    kp: problem.kp.filter((kp) => /^m[0-9][a-z]-[a-z0-9-]+$/.test(kp)).slice(0, 3),
    difficulty: 2,
    aiGenerated: false,
    key: answerKeyOf(key),
    ...(key.solution === undefined ? {} : { solution: clip(key.solution, 4000) }),
  };
}

export interface PreparedBank {
  readonly drafts: readonly ItemDraftInput[];
  /** 取不到题、取不到答案、或者题型和答案对不上的题号。 */
  readonly failed: readonly string[];
}

/** 按题号取题、答案键和配图（配图存进中枢文件库），返回能直接发的草稿。 */
export async function prepareBankItems(
  client: GatewayClient,
  ids: readonly string[],
  putFile: (bytes: Uint8Array, extension: 'png' | 'jpg' | 'webp') => string,
): Promise<PreparedBank> {
  const [problems, { keys }] = await Promise.all([client.problemsById(ids), client.keys(ids)]);
  const problemById = new Map(problems.map((problem) => [problem.id, problem]));
  const keyById = new Map(keys.map((key) => [key.problemId, key]));
  const drafts: ItemDraftInput[] = [];
  const failed: string[] = [];
  for (const id of ids) {
    const problem = problemById.get(id);
    const key = keyById.get(id);
    if (problem === undefined || key === undefined) {
      failed.push(id);
      continue;
    }
    const figureUrls: string[] = [];
    for (const figure of problem.figures) {
      const bytes = await client.file(figure.url);
      const extension = sniffImage(bytes);
      if (extension !== undefined) figureUrls.push(putFile(bytes, extension));
    }
    const draft = draftFromBank(problem, key, figureUrls);
    if (draft === undefined) failed.push(id);
    else drafts.push(draft);
  }
  return { drafts, failed };
}
