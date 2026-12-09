import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { IconEye, IconEyeOff, IconLink, IconRadio } from '@/design/icons';
import { useState, type SubmitEvent } from 'react';

function parseQuickBundle(raw: string): { teacher: string; gateway: string } | null {
  const text = raw.trim();
  if (!text) return null;
  try {
    if (text.startsWith('{')) {
      const parsed = JSON.parse(text) as { teacher?: unknown; gateway?: unknown };
      if (typeof parsed.teacher === 'string' && typeof parsed.gateway === 'string') {
        return { teacher: parsed.teacher.trim(), gateway: parsed.gateway.trim() };
      }
    }
    const url = new URL(text);
    const teacher = url.searchParams.get('teacher') ?? url.searchParams.get('t') ?? '';
    const gateway = url.searchParams.get('gateway') ?? url.searchParams.get('g') ?? '';
    if (teacher && gateway) return { teacher: teacher.trim(), gateway: gateway.trim() };
  } catch {
    return null;
  }
  return null;
}

export function CloudSetup() {
  const [teacher, setTeacher] = useState('');
  const [gateway, setGateway] = useState('');
  const [showSecrets, setShowSecrets] = useState(false);
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string>();

  async function pasteQuickConfig() {
    setError(undefined);
    try {
      const clip = await navigator.clipboard.readText();
      const parsed = parseQuickBundle(clip);
      if (!parsed) {
        setError('剪贴板中未检测到一键配置链接，请直接粘贴或手动输入');
        return;
      }
      setTeacher(parsed.teacher);
      setGateway(parsed.gateway);
    } catch {
      setError('无法读取剪贴板，请直接粘贴到输入框');
    }
  }

  function handleTeacherChange(value: string) {
    const parsed = parseQuickBundle(value);
    if (parsed) {
      setTeacher(parsed.teacher);
      setGateway(parsed.gateway);
      setError(undefined);
      return;
    }
    setTeacher(value);
  }

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    setPending(true);
    setError(undefined);
    try {
      const result = await window.board.connectCloud(teacher.trim(), gateway.trim());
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
            <h1 className="font-serif text-2xl font-semibold">连接云课堂</h1>
            <p className="text-sm text-muted-foreground">一次配置后自动加密保存并静默重连</p>
          </div>
        </div>

        <div className="mb-6 flex items-center justify-between gap-3 rounded-2xl bg-secondary/70 px-4 py-3">
          <span className="text-sm text-muted-foreground">已有管理员发来的一键配置链接？</span>
          <Button type="button" variant="secondary" onClick={() => void pasteQuickConfig()} disabled={pending}>
            <IconLink data-icon="inline-start" aria-hidden="true" />
            一键粘贴导入
          </Button>
        </div>

        <form className="grid gap-5" onSubmit={(event) => void submit(event)}>
          <div className="grid gap-2">
            <div className="flex items-center justify-between">
              <Label htmlFor="cloud-teacher">教师凭据</Label>
              <Button
                type="button"
                variant="ghost"
                onClick={() => setShowSecrets((prev) => !prev)}
                aria-label={showSecrets ? '隐藏凭据' : '显示凭据'}
              >
                {showSecrets ? <IconEyeOff className="size-4" /> : <IconEye className="size-4" />}
                {showSecrets ? '隐藏' : '显示'}
              </Button>
            </div>
            <Input
              id="cloud-teacher"
              type={showSecrets ? 'text' : 'password'}
              autoComplete="off"
              className="h-12 rounded-xl text-base"
              maxLength={512}
              placeholder="粘贴教师凭据或一键配置链接"
              value={teacher}
              disabled={pending}
              onChange={(event) => handleTeacherChange(event.target.value)}
              required
            />
          </div>
          <div className="grid gap-2">
            <Label htmlFor="cloud-gateway">大屏网关凭据</Label>
            <Input
              id="cloud-gateway"
              type={showSecrets ? 'text' : 'password'}
              autoComplete="off"
              className="h-12 rounded-xl text-base"
              maxLength={256}
              placeholder="粘贴大屏网关凭据"
              value={gateway}
              disabled={pending}
              onChange={(event) => setGateway(event.target.value)}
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
            disabled={pending || !teacher.trim() || !gateway.trim()}
          >
            {pending ? '正在验证并建立云端通道…' : '连接云课堂'}
          </Button>
        </form>
      </div>
    </main>
  );
}
