import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthProvider";
import { ErrorNotice, Loading } from "../components/common";

type Exercise = {
  id?: string;
  type: string;
  question_text: string;
  options: string[];
  correct_answer: string;
  explanation: string;
  from_chord: string | null;
  to_chord: string | null;
  audio_url: string | null;
  duration_seconds: number;
  lesson_id: string | null;
  is_published: boolean;
};
const blank = (): Exercise => ({
  type: "chord_recognition",
  question_text: "",
  options: ["", ""],
  correct_answer: "",
  explanation: "",
  from_chord: null,
  to_chord: null,
  audio_url: null,
  duration_seconds: 30,
  lesson_id: null,
  is_published: false,
});
export function ExercisesPage() {
  const { api } = useAuth();
  const [rows, setRows] = useState<Exercise[]>([]),
    [lessons, setLessons] = useState<{ id: string; title: string }[]>([]);
  const [form, setForm] = useState<Exercise | null>(null),
    [error, setError] = useState<unknown>(null);
  const [loading, setLoading] = useState(true),
    [busy, setBusy] = useState(false),
    [message, setMessage] = useState("");
  const [query, setQuery] = useState(""),
    [page, setPage] = useState(1),
    [total, setTotal] = useState(0),
    [revision, setRevision] = useState(0);
  useEffect(() => {
    const abort = new AbortController();
    setLoading(true);
    setError(null);
    Promise.all([
      api.request<{ data: Exercise[]; pagination: { total: number } }>(
        `/api/v1/admin/exercises?page=${page}&page_size=20&q=${encodeURIComponent(query)}`,
        "GET",
        undefined,
        abort.signal,
      ),
      api.request<{ data: { id: string; title: string }[] }>(
        "/api/v1/admin/lessons?page_size=50",
        "GET",
        undefined,
        abort.signal,
      ),
    ])
      .then(([r, l]) => {
        if (!abort.signal.aborted) {
          setRows(r.data);
          setTotal(r.pagination.total);
          setLessons(l.data);
        }
      })
      .catch((e) => {
        if (!abort.signal.aborted) setError(e);
      })
      .finally(() => {
        if (!abort.signal.aborted) setLoading(false);
      });
    return () => abort.abort();
  }, [api, page, query, revision]);
  const change = <K extends keyof Exercise>(key: K, value: Exercise[K]) =>
    setForm((f) => (f ? { ...f, [key]: value } : f));
  async function hide(row: Exercise) {
    if (!window.confirm("Ẩn câu hỏi này? Kết quả đã lưu được giữ nguyên."))
      return;
    setBusy(true);
    setError(null);
    try {
      await api.request(`/api/v1/admin/exercises/${row.id}`, "DELETE");
      setRevision((r) => r + 1);
      setMessage("Đã ẩn câu hỏi.");
    } catch (e) {
      setError(e);
    } finally {
      setBusy(false);
    }
  }
  return (
    <main>
      <div className="page-heading">
        <div>
          <span className="eyebrow">THƯ VIỆN KIẾN THỨC</span>
          <h1>Bài tập</h1>
          <p>
            Câu hỏi được máy chủ chấm điểm; đáp án không gửi trong danh sách
            User.
          </p>
        </div>
        <button
          className="primary"
          onClick={() => {
            setForm(blank());
            setMessage("");
          }}
        >
          Thêm câu hỏi
        </button>
      </div>
      {message && (
        <p role="status" className="notice">
          {message}
        </p>
      )}
      {error != null && (
        <ErrorNotice error={error} retry={() => setRevision((r) => r + 1)} />
      )}
      {form ? (
        <form
          className="panel editor"
          onSubmit={async (e) => {
            e.preventDefault();
            setBusy(true);
            setError(null);
            const { id, ...input } = form;
            try {
              await api.request(
                `/api/v1/admin/exercises${id ? `/${id}` : ""}`,
                id ? "PATCH" : "POST",
                input,
              );
              setForm(null);
              setRevision((r) => r + 1);
              setMessage("Đã lưu câu hỏi.");
            } catch (e) {
              setError(e);
            } finally {
              setBusy(false);
            }
          }}
        >
          <h2>{form.id ? "Sửa câu hỏi" : "Câu hỏi mới"}</h2>
          <label>
            Loại bài tập
            <select
              value={form.type}
              onChange={(e) => change("type", e.target.value)}
            >
              <option value="chord_recognition">Nhận diện hợp âm</option>
              <option value="chord_transition">Chuyển hợp âm</option>
              <option value="rhythm_recognition">Nhận diện tiết tấu</option>
            </select>
          </label>
          <label>
            Câu hỏi
            <textarea
              required
              maxLength={2000}
              value={form.question_text}
              onChange={(e) => change("question_text", e.target.value)}
            />
          </label>
          <fieldset>
            <legend>Đáp án lựa chọn (2–6, không trùng)</legend>
            {form.options.map((option, i) => (
              <label key={i}>
                Lựa chọn {i + 1}
                <input
                  required
                  maxLength={500}
                  value={option}
                  onChange={(e) =>
                    change(
                      "options",
                      form.options.map((v, j) =>
                        j === i ? e.target.value : v,
                      ),
                    )
                  }
                />
              </label>
            ))}
            <div className="actions">
              <button
                type="button"
                disabled={form.options.length >= 6}
                onClick={() => change("options", [...form.options, ""])}
              >
                Thêm lựa chọn
              </button>
              <button
                type="button"
                disabled={form.options.length <= 2}
                onClick={() => change("options", form.options.slice(0, -1))}
              >
                Bớt lựa chọn
              </button>
            </div>
          </fieldset>
          <label>
            Đáp án đúng
            <select
              required
              value={form.correct_answer}
              onChange={(e) => change("correct_answer", e.target.value)}
            >
              <option value="">Chọn đáp án</option>
              {form.options.filter(Boolean).map((v, i) => (
                <option key={i} value={v}>
                  {v}
                </option>
              ))}
            </select>
          </label>
          <label>
            Giải thích
            <textarea
              maxLength={4000}
              value={form.explanation ?? ""}
              onChange={(e) => change("explanation", e.target.value)}
            />
          </label>
          <label>
            Bài học liên quan
            <select
              value={form.lesson_id ?? ""}
              onChange={(e) => change("lesson_id", e.target.value || null)}
            >
              <option value="">Luyện độc lập</option>
              {lessons.map((l) => (
                <option key={l.id} value={l.id}>
                  {l.title}
                </option>
              ))}
            </select>
          </label>
          <div className="form-grid">
            <label>
              Hợp âm đầu
              <input
                value={form.from_chord ?? ""}
                maxLength={30}
                onChange={(e) => change("from_chord", e.target.value || null)}
              />
            </label>
            <label>
              Hợp âm sau
              <input
                value={form.to_chord ?? ""}
                maxLength={30}
                onChange={(e) => change("to_chord", e.target.value || null)}
              />
            </label>
          </div>
          <label>
            URL âm thanh HTTPS (nếu có)
            <input
              type="url"
              value={form.audio_url ?? ""}
              onChange={(e) => change("audio_url", e.target.value || null)}
            />
          </label>
          <label>
            Thời gian gợi ý (giây)
            <input
              type="number"
              min={5}
              max={3600}
              required
              value={form.duration_seconds ?? 30}
              onChange={(e) =>
                change("duration_seconds", Number(e.target.value))
              }
            />
          </label>
          <label className="checkbox">
            <input
              type="checkbox"
              checked={form.is_published}
              onChange={(e) => change("is_published", e.target.checked)}
            />
            Xuất bản câu hỏi
          </label>
          <div className="actions">
            <button className="primary" disabled={busy} type="submit">
              {busy ? "Đang lưu…" : "Lưu câu hỏi"}
            </button>
            <button disabled={busy} type="button" onClick={() => setForm(null)}>
              Hủy
            </button>
          </div>
        </form>
      ) : (
        <>
          <div className="toolbar">
            <input
              aria-label="Tìm câu hỏi"
              placeholder="Tìm câu hỏi…"
              value={query}
              onChange={(e) => {
                setQuery(e.target.value);
                setPage(1);
              }}
            />
          </div>
          {loading ? (
            <Loading />
          ) : rows.length === 0 ? (
            <div className="panel empty">Chưa có câu hỏi phù hợp.</div>
          ) : (
            <div className="panel table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Câu hỏi</th>
                    <th>Loại</th>
                    <th>Trạng thái</th>
                    <th>Thao tác</th>
                  </tr>
                </thead>
                <tbody>
                  {rows.map((r) => (
                    <tr key={r.id}>
                      <td>{r.question_text}</td>
                      <td>{r.type}</td>
                      <td>{r.is_published ? "Đã xuất bản" : "Đang ẩn"}</td>
                      <td>
                        <button
                          disabled={busy}
                          onClick={() =>
                            setForm({
                              ...r,
                              explanation: r.explanation ?? "",
                              correct_answer: r.correct_answer ?? "",
                              duration_seconds: r.duration_seconds ?? 30,
                              options:
                                Array.isArray(r.options) &&
                                r.options.length >= 2 &&
                                r.options.every((v) => typeof v === "string")
                                  ? r.options
                                  : ["", ""],
                            })
                          }
                        >
                          Sửa
                        </button>{" "}
                        <button
                          disabled={busy || !r.is_published}
                          onClick={() => void hide(r)}
                        >
                          Ẩn
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
          <div className="pagination">
            <button
              disabled={page === 1 || loading}
              onClick={() => setPage((p) => p - 1)}
            >
              Trang trước
            </button>
            <span>
              Trang {page} · {total} câu
            </span>
            <button
              disabled={page * 20 >= total || loading}
              onClick={() => setPage((p) => p + 1)}
            >
              Trang sau
            </button>
          </div>
        </>
      )}
    </main>
  );
}
