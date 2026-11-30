import { useEffect, useRef, useState } from 'react';
import { useAuth } from '../auth/AuthProvider';
import { useDashboard, useToast } from './AdminShell';
import { ConfirmDialog } from './ConfirmDialog';
import { ErrorNotice } from './common';
import type { Lesson } from '../types';

const labels = { publish: 'Xuất bản', archive: 'Lưu trữ', restore: 'Khôi phục bản nháp' };
export function LessonActions({ lesson, disabled = false, onChanged }: {
  lesson: Pick<Lesson, 'id' | 'title' | 'status'>; disabled?: boolean; onChanged(lesson: Lesson): void;
}) {
  const { api } = useAuth();
  const { stats, loading, refresh } = useDashboard();
  const toast = useToast();
  const [action, setAction] = useState<keyof typeof labels | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const inFlight = useRef(false);
  const alive = useRef(true);
  useEffect(() => { alive.current = true; return () => { alive.current = false; }; }, []);
  async function confirm() {
    if (!action || inFlight.current) return;
    inFlight.current = true;
    setBusy(true); setError(null);
    try {
      const { data } = await api.request<{ data: Lesson }>(`/api/v1/admin/lessons/${encodeURIComponent(lesson.id)}/${action}`, 'POST');
      if (!alive.current) return;
      setAction(null); onChanged(data); refresh(); toast(`Đã ${labels[action].toLowerCase()} bài học.`, 'success');
    } catch (value) { if (alive.current) { setError(value); toast(value, 'error'); } }
    finally { inFlight.current = false; if (alive.current) setBusy(false); }
  }
  return <div className="lesson-actions">
    {(lesson.status === 'archived' ? ['restore'] as const : lesson.status === 'draft' ? ['publish', 'archive'] as const : ['archive'] as const).map(value =>
      <button type="button" key={value} disabled={disabled || busy || loading || !stats?.writes_enabled}
        onClick={() => { setError(null); setAction(value); }}>{labels[value]}</button>)}
    {action && <ConfirmDialog title={`${labels[action]} bài học?`} busy={busy} onCancel={() => setAction(null)} onConfirm={() => { void confirm(); }}>
      <p><strong>{lesson.title}</strong></p>
      <p>{action === 'publish' ? 'Người học sẽ nhìn thấy nội dung này.' : action === 'archive' ? 'Bài sẽ được ẩn khỏi danh sách người học. Nội dung và tiến độ được giữ nguyên.' : 'Bài trở về bản nháp và chưa hiển thị cho người học.'}</p>
      {!!error && <ErrorNotice error={error} />}
    </ConfirmDialog>}
  </div>;
}
