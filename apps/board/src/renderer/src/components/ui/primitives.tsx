import type {
  ButtonHTMLAttributes,
  DialogHTMLAttributes,
  InputHTMLAttributes,
  Ref,
  SelectHTMLAttributes,
  TextareaHTMLAttributes,
} from 'react';

export function RawButton({
  type = 'button',
  ref,
  ...props
}: ButtonHTMLAttributes<HTMLButtonElement> & { readonly ref?: Ref<HTMLButtonElement> }) {
  return <button ref={ref} type={type} {...props} />;
}

export function RawSelect({
  ref,
  ...props
}: SelectHTMLAttributes<HTMLSelectElement> & { readonly ref?: Ref<HTMLSelectElement> }) {
  return <select ref={ref} {...props} />;
}

export function RawDialog({
  ref,
  ...props
}: DialogHTMLAttributes<HTMLDialogElement> & { readonly ref?: Ref<HTMLDialogElement> }) {
  return <dialog ref={ref} {...props} />;
}

export function RawInput({
  ref,
  ...props
}: InputHTMLAttributes<HTMLInputElement> & { readonly ref?: Ref<HTMLInputElement> }) {
  return <input ref={ref} {...props} />;
}

export function RawTextarea({
  ref,
  ...props
}: TextareaHTMLAttributes<HTMLTextAreaElement> & { readonly ref?: Ref<HTMLTextAreaElement> }) {
  return <textarea ref={ref} {...props} />;
}
