// 没在上课时：名册（导入、看人数）、题库（连哪个网关）和「上课」；上次没下课就中断的，可以接着上。
import { Button, Card, Input, Label, TextArea, TextField } from '@heroui/react';
import { useState } from 'react';
import type { BoardView } from '../../../../shared/board-view';
import { run } from '../../api';
import { Sheet } from '../../design/components';
import { strings } from '../../strings';

export function StartLesson({ view }: { readonly view: BoardView }) {
  const [title, setTitle] = useState('');
  const [editing, setEditing] = useState(false);
  const [bank, setBank] = useState(false);
  const roster = view.roster;
  return (
    <div className="stage-center col">
      <Card variant="secondary" className="start-card">
        <Card.Content className="col">
          <div className="row">
            <div className="grow">
              <div className="field-label">{strings.roster}</div>
              <div className="start-class">{roster.className === '' ? strings.rosterEmpty : roster.className}</div>
              {roster.students.length > 0 && <div className="muted">{strings.rosterCount(roster.students.length)}</div>}
            </div>
            <Button onPress={() => setEditing(true)} variant="tertiary">
              {strings.rosterEdit}
            </Button>
          </div>
          <div className="row">
            <div className="grow">
              <div className="field-label">{strings.bankTitle}</div>
              <div className="muted">{view.gateway?.url ?? strings.bankNotSet}</div>
            </div>
            <Button onPress={() => setBank(true)} variant="tertiary">
              {strings.bankSet}
            </Button>
          </div>
          <TextField
            fullWidth
            variant="secondary"
            aria-label={strings.titlePlaceholder}
            value={title}
            maxLength={40}
            onChange={setTitle}
          >
            <Input placeholder={strings.titlePlaceholder} />
          </TextField>
          <div className="row">
            {view.resumable && (
              <>
                <span className="muted grow">{strings.resumeHint}</span>
                <Button onPress={() => void run({ c: 'lesson.resume' })} variant="tertiary">
                  {strings.resume}
                </Button>
              </>
            )}
            <span className="grow" />
            <Button
              variant="primary"

              isDisabled={roster.students.length === 0}
              onPress={() => void run({ c: 'lesson.start', title })}
              className="btn-wide"
            >
              {strings.start}
            </Button>
          </div>
        </Card.Content>
      </Card>
      {editing && <RosterEditor className={roster.className} onClose={() => setEditing(false)} />}
      {bank && <GatewayEditor url={view.gateway?.url ?? ''} onClose={() => setBank(false)} />}
    </div>
  );
}

function RosterEditor(props: { readonly className: string; readonly onClose: () => void }) {
  const [className, setClassName] = useState(props.className);
  const [text, setText] = useState('');
  return (
    <Sheet title={strings.rosterEdit} size="md" onClose={props.onClose}>
      <TextField fullWidth variant="secondary" value={className} maxLength={40} onChange={setClassName}>
        <Label>{strings.classNamePlaceholder}</Label>
        <Input />
      </TextField>
      <TextField fullWidth variant="secondary" value={text} onChange={setText}>
        <Label>{strings.rosterHint}</Label>
        <TextArea rows={8} placeholder={'1 张三\n2 李四'} />
      </TextField>
      <div className="row">
        <span className="grow" />
        <Button
          variant="primary"
          isDisabled={text.trim() === ''}
          onPress={() => {
            void run({ c: 'roster.set', className, text }).then((ok) => {
              if (ok) props.onClose();
            });
          }}
        >
          {strings.save}
        </Button>
      </div>
    </Sheet>
  );
}

/** 题库连哪个网关：地址 + 大屏令牌（令牌只送进主进程加密保存，界面上不回显）。 */
function GatewayEditor(props: { readonly url: string; readonly onClose: () => void }) {
  const [url, setUrl] = useState(props.url);
  const [token, setToken] = useState('');
  return (
    <Sheet title={strings.bankTitle} size="md" onClose={props.onClose}>
      <TextField fullWidth variant="secondary" value={url} maxLength={200} onChange={setUrl}>
        <Label>{strings.bankUrl}</Label>
        <Input placeholder={strings.bankUrlPlaceholder} />
      </TextField>
      <TextField fullWidth variant="secondary" type="password" value={token} maxLength={200} onChange={setToken}>
        <Label>{strings.bankToken}</Label>
        <Input />
      </TextField>
      <div className="row">
        <span className="grow" />
        <Button
          variant="primary"
          isDisabled={url.trim() === ''}
          onPress={() => {
            void run({ c: 'gateway.set', url, token }).then((ok) => {
              if (ok) props.onClose();
            });
          }}
        >
          {strings.save}
        </Button>
      </div>
    </Sheet>
  );
}
