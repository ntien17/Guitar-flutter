import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { useAuth } from "../auth/AuthProvider";
import { ErrorNotice, Loading } from "../components/common";
import { LessonPreview } from "../components/LessonPreview";
import { ApiError } from "../lib/api";
import type { Lesson, LessonWrite, Page, MediaAsset } from "../types";
function CurriculumCover({ slug, title }: { slug: string; title: string }) {
  const { api } = useAuth();
  const [url, setUrl] = useState<string | null>(null),
    [error, setError] = useState<unknown>(null),
    [revision, setRevision] = useState(0);
  useEffect(() => {
    const abort = new AbortController();
    let imageUrl: string | undefined;
    setUrl(null);
    setError(null);
    api
      .curriculumImage(slug, abort.signal)
      .then((blob) => {
        if (!abort.signal.aborted) {
          imageUrl = URL.createObjectURL(blob);
          setUrl(imageUrl);
        }
      })
      .catch((e) => {
        if (!abort.signal.aborted) setError(e);
      });
    return () => {
      abort.abort();
      if (imageUrl) URL.revokeObjectURL(imageUrl);
    };
  }, [api, slug, revision]);
  if (error)
    return (
      <ErrorNotice error={error} retry={() => setRevision((v) => v + 1)} />
    );
  return url ? (
    <img className="curriculum-cover" src={url} alt={`Minh họa ${title}`} />
  ) : (
    <Loading />
  );
}
type Entry = {
  slug: string;
  lesson: LessonWrite;
  cover: string;
  questions: Record<string, unknown>[];
};
type Chord = {
  name: string;
  level: string;
  positions: number[];
  fingers: number[];
  base_fret: number;
};
type Pack = { version: number; lessons: Entry[]; chords: Chord[] };
export function CurriculumPage() {
  const { api } = useAuth();
  const [pack, setPack] = useState<Pack | null>(null),
    [error, setError] = useState<unknown>(null),
    [selected, setSelected] = useState(0),
    [busy, setBusy] = useState(false),
    [message, setMessage] = useState(""),
    [revision, setRevision] = useState(0),
    [ready, setReady] = useState(false);
  const [pending, setPending] = useState<{
      slug: string;
      id: string;
      next: number;
    } | null>(null),
    [created, setCreated] = useState<Record<string, string>>({});
  useEffect(() => {
    const abort = new AbortController();
    setError(null);
    api
      .request<{ data: Pack }>(
        "/api/v1/admin/curriculum",
        "GET",
        undefined,
        abort.signal,
      )
      .then((r) => {
        if (!abort.signal.aborted) setPack(r.data);
      })
      .catch((e) => {
        if (!abort.signal.aborted) setError(e);
      });
    return () => abort.abort();
  }, [api, revision]);
  async function importChords() {
    if (!pack) return;
    setBusy(true);
    setError(null);
    let added = 0;
    try {
      const old = await api.request<{ data: Chord[] }>("/api/v1/admin/chords");
      const names = new Set(old.data.map((c) => c.name));
      for (const chord of pack.chords) {
        if (names.has(chord.name)) continue;
        try {
          await api.request("/api/v1/admin/chords", "POST", chord);
          added++;
        } catch (e) {
          if (!(e instanceof ApiError && e.code === "CHORD_EXISTS")) throw e;
        }
      }
      setMessage(`Đã thêm ${added} hợp âm. Các hợp âm có sẵn được giữ nguyên.`);
    } catch (e) {
      setError(e);
    } finally {
      setBusy(false);
    }
  }
  async function importLesson(entry: Entry) {
    setBusy(true);
    setError(null);
    setMessage("");
    let id = pending?.slug === entry.slug ? pending.id : created[entry.slug];
    try {
      if (!id) {
        const existing = await api.request<Page<Lesson>>(
          `/api/v1/admin/lessons?q=${encodeURIComponent(entry.lesson.title)}&page_size=50`,
        );
        const match = existing.data.find((l) => l.title === entry.lesson.title);
        if (match) {
          setCreated((c) => ({ ...c, [entry.slug]: match.id }));
          setMessage(
            "Bài có cùng tiêu đề đã tồn tại. Không nhập trùng hoặc ghi đè; mở bài để kiểm tra.",
          );
          return;
        }
        if (
          !entry.cover.startsWith("/curriculum/") ||
          entry.cover.includes("..")
        )
          throw new Error("Invalid cover");
        const blob = await api.curriculumImage(entry.slug);
        const form = new FormData();
        form.append(
          "file",
          new File([blob], `${entry.slug}.png`, { type: "image/png" }),
        );
        const media = await api.request<{ data: MediaAsset }>(
          "/api/v1/admin/media",
          "POST",
          form,
        );
        const saved = await api.request<{ data: Lesson }>(
          "/api/v1/admin/lessons",
          "POST",
          { ...entry.lesson, cover_media_id: media.data.id },
        );
        id = saved.data.id;
        setCreated((c) => ({ ...c, [entry.slug]: id! }));
        setPending({ slug: entry.slug, id, next: 0 });
      }
      const old = await api.request<{ data: Record<string, unknown>[] }>(
        `/api/v1/admin/exercises?lesson_id=${id}&page_size=50`,
      );
      for (let i = 0; i < entry.questions.length; i++) {
        const q = entry.questions[i]!;
        if (old.data.some((row) => row.question_text === q.question_text))
          continue;
        await api.request("/api/v1/admin/exercises", "POST", {
          ...q,
          lesson_id: id,
          is_published: ready,
        });
        setPending({ slug: entry.slug, id, next: i + 1 });
      }
      setPending(null);
      setMessage(
        "Đã nhập bài học kèm ảnh và câu hỏi. Bài học vẫn là bản nháp; mở bài, xem trước rồi xuất bản.",
      );
    } catch (e) {
      setError(e);
      if (id)
        setMessage(
          "Bài học đã được tạo; một phần câu hỏi chưa nhập xong. Có thể tiếp tục mà không ghi đè bài cũ.",
        );
    } finally {
      setBusy(false);
    }
  }
  const entry = pack?.lessons[selected];
  return (
    <main>
      <div className="page-heading">
        <div>
          <span className="eyebrow">GIÁO TRÌNH THỰC HÀNH</span>
          <h1>Thư viện nội dung mẫu</h1>
          <p>
            Nội dung gốc được nhập qua API Admin, không phải dữ liệu giả của ứng
            dụng. Không tự xuất bản hoặc ghi đè bài cũ.
          </p>
        </div>
      </div>
      {error != null && (
        <ErrorNotice error={error} retry={() => setRevision((v) => v + 1)} />
      )}{" "}
      {message && (
        <p role="status" className="notice">
          {message}
        </p>
      )}
      {!pack ? (
        error == null ? (
          <Loading />
        ) : null
      ) : (
        <>
          <div className="toolbar">
            <span>
              {pack.lessons.length} bài · {pack.chords.length} sơ đồ ·{" "}
              {pack.lessons.reduce((n, l) => n + l.questions.length, 0)} câu hỏi
            </span>
            <button disabled={busy} onClick={() => void importChords()}>
              Nhập hợp âm còn thiếu
            </button>
          </div>
          <div className="curriculum-layout">
            <aside className="panel curriculum-index">
              <h2>Danh sách Bài học</h2>
              {pack.lessons.map((e, i) => (
                <button
                  className={selected === i ? "primary" : ""}
                  key={e.slug}
                  disabled={busy}
                  onClick={() => setSelected(i)}
                >
                  {i + 1}. {e.lesson.title}
                </button>
              ))}
            </aside>
            {entry && (
              <section>
                <CurriculumCover slug={entry.slug} title={entry.lesson.title} />
                <LessonPreview lesson={entry.lesson} />
                <section className="panel">
                  <h3>Bài tập cuối bài</h3>
                  {entry.questions.map((q, i) => (
                    <div key={i}>
                      <p>{String(q.question_text)}</p>
                      <ul>
                        {(q.options as string[]).map((o) => (
                          <li key={o}>{o}</li>
                        ))}
                      </ul>
                      <p className="muted">
                        Đáp án Admin: {String(q.correct_answer)} ·{" "}
                        {String(q.explanation)}
                      </p>
                    </div>
                  ))}
                  <label className="checkbox">
                    <input
                      type="checkbox"
                      checked={ready}
                      disabled={busy}
                      onChange={(e) => setReady(e.target.checked)}
                    />
                    Câu hỏi đã duyệt, cho phép hiển thị khi bài học được xuất
                    bản
                  </label>
                  <p>Bản nháp bài học và ảnh vẫn được giữ riêng tư.</p>
                  <button
                    className="primary"
                    disabled={
                      busy ||
                      (!!created[entry.slug] && pending?.slug !== entry.slug)
                    }
                    onClick={() => void importLesson(entry)}
                  >
                    {busy
                      ? "Đang nhập…"
                      : pending?.slug === entry.slug
                        ? "Tiếp tục nhập câu hỏi"
                        : "Nhập thành bản nháp"}
                  </button>
                  {created[entry.slug] && (
                    <Link
                      className="button"
                      to={`/lessons/${created[entry.slug]}`}
                    >
                      Mở bài đã tạo
                    </Link>
                  )}
                </section>
              </section>
            )}
          </div>
        </>
      )}
    </main>
  );
}
