import type { AnswerKey, ItemPublic } from '@aiclass/classroom-protocol';
import type { ItemDraftInput } from '../../shared/commands';

export interface ItemDraft {
  readonly item: Omit<ItemPublic, 'itemId'>;
  readonly key: AnswerKey;
  readonly solution?: string;
}

export function toItemDraft(input: ItemDraftInput): ItemDraft {
  const item: Omit<ItemPublic, 'itemId'> = {
    kind: input.kind,
    source: input.source,
    ...(input.printedNumber === undefined ? {} : { printedNumber: input.printedNumber }),
    problem: {
      id: input.problemId,
      type: input.problemType,
      stem: input.stem,
      options: input.options.map((option) => ({ key: option.key, text: option.text })),
      figures: input.figureUrls.map((url, index) => ({ id: `fig${index + 1}`, url })),
    },
    kp: [...input.kp],
    difficulty: input.difficulty,
    aiGenerated: input.aiGenerated,
  };
  return { item, key: input.key, ...(input.solution === undefined ? {} : { solution: input.solution }) };
}
