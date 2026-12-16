import { Button } from '@/components/ui/button';
import { Sheet } from '@/design/components';
import { FieldError } from '@/components/ui/field';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { IconEye, IconEyeOff, IconLink } from '@/design/icons';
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
        setError('未识别到登录码，请输入教师账号和密码');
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

  const close = () => window.close();
  return (
    <Sheet
      title="AIClass 云课堂"
      size="full"
      windowed
      className="cloud-login"
      onClose={close}
      footer={
        <div className="flex w-full justify-center">
          <Button
            variant="ghost"
            className="text-muted-foreground"
            onClick={() => void pasteQuickConfig()}
            disabled={pending}
          >
            <IconLink data-icon="inline-start" aria-hidden="true" />
            粘贴登录码
          </Button>
        </div>
      }
    >
      <form onChange={() => setError(undefined)} onSubmit={(event) => void submit(event)}>
        <div className="grid gap-(--gap)">
          <Label htmlFor="cloud-username">教师账号</Label>
          <Input
            controlSize="lg"
            variant="filled"
            id="cloud-username"
            type="text"
            autoComplete="username"
            maxLength={128}
            placeholder="输入教师账号"
            value={username}
            disabled={pending}
            onChange={(event) => handleUsernameChange(event.target.value)}
            required
          />
        </div>
        <div className="grid gap-(--gap)">
          <Label htmlFor="cloud-password">登录密码</Label>
          <div className="relative">
            <Input
              controlSize="lg"
              variant="filled"
              id="cloud-password"
              type={showSecrets ? 'text' : 'password'}
              autoComplete="current-password"
              className="pr-10"
              maxLength={128}
              placeholder="输入至少 6 位密码"
              value={password}
              disabled={pending}
              onChange={(event) => setPassword(event.target.value)}
              required
            />
            <Button
              type="button"
              variant="ghost"
              size="icon-lg"
              className="absolute inset-y-0 right-0"
              onClick={() => setShowSecrets((prev) => !prev)}
              aria-label={showSecrets ? '隐藏密码' : '显示密码'}
            >
              {showSecrets ? <IconEyeOff /> : <IconEye />}
            </Button>
          </div>
        </div>
        <Button type="submit" size="lg" disabled={pending || !username.trim() || password.length < 6}>
          {pending ? '正在登录…' : '登录'}
        </Button>
        <FieldError className="text-center">{error}</FieldError>
      </form>
    </Sheet>
  );
}
