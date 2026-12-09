import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { IconEye, IconEyeOff, IconLink, IconRadio } from '@/design/icons';
import { useState, type SubmitEvent } from 'react';

function parseQuickBundle(raw: string): { username: string; password: string } | null {
  const text = raw.trim();
  if (!text) return null;
  try {
    if (text.startsWith('{')) {
      const parsed = JSON.parse(text) as {
        username?: unknown;
        password?: unknown;
        teacher?: unknown;
        gateway?: unknown;
      };
      const u = parsed.username ?? parsed.teacher;
      const p = parsed.password ?? parsed.gateway;
      if (typeof u === 'string' && typeof p === 'string') {
        return { username: u.trim(), password: p.trim() };
      }
    }
    const url = new URL(text);
    const username = url.searchParams.get('username') ?? url.searchParams.get('u') ?? '';
    const password = url.searchParams.get('password') ?? url.searchParams.get('p') ?? '';
    if (username && password) return { username: username.trim(), password: password.trim() };
  } catch {
    return null;
  }
  return null;
}

export function CloudSetup() {
  const [username, setUsername] = useState('');
  const [password, setPassword] = useState('');
  const [showSecrets, setShowSecrets] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string>();

  async function pasteQuickConfig() {
    setError(undefined);
    try {
      const clip = await navigator.clipboard.readText();
      const parsed = parseQuickBundle(clip);
      if (!parsed) {
        setError('剪贴板中未检测到一键登录链接，请直接输入教师账号与密码');
        return;
      }
      setUsername(parsed.username);
      setPassword(parsed.password);
    } catch {
      setError('无法读取剪贴板，请直接输入');
    }
  }

  function handleUsernameChange(value: string) {
    const parsed = parseQuickBundle(value);
    if (parsed) {
      setUsername(parsed.username);
      setPassword(parsed.password);
      setError(undefined);
      return;
    }
    setUsername(value);
  }

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    setPending(true);
    setError(undefined);
    try {
      const result = await window.board.connectCloud(username.trim(), password);
      if (!result.ok) setError(result.error);
    } catch {
      setError('暂时无法连接云课堂，请检查网络后重试');
    } finally {
      setPending(false);
    }
  }

  return (
    <main className="mx-auto flex min-h-screen max-w-xl flex-col justify-center px-8 py-10">
      <div className="rounded-[28px] border border-line bg-surface p-8 shadow-card">
        <div className="mb-6 flex items-center gap-3">
          <div className="flex size-12 items-center justify-center rounded-2xl bg-primary-soft text-primary">
            <IconRadio className="size-6" aria-hidden="true" />
          </div>
          <div>
            <h1 className="font-serif text-2xl font-semibold">登录云课堂</h1>
            <p className="text-sm text-muted-foreground">统一账号一次登录，自动连通多房间云课堂与 AI 题库网关</p>
          </div>
        </div>

        <div className="mb-6 flex items-center justify-between gap-3 rounded-2xl bg-secondary/70 px-4 py-3">
          <span className="text-sm text-muted-foreground">有一键登录配置码？</span>
          <Button type="button" variant="secondary" onClick={() => void pasteQuickConfig()} disabled={pending}>
            <IconLink data-icon="inline-start" aria-hidden="true" />
            一键粘贴填入
          </Button>
        </div>

        <form className="grid gap-5" onSubmit={(event) => void submit(event)}>
          <div className="grid gap-2">
            <Label htmlFor="cloud-username">教师账号</Label>
            <Input
              id="cloud-username"
              type="text"
              autoComplete="username"
              className="h-12 rounded-xl text-base"
              maxLength={128}
              placeholder="输入教师账号"
              value={username}
              disabled={pending}
              onChange={(event) => handleUsernameChange(event.target.value)}
              required
            />
          </div>
          <div className="grid gap-2">
            <div className="flex items-center justify-between">
              <Label htmlFor="cloud-password">登录密码</Label>
              <Button
                type="button"
                variant="ghost"
                onClick={() => setShowSecrets((prev) => !prev)}
                aria-label={showSecrets ? '隐藏密码' : '显示密码'}
              >
                {showSecrets ? <IconEyeOff className="size-4" /> : <IconEye className="size-4" />}
                {showSecrets ? '隐藏' : '显示'}
              </Button>
            </div>
            <Input
              id="cloud-password"
              type={showSecrets ? 'text' : 'password'}
              autoComplete="current-password"
              className="h-12 rounded-xl text-base"
              maxLength={128}
              placeholder="输入至少 6 位密码"
              value={password}
              disabled={pending}
              onChange={(event) => setPassword(event.target.value)}
              required
            />
          </div>
          {error !== undefined && (
            <p className="rounded-xl bg-destructive/10 px-4 py-2.5 text-sm text-destructive" role="alert">
              {error}
            </p>
          )}
          <Button
            size="lg"
            type="submit"
            className="h-12 rounded-full text-base font-semibold"
            disabled={pending || !username.trim() || password.length < 6}
          >
            {pending ? '正在登录并建立实时通道…' : '登录进入大屏'}
          </Button>
        </form>
      </div>
    </main>
  );
}
