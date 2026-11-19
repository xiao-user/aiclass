import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import ts from 'typescript';
import { describe, expect, it } from 'vitest';
import { adaptExtraTools, transformExtraTools } from '../scripts/excalidraw-extra-tools';

describe('Excalidraw 原生更多工具插槽', () => {
  for (const mode of ['dev', 'prod']) {
    const code = readFileSync(
      resolve(import.meta.dirname, `../node_modules/@excalidraw/excalidraw/dist/${mode}/index.js`),
      'utf8',
    );
    it(`${mode} 发布入口可适配，且保留所有原生工具`, () => {
      const adapted = adaptExtraTools(code, '0.18.1');
      const result = ts.transpileModule(adapted, {
        compilerOptions: { allowJs: true, target: ts.ScriptTarget.ESNext },
        reportDiagnostics: true,
      });
      expect(result.diagnostics).toEqual([]);
      expect(adapted).toContain('aiclassExtraTools?.(');
      expect(
        adapted.replace(/\w+\.props\.aiclassExtraTools\?\.\(\w+\),|aiclassExtraTools: \w+\.aiclassExtraTools,/g, ''),
      ).toBe(code);
      expect(() => adaptExtraTools(adapted, '0.18.1')).toThrow('结构已改变');
    });
    it(`${mode} 升级或入口结构变化时阻止静默失效`, () => {
      expect(() => adaptExtraTools(code, '0.19.0')).toThrow('尚未验证');
      expect(() => adaptExtraTools(code.replace('App-toolbar__extra-tools-dropdown', 'changed'), '0.18.1')).toThrow(
        '结构已改变',
      );
    });
    it(`${mode} 带 Vite 依赖版本参数时仍然适配`, () => {
      const id = `/project/node_modules/@excalidraw/excalidraw/dist/${mode}/index.js?v=abc123`;
      expect(transformExtraTools(code, id, '0.18.1')?.code).toContain('aiclassExtraTools?.(');
    });
  }
  it('不改其它模块或 Excalidraw 样式文件', () => {
    expect(transformExtraTools('', '/project/src/index.js', '0.18.1')).toBeUndefined();
    expect(
      transformExtraTools('', '/node_modules/@excalidraw/excalidraw/dist/dev/index.css', '0.18.1'),
    ).toBeUndefined();
  });
});
