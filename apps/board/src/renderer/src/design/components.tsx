// 大屏端的几个组合件：都是在组件库 HeroUI 的零件上薄薄包一层（E 的 ADR-9），页面里其余控件直接用库的。
// 一屏只有一个主按钮：HeroUI 的 Button 默认是 primary，其余按钮写 variant="tertiary"（中性灰底）。
import { Button, Modal, Surface, Toast, ToggleButton, ToggleButtonGroup, toast as showToast } from '@heroui/react';
import { useEffect, useState, type ReactNode } from 'react';
import { onToast } from '../api';
import { strings } from '../strings';

interface Option<T extends string> {
  readonly value: T;
  readonly label: string;
}

/** 分段选择（单选，点了就选中，不能取消）。value 为空串表示还没选。 */
export function Segmented<T extends string>(props: {
  readonly value: T | '';
  readonly options: readonly Option<T>[];
  readonly onChange: (value: T) => void;
  readonly label: string;
  /** 选项多到一行放不下时，各自成块、自动换行。 */
  readonly wrap?: boolean;
}) {
  return (
    <ToggleButtonGroup
      aria-label={props.label}
      selectionMode="single"
      disallowEmptySelection
      {...(props.wrap === true ? { isDetached: true, className: 'wrap' } : {})}
      selectedKeys={props.value === '' ? [] : [props.value]}
      onSelectionChange={(keys) => {
        const [key] = keys;
        if (key !== undefined) props.onChange(String(key) as T);
      }}
    >
      {props.options.map((option) => (
        <ToggleButton key={option.value} id={option.value}>
          {option.label}
        </ToggleButton>
      ))}
    </ToggleButtonGroup>
  );
}

/** 多选的分段（答案选多个、知识点选至多 3 个）：各自成块，自动换行。 */
export function MultiSegmented(props: {
  readonly value: readonly string[];
  readonly options: readonly (Option<string> & { readonly disabled?: boolean })[];
  readonly onChange: (value: readonly string[]) => void;
  readonly label: string;
}) {
  return (
    <ToggleButtonGroup
      aria-label={props.label}
      selectionMode="multiple"
      isDetached
      className="wrap"
      selectedKeys={props.value}
      onSelectionChange={(keys) => props.onChange([...keys].map(String))}
    >
      {props.options.map((option) => (
        <ToggleButton key={option.value} id={option.value} isDisabled={option.disabled === true}>
          {option.label}
        </ToggleButton>
      ))}
    </ToggleButtonGroup>
  );
}

/**
 * 弹层：标题 + 关闭 + 内容（库的 Modal，自带焦点锁、Esc 和读屏标题）。七处弹窗共用，免得各写一遍 Modal 的七个零件。
 * 开着就渲染、关了就卸载；点遮罩、按 Esc、点右上角的关闭都走 onClose。
 */
export function Sheet(props: {
  readonly title: string;
  readonly children: ReactNode;
  readonly onClose: () => void;
  /** md：填一两项的小表单；lg（默认）：出题、报告这类内容多的。宽度见 theme.css。 */
  readonly size?: 'md' | 'lg';
}) {
  return (
    <Modal.Backdrop
      isOpen
      onOpenChange={(open) => {
        if (!open) props.onClose();
      }}
    >
      <Modal.Container size={props.size ?? 'lg'} scroll="inside">
        <Modal.Dialog>
          <Modal.CloseTrigger aria-label={strings.close} />
          <Modal.Header>
            <Modal.Heading>{props.title}</Modal.Heading>
          </Modal.Header>
          <Modal.Body className="sheet-body">{props.children}</Modal.Body>
        </Modal.Dialog>
      </Modal.Container>
    </Modal.Backdrop>
  );
}

/**
 * 老师私密区：大屏全班都看得见，答案和名单要按住才显示（D 第 3 节"老师私密区"）。
 * 松手就收起；键盘按住空格或回车同样有效（React Aria 的按下 / 松开事件，指针移出也算松手）。
 */
export function HoldToReveal(props: { readonly label: string; readonly children: ReactNode }) {
  const [open, setOpen] = useState(false);
  return (
    <div className="hold">
      <Button variant="tertiary" onPressStart={() => setOpen(true)} onPressEnd={() => setOpen(false)}>
        {props.label}
      </Button>
      {open && (
        <Surface variant="secondary" className="hold-content rounded-2xl p-2">
          {props.children}
        </Surface>
      )}
    </div>
  );
}

/** 全局提示条（库的 Toast）：命令失败等由 api.toast 触发。 */
export function ToastHost() {
  useEffect(
    () =>
      onToast((message) => {
        showToast(message);
      }),
    [],
  );
  return <Toast.Provider placement="bottom" width="calc(var(--mm) * 480)" />;
}
