export const TOOL_ORDER_KEY = 'aiclass.toolbar.tools.v3';
export const DEFAULT_TOOLS = [
  { id: 'classroom', label: '课堂' },
  { id: 'canvas', label: '画布' },
  { id: 'quiz', label: '随堂测练' },
  { id: 'interactive', label: '互动答题' },
  { id: 'timer', label: '计时' },
  { id: 'task', label: '上课' },
  { id: 'screen', label: '投到平板' },
  { id: 'courseware', label: '收起全部' },
  { id: 'more', label: '更多' },
  { id: 'fold', label: '折叠' },
] as const;
export type ToolbarTool = (typeof DEFAULT_TOOLS)[number];

export function mergeToolOrder(current: readonly ToolbarTool[], visible: readonly ToolbarTool[]): ToolbarTool[] {
  const ids = new Set(visible.map((tool) => tool.id));
  let index = 0;
  return current.map((tool) => (ids.has(tool.id) ? visible[index++]! : tool));
}

export function parseToolOrder(value: unknown): ToolbarTool[] {
  if (!Array.isArray(value) || new Set(value).size !== value.length) return [...DEFAULT_TOOLS];
  const ids = value.filter((id: unknown) => id !== 'prepared' && id !== 'practice');
  if (![DEFAULT_TOOLS.length, 3, 4, 7, 8, 9].includes(ids.length)) return [...DEFAULT_TOOLS];
  const tools = ids.map((id: unknown) => DEFAULT_TOOLS.find((tool) => tool.id === id));
  if (tools.some((tool) => tool === undefined)) return [...DEFAULT_TOOLS];
  if (
    (ids.length === 3 || ids.length === 4) &&
    tools.some((tool) => !['classroom', 'canvas', 'quiz', 'interactive', 'timer'].includes(tool!.id))
  )
    return [...DEFAULT_TOOLS];
  return [...tools, ...DEFAULT_TOOLS.filter((tool) => !ids.includes(tool.id))] as ToolbarTool[];
}
export function loadToolOrder(): ToolbarTool[] {
  try {
    return parseToolOrder(
      JSON.parse(
        localStorage.getItem(TOOL_ORDER_KEY) ??
          localStorage.getItem('aiclass.toolbar.tools.v2') ??
          localStorage.getItem('aiclass.toolbar.tools.v1') ??
          'null',
      ),
    );
  } catch {
    return [...DEFAULT_TOOLS];
  }
}
