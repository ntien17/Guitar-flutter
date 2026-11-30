import { useEffect, useId, useRef, type ReactNode } from 'react';

export function ConfirmDialog({ title, children, busy = false, confirmDisabled = false, onCancel, onConfirm }: {
  title: string; children: ReactNode; busy?: boolean; confirmDisabled?: boolean; onCancel(): void; onConfirm(): void;
}) {
  const titleId = useId();
  const panel = useRef<HTMLDivElement>(null);
  const cancel = useRef<HTMLButtonElement>(null);
  useEffect(() => {
    const previous = document.activeElement as HTMLElement | null;
    const overflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    cancel.current?.focus();
    return () => { document.body.style.overflow = overflow; previous?.focus(); };
  }, []);
  return <div className="modal-backdrop">
    <div ref={panel} className="confirm-dialog" role="dialog" aria-modal="true" aria-labelledby={titleId}
      onKeyDown={event => {
        if (event.key === 'Escape' && !busy) { event.preventDefault(); onCancel(); }
        if (event.key === 'Tab') {
          const buttons = [...(panel.current?.querySelectorAll<HTMLElement>('button:not(:disabled), input:not(:disabled), select:not(:disabled), textarea:not(:disabled), a[href], [tabindex="0"]') ?? [])];
          const first = buttons[0], last = buttons.at(-1);
          if (!first) { event.preventDefault(); return; }
          if (event.shiftKey && document.activeElement === first) { event.preventDefault(); last?.focus(); }
          else if (!event.shiftKey && document.activeElement === last) { event.preventDefault(); first.focus(); }
        }
      }}>
      <p className="eyebrow">XÁC NHẬN THAY ĐỔI</p><h2 id={titleId}>{title}</h2>
      {children}
      <div className="dialog-actions"><button ref={cancel} type="button" disabled={busy} onClick={onCancel}>Hủy</button>
        <button type="button" className="primary" disabled={busy || confirmDisabled} onClick={onConfirm}>{busy ? 'Đang xử lý…' : 'Xác nhận'}</button></div>
    </div>
  </div>;
}
