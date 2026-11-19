import { readFileSync } from 'node:fs';
import ts from 'typescript';
import type { Plugin } from 'vite';

const SUPPORTED_VERSION = '0.18.1';
const SLOT = 'aiclassExtraTools';

function property(object: ts.ObjectLiteralExpression, name: string) {
  return object.properties.find((item) => item.name?.getText().replaceAll('"', '').replaceAll("'", '') === name);
}

function enclosingArrow(node: ts.Node): ts.ArrowFunction {
  let parent = node.parent;
  while (parent !== undefined) {
    if (ts.isArrowFunction(parent)) return parent;
    parent = parent.parent;
  }
  throw new Error('Excalidraw 菜单适配：找不到所属组件');
}

export function adaptExtraTools(code: string, version: string): string {
  if (version !== SUPPORTED_VERSION) throw new Error(`Excalidraw 菜单适配尚未验证版本 ${version}`);
  const source = ts.createSourceFile('excalidraw.js', code, ts.ScriptTarget.Latest, true, ts.ScriptKind.JS);
  const menus: ts.ObjectLiteralExpression[] = [];
  const forwards: ts.ObjectLiteralExpression[] = [];
  const visit = (node: ts.Node) => {
    if (ts.isObjectLiteralExpression(node)) {
      const className = property(node, 'className');
      if (
        className !== undefined &&
        ts.isPropertyAssignment(className) &&
        ts.isStringLiteral(className.initializer) &&
        className.initializer.text === 'App-toolbar__extra-tools-dropdown'
      )
        menus.push(node);
      if (property(node, 'renderTopRightUI') !== undefined && property(node, 'excalidrawAPI') !== undefined)
        forwards.push(node);
    }
    ts.forEachChild(node, visit);
  };
  visit(source);
  if (menus.length !== 1 || forwards.length !== 1 || code.includes(SLOT))
    throw new Error('Excalidraw 菜单适配：发布入口结构已改变，需复核插槽');

  const menu = menus[0]!;
  const bindings = enclosingArrow(menu).parameters[0]?.name;
  if (bindings === undefined || !ts.isObjectBindingPattern(bindings))
    throw new Error('Excalidraw 菜单适配：找不到工具栏参数');
  const binding = (name: string) => {
    const item = bindings.elements.find((element) => (element.propertyName ?? element.name).getText() === name);
    if (item === undefined || !ts.isIdentifier(item.name)) throw new Error(`Excalidraw 菜单适配：找不到 ${name}`);
    return item.name.text;
  };
  const children = property(menu, 'children');
  if (
    children === undefined ||
    !ts.isPropertyAssignment(children) ||
    !ts.isArrayLiteralExpression(children.initializer)
  )
    throw new Error('Excalidraw 菜单适配：找不到菜单项');
  const forward = forwards[0]!;
  const props = enclosingArrow(forward).parameters[0]?.name;
  if (props === undefined || !ts.isIdentifier(props)) throw new Error('Excalidraw 菜单适配：找不到应用参数');
  const edits = [
    {
      at: children.initializer.getStart(source) + 1,
      text: `${binding('app')}.props.${SLOT}?.(${binding('appState')}),`,
    },
    { at: forward.getStart(source) + 1, text: `${SLOT}: ${props.text}.${SLOT},` },
  ];
  for (const edit of edits.sort((a, b) => b.at - a.at)) code = code.slice(0, edit.at) + edit.text + code.slice(edit.at);
  return code;
}

export function transformExtraTools(code: string, id: string, version: string) {
  if (!/\/@excalidraw\/excalidraw\/dist\/(dev|prod)\/index\.js$/.test(id.split('?')[0]!)) return;
  return { code: adaptExtraTools(code, version), map: null };
}

export function excalidrawExtraTools(metadataFile: string): Plugin {
  const metadata = JSON.parse(readFileSync(metadataFile, 'utf8')) as { version: string };
  if (metadata.version !== SUPPORTED_VERSION) throw new Error(`Excalidraw 菜单适配尚未验证版本 ${metadata.version}`);
  return {
    name: 'aiclass-excalidraw-extra-tools',
    enforce: 'pre',
    config: () => ({
      optimizeDeps: {
        exclude: ['@excalidraw/excalidraw'],
        include: [
          'es6-promise-pool',
          'image-blob-reduce',
          'lodash.throttle',
          'lodash.debounce',
          'fuzzy',
          'pako',
          'pica',
          'png-chunk-text',
          'png-chunks-encode',
          'png-chunks-extract',
          'points-on-curve',
          'roughjs/bin/rough',
          '@braintree/sanitize-url',
        ].map((dependency) => `@excalidraw/excalidraw > ${dependency}`),
      },
    }),
    transform(code, id) {
      return transformExtraTools(code, id, metadata.version);
    },
  };
}
