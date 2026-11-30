import { Link } from 'react-router-dom';
import { useEffect, useState } from 'react';
import { useAuth } from '../auth/AuthProvider';
import { useDashboard } from '../components/AdminShell';
import { ErrorNotice, Loading } from '../components/common';
import { statusLabel, type Lesson, type Page } from '../types';
export function DashboardPage() {
  const { api } = useAuth();
  const { stats, loading } = useDashboard();
  const [recent, setRecent] = useState<Lesson[] | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    let alive = true;
    const controller = new AbortController();
    setRecent(null); setError(null);
    async function load() {
      const result = await api.request<Page<Lesson>>('/api/v1/admin/lessons?sort=newest&page_size=5', 'GET', undefined, controller.signal);
      if (alive) setRecent(result.data);
    }
    void load().catch(value => { if (alive) setError(value); });
    return () => { alive = false; controller.abort(); };
  }, [api, revision]);
  return (
    <>
      <div className="page-heading">
        <div>
          <p className="eyebrow">GÓC NHÌN HÔM NAY</p>
          <h1>Tổng quan nội dung</h1>
          <p className="muted">Chuẩn bị những bài học giúp người chơi tiến bộ từng ngày.</p>
        </div>
        <div className="lesson-actions"><Link className="button" to="/lessons">Quản lý nội dung</Link><Link className="button primary" to="/lessons/new">
          + Soạn bài học
        </Link></div>
      </div>
      {!stats ? (
        loading ? (
          <Loading />
        ) : (
          <div className="panel empty">Thống kê chưa sẵn sàng. Hãy thử lại bằng nút phía trên.</div>
        )
      ) : (
        <div className="stat-grid">
          {[
            ['Tổng số bài học', stats.lessons.published + stats.lessons.draft + stats.lessons.archived],
            ['Đã xuất bản', stats.lessons.published],
            ['Đang soạn', stats.lessons.draft],
            ['Đã lưu trữ', stats.lessons.archived],
          ].map(([label, count]) => (
            <section className="stat-card" key={label}>
              <p className="muted">{label}</p>
              <strong>{count}</strong>
              <span>Bài học</span>
            </section>
          ))}
        </div>
      )}
      <section className="panel recent-lessons">
        <div className="section-heading"><div><p className="eyebrow">NỘI DUNG MỚI</p><h2>Bài học gần đây</h2></div><Link to="/lessons">Tất cả bài học →</Link></div>
        {error ? <ErrorNotice error={error} retry={() => setRevision(v => v + 1)} /> : !recent ? <Loading /> : !recent.length ?
          <div className="empty"><h3>Chưa có bài học</h3><p>Tạo bản nháp đầu tiên để bắt đầu.</p></div> :
          <ul className="recent-list">{recent.map(lesson => <li key={lesson.id}>
            <div><Link className="title-link" to={`/lessons/${lesson.id}/view`}>{lesson.title}</Link><small className="muted">{lesson.level} · {lesson.duration_minutes} phút{lesson.created_at ? ` · ${new Date(lesson.created_at).toLocaleDateString('vi-VN')}` : ''}</small></div>
            <span className={`badge ${lesson.status}`}>{statusLabel[lesson.status]}</span>
          </li>)}</ul>}
      </section>
      <section className="panel welcome-panel">
        <div>
          <p className="eyebrow">TỪ BẢN NHÁP ĐẾN BÀI HỌC</p>
          <h2>Một nơi để chăm chút nội dung.</h2>
          <p>
            Soạn hướng dẫn, chọn ảnh minh họa và xuất bản khi bài học đã sẵn sàng. Người học chỉ
            thấy các bài đã xuất bản.
          </p>
          <Link className="button" to="/lessons">
            Xem danh sách bài học →
          </Link>
        </div>
        <div className="editorial-mark" aria-hidden="true">
          ♪
        </div>
      </section>
    </>
  );
}
