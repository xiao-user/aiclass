import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { useState, type SubmitEvent } from 'react';

export function CloudSetup() {
  const [teacher, setTeacher] = useState('');
  const [gateway, setGateway] = useState('');
  const [pending, setPending] = useState(false);
  const [error, setError] = useState<string>();

  async function submit(event: SubmitEvent<HTMLFormElement>) {
    event.preventDefault();
    if (pending) return;
    setPending(true);
    setError(undefined);
    try {
      const result = await window.board.connectCloud(teacher.trim(), gateway.trim());
      if (!result.ok) setError(result.error);
    } catch {
      setError('暂时无法连接云课堂，请重试');
    } finally {
      setPending(false);
    }
  }

  return (
    <main className="mx-auto grid min-h-screen max-w-md content-center gap-6 px-8 py-8">
      <h1 className="text-2xl font-semibold">连接云课堂</h1>
      <form className="grid gap-5" onSubmit={(event) => void submit(event)}>
        <div className="grid gap-2">
          <Label htmlFor="cloud-teacher">教师凭据</Label>
          <Input
            id="cloud-teacher"
            type="password"
            autoComplete="off"
            className="h-10"
            maxLength={128}
            value={teacher}
            disabled={pending}
            onChange={(event) => setTeacher(event.target.value)}
            required
          />
        </div>
        <div className="grid gap-2">
          <Label htmlFor="cloud-gateway">大屏网关凭据</Label>
          <Input
            id="cloud-gateway"
            type="password"
            autoComplete="off"
            className="h-10"
            maxLength={256}
            value={gateway}
            disabled={pending}
            onChange={(event) => setGateway(event.target.value)}
            required
          />
        </div>
        {error !== undefined && (
          <p className="text-sm text-destructive" role="alert">
            {error}
          </p>
        )}
        <Button size="lg" type="submit" disabled={pending || !teacher.trim() || !gateway.trim()}>
          {pending ? '正在验证…' : '连接'}
        </Button>
      </form>
    </main>
  );
}
