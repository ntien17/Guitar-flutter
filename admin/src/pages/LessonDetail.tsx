import { useEffect, useState } from 'react';
import { Link, useParams } from 'react-router-dom';
import { useAuth } from '../auth/AuthProvider';
import { LessonActions } from '../components/LessonActions';
import { LessonPreview } from '../components/LessonPreview';
import { ErrorNotice, Loading, PrivateImage } from '../components/common';
import { statusLabel, type Lesson } from '../types';

export function LessonDetail() {
  const { id } = useParams();
  const { api } = useAuth();
  const [lesson, setLesson] = useState<Lesson | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    let alive = true;
    const controller = new AbortController();
    setLesson(null); setError(null);
    api.request<{ data: Lesson }>(`/api/v1/admin/lessons/${encodeURIComponent(id ?? '')}`, 'GET', undefined, controller.signal)
      .then(result => { if (alive) setLesson(result.data); })
      .catch(value => { if (alive) setError(value); });
    return () => { alive = false; controller.abort(); };
  }, [api, id, revision]);
  if (error) return <><Link to="/lessons">← Danh sách</Link><ErrorNotice error={error} retry={() => setRevision(v => v + 1)} /></>;
  if (!lesson) return <Loading />;
  return <>
    <div className="page-heading"><div><p className="eyebrow">CHI TIẾT BÀI HỌC</p><h1>{lesson.title}</h1><span className={`badge ${lesson.status}`}>{statusLabel[lesson.status]}</span></div>
      <div className="lesson-actions"><Link className="button" to="/lessons">← Danh sách</Link><Link className="button primary" to={`/lessons/${lesson.id}`}>Chỉnh sửa</Link></div>
    </div>
    <section className="panel form-panel detail-summary"><p>{lesson.description || 'Chưa có mô tả.'}</p>
      <dl><div><dt>Chủ đề</dt><dd>{lesson.topic}</dd></div><div><dt>Cấp độ</dt><dd>{lesson.level}</dd></div><div><dt>Thời lượng</dt><dd>{lesson.duration_minutes} phút</dd></div><div><dt>Thứ tự</dt><dd>{lesson.order_index}</dd></div></dl>
      <LessonActions lesson={lesson} onChanged={setLesson} />
    </section>
    {lesson.cover_media_id && <PrivateImage id={lesson.cover_media_id} />}
    <LessonPreview lesson={{ ...lesson, content_markdown: lesson.content_markdown ?? '' }} />
  </>;
}
