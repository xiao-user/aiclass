import { execFileSync } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { createRequire } from 'node:module';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { _electron as electron } from 'playwright-core';

let agentExecutable: string | undefined;

function macAgentExecutable(): string {
  if (agentExecutable !== undefined) return agentExecutable;

  const installedExecutable = createRequire(import.meta.url)('electron') as string;
  const bundle = join(dirname(installedExecutable), '../..');
  const root = mkdtempSync(join(tmpdir(), 'aiclass-e2e-electron-'));
  process.once('exit', () => rmSync(root, { recursive: true, force: true }));

  const agent = join(root, 'Electron.app');
  execFileSync('/bin/cp', ['-cR', bundle, agent]);
  const plist = join(agent, 'Contents/Info.plist');
  execFileSync('/usr/bin/plutil', ['-replace', 'LSUIElement', '-bool', 'true', plist]);
  execFileSync('/usr/bin/plutil', ['-replace', 'CFBundleIdentifier', '-string', 'com.aiclass.board.e2e', plist]);
  agentExecutable = join(agent, 'Contents/MacOS/Electron');
  return agentExecutable;
}

export function launchBoard(options: NonNullable<Parameters<typeof electron.launch>[0]>) {
  const useMacAgent = process.platform === 'darwin' && options.env?.['AICLASS_HEADLESS'] === '1';
  return electron.launch({ ...options, ...(useMacAgent ? { executablePath: macAgentExecutable() } : {}) });
}
