import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { useAuth } from '../auth/AuthProvider';
import { LessonActions } from '../components/LessonActions';
import { ErrorNotice, Loading } from '../components/common';
import { statusLabel, type Lesson, type Page } from '../types';

export function LessonList() {
  const { api } = useAuth();
  const [data, setData] = useState<Page<Lesson> | null>(null);
  const [q, setQ] = useState('');
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(1);
  const [revision, setRevision] = useState(0);
  const [error, setError] = useState<unknown>(null);
  useEffect(() => {
    let alive = true;
    const controller = new AbortController();
    setData(null);
    setError(null);
    const query = new URLSearchParams({
      page: String(page),
      page_size: '12',
      q,
      ...(status ? { status } : {}),
    });
    api
      .request<Page<Lesson>>(`/api/v1/admin/lessons?${query}`, 'GET', undefined, controller.signal)
      .then((result) => {
        if (alive) setData(result);
      })
      .catch((error: unknown) => {
        if (alive) setError(error);
      });
    return () => {
      alive = false;
      controller.abort();
    };
  }, [api, page, q, status, revision]);
  return (
    <>
      <div className="page-heading">
        <div>
          <p className="eyebrow">NỘI DUNG HỌC TẬP</p>
          <h1>Bài học</h1>
          <p className="muted">Soạn, hoàn thiện và xuất bản bài học guitar.</p>
        </div>
        <Link className="button primary" to="/lessons/new">
          + Bài học mới
        </Link>
      </div>
      <section className="panel">
        <div className="toolbar">
          <label className="search-label">
            Tìm theo tiêu đề
            <input
              type="search"
              maxLength={100}
              value={q}
              placeholder="Tìm bài học…"
              onChange={(event) => {
                setQ(event.target.value);
                setPage(1);
              }}
            />
          </label>
          <label>
            Trạng thái
            <select
              value={status}
              onChange={(event) => {
                setStatus(event.target.value);
                setPage(1);
              }}
            >
              <option value="">Tất cả</option>
              {Object.entries(statusLabel).map(([value, label]) => (
                <option key={value} value={value}>
                  {label}
                </option>
              ))}
            </select>
          </label>
          <button type="button" onClick={() => setRevision(value => value + 1)}>Tải lại</button>
        </div>
        <p className="mobile-table-hint muted small">Vuốt ngang bảng để xem trạng thái và thao tác.</p>
        {error ? (
          <ErrorNotice error={error} retry={() => setRevision((value) => value + 1)} />
        ) : !data ? (
          <Loading />
        ) : !data.data.length ? (
          <div className="empty">
            <h2>Chưa có bài học phù hợp</h2>
            <p>Thử bộ lọc khác hoặc bắt đầu một bản nháp mới.</p>
          </div>
        ) : (
          <div className="table-scroll" role="region" aria-label="Bảng bài học" tabIndex={0}>
            <table>
              <thead>
                <tr>
                  <th>Bài học</th>
                  <th>Cấp độ</th>
                  <th>Thời lượng</th>
                  <th>Trạng thái</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {data.data.map((row) => (
                  <tr key={row.id}>
                    <td>
                      <Link className="title-link" to={`/lessons/${row.id}/view`}>
                        {row.title}
                      </Link>
                      <small>{row.topic}</small>
                    </td>
                    <td>{row.level}</td>
                    <td>{row.duration_minutes} phút</td>
                    <td>
                      <span className={`badge ${row.status}`}>{statusLabel[row.status]}</span>
                    </td>
                    <td>
                      <Link to={`/lessons/${row.id}`}>Chỉnh sửa</Link>
                      <LessonActions lesson={row} onChanged={() => {
                        setRevision(value => value + 1);
                      }} />
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {data && (
          <div className="pagination">
            <span>
              {data.meta.total} bài học · Trang {page}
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
      </section>
    </>
  );
}
