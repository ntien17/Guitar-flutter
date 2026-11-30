import { useEffect, useState } from 'react';
import { useAuth } from '../auth/AuthProvider';
import { ApiError, errorMessage } from '../lib/api';

function fieldLabel(path: string) {
  const labels: Record<string, string> = { title: 'Tiêu đề', topic: 'Chủ đề', level: 'Cấp độ', duration_minutes: 'Thời lượng', order_index: 'Thứ tự', description: 'Mô tả', content_markdown: 'Nội dung hướng dẫn', cover_media_id: 'Ảnh minh họa', content: 'Nội dung block', question: 'Câu hỏi', options: 'Các đáp án', correct_option_id: 'Đáp án đúng', fingers: 'Ngón tay', positions: 'Vị trí bấm' };
  const block = /^body\.content\.blocks\.(\d+)(?:\.data\.(\w+))?/.exec(path);
  if (block) return `Block ${Number(block[1]) + 1}${block[2] ? ` · ${labels[block[2]] ?? 'Nội dung'}` : ''}`;
  return labels[path.replace(/^body\./, '')] ?? 'Trường dữ liệu';
}

export function ErrorNotice({ error, retry }: { error: unknown; retry?: () => void }) {
  return (
    <div className="notice error" role="alert">
      <div><span>{errorMessage(error)}</span>
        {error instanceof ApiError && error.fields.length > 0 && <ul>{error.fields.map((field, i) => <li key={i}>{fieldLabel(field.path)}: giá trị chưa hợp lệ.</li>)}</ul>}
        {error instanceof ApiError && error.requestId && <small>Mã yêu cầu: {error.requestId}</small>}
      </div>
      {retry && (
        <button type="button" onClick={retry}>
          Thử lại
        </button>
      )}
    </div>
  );
}
export function Loading() {
  return (
    <div className="loading" role="status">
      <span className="spinner" /> Đang tải…
    </div>
  );
}
export function PrivateImage({
  id,
  alt = 'Ảnh minh họa bài học',
}: {
  id: string | null;
  alt?: string;
}) {
  const { api } = useAuth();
  const [src, setSrc] = useState<string | null>(null);
  const [failed, setFailed] = useState<unknown>(null);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    setSrc(null);
    setFailed(null);
    if (!id) return;
    const controller = new AbortController();
    let alive = true;
    let url: string | null = null;
    api
      .image(id, controller.signal)
      .then((blob) => {
        if (alive) {
          url = URL.createObjectURL(blob);
          setSrc(url);
        }
      })
      .catch((error: unknown) => {
        if (alive) setFailed(error);
      });
    return () => {
      alive = false;
      controller.abort();
      if (url) URL.revokeObjectURL(url);
    };
  }, [api, id, revision]);
  return src ? (
    <img className="private-image" src={src} alt={alt} />
  ) : (
    <div className="image-placeholder">
      {failed ? <div><span role="alert">{errorMessage(failed)}</span><button type="button" onClick={() => setRevision(value => value + 1)}>Thử tải lại ảnh</button></div> : id ? 'Đang tải ảnh…' : 'Chưa chọn ảnh'}
    </div>
  );
}
