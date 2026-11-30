import { useEffect, useRef, useState } from 'react';
import { useAuth } from '../auth/AuthProvider';
import { useDashboard } from '../components/AdminShell';
import { ErrorNotice, Loading, PrivateImage } from '../components/common';
import { ApiError } from '../lib/api';
import { imageFileError, imageLimitLabel } from '../lib/media-limits';
import { ConfirmDialog } from '../components/ConfirmDialog';
import type { MediaAsset, Page } from '../types';

export function MediaLibrary() {
  const { api } = useAuth();
  const { stats } = useDashboard();
  const [data, setData] = useState<Page<MediaAsset> | null>(null);
  const [page, setPage] = useState(1);
  const [revision, setRevision] = useState(0);
  const [error, setError] = useState<unknown>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const inFlight = useRef(false);
  const [deleting, setDeleting] = useState<MediaAsset | null>(null);
  useEffect(() => {
    let alive = true;
    setData(null);
    setError(null);
    api
      .request<Page<MediaAsset>>(`/api/v1/admin/media?page=${page}&page_size=12`)
      .then((result) => {
        if (alive) setData(result);
      })
      .catch((value: unknown) => {
        if (alive) setError(value);
      });
    return () => {
      alive = false;
    };
  }, [api, page, revision]);
  async function upload(file: File | undefined) {
    if (!file || inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError(null);
    setMessage('');
    try {
      const invalid = imageFileError(file);
      if (invalid) throw new ApiError(invalid);
      const body = new FormData();
      body.append('file', file);
      await api.request('/api/v1/admin/media', 'POST', body);
      setMessage('Đã upload ảnh vào thư viện.');
      setPage(1);
      setRevision((value) => value + 1);
    } catch (value) {
      setError(value);
    } finally {
      inFlight.current = false;
      setBusy(false);
    }
  }
  async function remove(id: string) {
    if (inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError(null);
    setMessage('');
    try {
      await api.request(`/api/v1/admin/media/${id}`, 'DELETE');
      setMessage('Đã xóa ảnh chưa được sử dụng.');
      setDeleting(null);
      setRevision((value) => value + 1);
    } catch (value) {
      setError(value);
    } finally {
      inFlight.current = false;
      setBusy(false);
    }
  }
  return (
    <>
      {deleting && <ConfirmDialog title="Xóa ảnh chưa sử dụng?" busy={busy}
        onCancel={() => setDeleting(null)} onConfirm={() => { void remove(deleting.id); }}>
        <p>{deleting.file_name}</p><p>Máy chủ sẽ từ chối nếu ảnh đang được bài học tham chiếu.</p>
        {!!error && <ErrorNotice error={error} />}
      </ConfirmDialog>}
      <div className="page-heading">
        <div>
          <p className="eyebrow">TÀI NGUYÊN BIÊN TẬP</p>
          <h1>Thư viện ảnh</h1>
          <p className="muted">Ảnh private để minh họa cho bài học của bạn.</p>
        </div>
        <label className="button primary file-button">
          + Upload ảnh
          <input
            aria-label="Upload ảnh"
            disabled={busy || !stats?.writes_enabled}
            type="file"
            accept="image/jpeg,image/png,image/webp"
            onChange={(event) => {
              void upload(event.target.files?.[0]);
              event.target.value = '';
            }}
          />
        </label>
      </div>
      <p className="muted small">
        JPEG, PNG, WebP · tối đa {imageLimitLabel} · không xóa được ảnh đang gắn với bài học, kể cả bài lưu trữ.
      </p>
      {busy && <div className="notice" role="status"><progress aria-label="Đang xử lý ảnh" /> Đang xử lý ảnh, vui lòng chờ…</div>}
      {error && <ErrorNotice error={error} retry={() => setRevision((value) => value + 1)} />}{' '}
      {message && (
        <div role="status" className="notice success">
          {message}
        </div>
      )}
      {!data && !error ? (
        <Loading />
      ) : data && !data.data.length ? (
        <section className="panel empty">
          <h2>Thư viện chưa có ảnh</h2>
          <p>Upload ảnh đầu tiên để bắt đầu minh họa bài học.</p>
        </section>
      ) : (
        <div className="media-grid">
          {data?.data.map((row) => (
            <article className="panel media-card" key={row.id}>
              <PrivateImage id={row.id} alt={row.file_name} />
              <div>
                <strong>{row.file_name}</strong>
                <p className="muted small">
                  {(row.size_bytes / 1024).toFixed(1)} KiB · {row.mime_type}
                </p>
                <button
                  disabled={busy || !stats?.writes_enabled}
                  onClick={() => {
                    setError(null); setDeleting(row);
                  }}
                >
                  Xóa nếu chưa dùng
                </button>
              </div>
            </article>
          ))}
        </div>
      )}
      {data && (
        <div className="pagination">
          <span>
            {data.meta.total} ảnh · Trang {page}
          </span>
          <div>
            <button disabled={page <= 1} onClick={() => setPage((value) => value - 1)}>
              Trước
            </button>
            <button
              disabled={page * 12 >= data.meta.total}
              onClick={() => setPage((value) => value + 1)}
            >
              Sau
            </button>
          </div>
        </div>
      )}
    </>
  );
}
