// 章级知识点（31 个）：和学生端用同一份数据（apps/pad/assets/data/knowledge_points.json）。
import data from '../../../../../pad/assets/data/knowledge_points.json';

export interface KnowledgePoint {
  readonly id: string;
  readonly name: string;
  readonly grade: string;
  readonly chapter: string;
}

export const KNOWLEDGE_POINTS: readonly KnowledgePoint[] = (data as { points: KnowledgePoint[] }).points;

const byId = new Map(KNOWLEDGE_POINTS.map((point) => [point.id, point]));

export function kpName(id: string): string {
  return byId.get(id)?.name ?? id;
}

export const GRADES: readonly { readonly id: string; readonly label: string }[] = [
  { id: 'grade7', label: '七年级' },
  { id: 'grade8', label: '八年级' },
  { id: 'grade9', label: '九年级' },
];
