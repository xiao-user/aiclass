import { spawnSync } from 'node:child_process';
import { error } from 'node:console';
import process from 'node:process';

const license = process.env.CENTRAL_LICENSE_KEY?.trim();
if (!license) {
  error('在大屏端 .env.local 中填写 CENTRAL_LICENSE_KEY 后再安装图标。');
  process.exit(1);
}

const npm = process.env.npm_execpath;
if (!npm) {
  error('请运行 npm run icons:install。');
  process.exit(1);
}

const result = spawnSync(
  process.execPath,
  [
    npm,
    'install',
    '--no-save',
    '--ignore-scripts=false',
    '--foreground-scripts',
    '@central-icons-react/round-outlined-radius-3-stroke-2@1.2.63',
  ],
  { stdio: 'inherit', env: { ...process.env, CENTRAL_LICENSE_KEY: license } },
);

if (result.error) error(result.error.message);
process.exitCode = result.status ?? 1;
