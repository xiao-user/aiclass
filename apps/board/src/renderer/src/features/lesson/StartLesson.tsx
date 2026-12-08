import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import { Input } from '@/components/ui/input';
import { Textarea } from '@/components/ui/textarea';
import { Field, FieldDescription, FieldError, FieldLabel } from '@/components/ui/field';

import { useEffect, useId, useMemo, useState } from 'react';
import type { DiscoveredClass } from '../../../../shared/ipc-contract';
import type { BoardView } from '../../../../shared/board-view';
import { MAX_ROSTER_TEXT, planRosterAddition } from '../../../../shared/roster-input';
import { board, run } from '../../api';
import { Sheet } from '../../design/components';
import { strings } from '../../strings';

export function StartLesson({ view }: { readonly view: BoardView }) {
  const [title, setTitle] = useState('');
  const [editing, setEditing] = useState(false);
  const [bank, setBank] = useState(false);
  const roster = view.roster;
  const live = view.lesson !== null && !view.lesson.ended;
  const [classes, setClasses] = useState<readonly DiscoveredClass[]>([]);
  const [error, setError] = useState<string | null>(null);
  const cloud = view.classroomConnection !== undefined;
  useEffect(() => {
    if (cloud) return;
    let live = true;
    const refresh = async () => {
      const answer = await board.bank({ q: 'classes' });
      if (!live) return;
      if (answer.ok && answer.q === 'classes') {
        setClasses(answer.classes);
        setError(null);
      } else if (!answer.ok) setError(answer.error);
    };
    void refresh();
    const timer = setInterval(() => {
      void refresh();
    }, 15_000);
    return () => {
      live = false;
      clearInterval(timer);
    };
  }, [cloud, view.gateway?.url]);
  return (
    <div className="stage-center col">
      <Card className="start-card">
        <CardContent className="col">
          <div className="start-class">{roster.className || (cloud ? '准备上课' : '选择班级')}</div>
          <div className="class-choices">
            {classes.map((group) => (
              <Button
                key={`${group.school}:${group.grade}:${group.className}`}
                className="class-choice"
                aria-pressed={
                  roster.school === group.school && roster.grade === group.grade && roster.className === group.className
                }
                variant={
                  roster.school === group.school && roster.grade === group.grade && roster.className === group.className
                    ? 'secondary'
                    : 'secondary'
                }
                onClick={() =>
                  void run({ c: 'class.select', school: group.school, grade: group.grade, className: group.className })
                }
              >
                <span>{group.school}</span>
                <strong>
                  {group.grade === 'grade7' ? '七年级' : group.grade === 'grade8' ? '八年级' : '九年级'} ·{' '}
                  {group.className}
                </strong>
                <span>{group.students.length} 人在线</span>
              </Button>
            ))}
          </div>
          {!cloud && classes.length === 0 && <div className="muted">{error ?? '等待学生上线'}</div>}
          <div className="row wrap">
            <Button variant="secondary" onClick={() => setEditing(true)}>
              补充学生
            </Button>
            <Button variant="secondary" onClick={() => setBank(true)}>
              连接设置
            </Button>
            {roster.students.length > 0 && <span className="muted">{roster.students.length} 人</span>}
          </div>
          {!live && (
            <Field>
              <Input
                aria-label={strings.titlePlaceholder}
                value={title}
                maxLength={40}
                onChange={(event) => setTitle(event.target.value)}
                placeholder={strings.titlePlaceholder}
                id="input-startlesson-1"
              />
            </Field>
          )}
          <div className="row">
            {view.resumable && (
              <>
                <span className="muted grow">{strings.resumeHint}</span>

                <Button variant="secondary" onClick={() => void run({ c: 'lesson.resume' })}>
                  {strings.resume}
                </Button>
              </>
            )}
            <span className="grow" />
            {!live && (
              <Button variant="default" onClick={() => void run({ c: 'lesson.start', title })}>
                {strings.start}
              </Button>
            )}
          </div>
        </CardContent>
      </Card>
      {editing && <RosterEditor roster={roster} allowClassEdit={!live} onClose={() => setEditing(false)} />}
      {bank && <GatewayEditor url={view.gateway?.url ?? ''} onClose={() => setBank(false)} />}
    </div>
  );
}

export function RosterEditor(props: {
  readonly roster: BoardView['roster'];
  readonly onClose: () => void;
  readonly allowClassEdit: boolean;
}) {
  const id = useId();
  const [className, setClassName] = useState(props.roster.className);
  const [text, setText] = useState('');
  const [saving, setSaving] = useState(false);
  const addition = useMemo(() => planRosterAddition(text, props.roster.students), [text, props.roster.students]);
  const count = 'students' in addition ? addition.students.length : 0;
  const save = async () => {
    if (saving || count === 0) return;
    setSaving(true);
    const saved = await run({ c: 'roster.set', text, ...(props.allowClassEdit ? { className } : {}) });
    if (saved) props.onClose();
    else setSaving(false);
  };
  return (
    <Sheet
      title="补充学生"
      size="md"
      onClose={props.onClose}
      footer={
        <>
          <Button variant="secondary" onClick={props.onClose} disabled={saving}>
            关闭
          </Button>
          <Button onClick={() => void save()} disabled={saving || count === 0}>
            {saving ? '正在添加…' : count > 0 ? `添加 ${count} 人` : '添加学生'}
          </Button>
        </>
      }
    >
      {props.allowClassEdit && (
        <Field>
          <FieldLabel htmlFor={`${id}-class`}>{strings.classNamePlaceholder}</FieldLabel>
          <Input
            value={className}
            maxLength={40}
            onChange={(event) => setClassName(event.target.value)}
            id={`${id}-class`}
          />
        </Field>
      )}
      <Field>
        <FieldLabel htmlFor={`${id}-names`}>学生姓名</FieldLabel>
        <Textarea
          value={text}
          onChange={(event) => setText(event.target.value)}
          maxLength={MAX_ROSTER_TEXT}
          className="max-h-40"
          placeholder="输入姓名，或从表格粘贴名单"
          aria-invalid={'error' in addition || undefined}
          aria-describedby={`${id}-hint${'error' in addition ? ` ${id}-error` : ''}`}
          id={`${id}-names`}
        />
        <FieldDescription id={`${id}-hint`}>一行一个姓名，座号自动分配。表格带座号也可以直接贴。</FieldDescription>
        {'error' in addition && <FieldError id={`${id}-error`}>{addition.error}</FieldError>}
        {count === 0 && text.trim() && !('error' in addition) && (
          <FieldDescription role="status">没有新的学生可添加</FieldDescription>
        )}
      </Field>
    </Sheet>
  );
}

function GatewayEditor(props: { readonly url: string; readonly onClose: () => void }) {
  const [url, setUrl] = useState(props.url);
  const [token, setToken] = useState('');
  return (
    <Sheet
      title={strings.bankTitle}
      size="md"
      onClose={props.onClose}
      footer={
        <>
          <Button variant="secondary" onClick={props.onClose}>
            关闭
          </Button>
          <Button
            variant="default"
            onClick={() => {
              void run({ c: 'gateway.set', url, token }).then((ok) => {
                if (ok) props.onClose();
              });
            }}
            disabled={url.trim() === ''}
          >
            {strings.save}
          </Button>
        </>
      }
    >
      <Field>
        <FieldLabel htmlFor="input-startlesson-4">{strings.bankUrl}</FieldLabel>
        <Input
          value={url}
          maxLength={200}
          onChange={(event) => setUrl(event.target.value)}
          placeholder={strings.bankUrlPlaceholder}
          id="input-startlesson-4"
        />
      </Field>
      <Field>
        <FieldLabel htmlFor="input-startlesson-5">{strings.bankToken}</FieldLabel>
        <Input
          type="password"
          value={token}
          maxLength={200}
          onChange={(event) => setToken(event.target.value)}
          id="input-startlesson-5"
        />
      </Field>
    </Sheet>
  );
}
