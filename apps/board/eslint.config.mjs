import js from '@eslint/js';
import { builtinModules } from 'node:module';
import { defineConfig } from 'eslint/config';
import reactHooks from 'eslint-plugin-react-hooks';
import tseslint from 'typescript-eslint';

const rendererImportPattern = `^(?:node:|electron[/]|@electron[/]remote(?:$|[/])|(?:${[...builtinModules, 'electron']
  .map((name) => name.replaceAll('/', '[/]'))
  .join('|')})$|(?:[.]{1,2}[/])+(?:main|preload)(?:$|[/]))`;
const rendererBoundaryMessage = '渲染进程通过 window.board 调用主进程。';

export default defineConfig(
  { ignores: ['out/**', 'dist/**', 'node_modules/**'] },
  js.configs.recommended,
  tseslint.configs.recommendedTypeChecked,
  {
    linterOptions: { noInlineConfig: true },
    languageOptions: {
      parserOptions: {
        project: ['./tsconfig.node.json', './tsconfig.web.json', './tsconfig.e2e.json'],
        tsconfigRootDir: import.meta.dirname,
      },
    },
    rules: {
      '@typescript-eslint/no-unused-vars': ['error', { argsIgnorePattern: '^_', ignoreRestSiblings: true }],
      'no-warning-comments': ['error', { terms: ['TODO', 'FIXME', 'HACK', 'XXX'], location: 'anywhere' }],
    },
  },
  {
    files: ['src/main/**/*.ts', 'src/preload/**/*.ts', 'src/shared/**/*.ts'],
    rules: {
      'no-restricted-properties': [
        'error',
        ...['isEncryptionAvailable', 'encryptString', 'decryptString'].map((property) => ({
          object: 'safeStorage',
          property,
          message: '使用 Electron 的异步安全存储接口。',
        })),
      ],
      'no-restricted-imports': [
        'error',
        { patterns: [{ group: ['**/scripts/**', '**/test/**'], message: '正式源码不能引用测试或开发脚本。' }] },
      ],
    },
  },
  {
    files: ['src/main/hub/**/*.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          patterns: [
            { group: ['electron', 'electron/*', '@electron/*'], message: '中枢在纯 Node 中运行，不能引入 Electron。' },
            { group: ['**/scripts/**', '**/test/**'], message: '正式源码不能引用测试或开发脚本。' },
          ],
        },
      ],
    },
  },
  {
    files: ['src/shared/**/*.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          patterns: [
            {
              regex: rendererImportPattern,
              message: 'shared 只放跨进程纯类型与纯函数，不能引入 Node、Electron 或主/预加载进程模块。',
            },
            {
              group: ['**/renderer/**', '**/scripts/**', '**/test/**'],
              message: 'shared 不能反向依赖渲染进程、脚本或测试。',
            },
          ],
        },
      ],
    },
  },
  {
    files: ['e2e/**/*.ts'],
    ignores: ['e2e/launch-board.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          paths: [
            { name: 'playwright-core', importNames: ['_electron'], message: '通过 launchBoard 启动隔离的测试应用。' },
          ],
        },
      ],
    },
  },
  {
    files: ['src/renderer/**/*.{ts,tsx}'],
    extends: [reactHooks.configs.flat.recommended],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          patterns: [
            { regex: rendererImportPattern, message: rendererBoundaryMessage },
            { group: ['**/scripts/**', '**/test/**'], message: '正式源码不能引用测试或开发脚本。' },
          ],
        },
      ],
      'no-restricted-syntax': [
        'error',
        {
          selector: `ImportExpression[source.value=/${rendererImportPattern}/]`,
          message: rendererBoundaryMessage,
        },
      ],
    },
  },
  {
    files: ['**/*.mjs'],
    extends: [tseslint.configs.disableTypeChecked],
  },
);
