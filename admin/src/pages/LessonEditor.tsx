import { useEffect, useRef, useState, type FormEvent } from "react";
import { Link, useBlocker, useNavigate, useParams } from "react-router-dom";
import { useAuth } from "../auth/AuthProvider";
import { useDashboard, useToast } from "../components/AdminShell";
import { ErrorNotice, Loading, PrivateImage } from "../components/common";
import { ApiError } from "../lib/api";
import { imageLimitLabel, imageFileError } from '../lib/media-limits';
import { lessonPayload } from "../lib/lesson-validation";
import { ConfirmDialog } from "../components/ConfirmDialog";
import { LessonActions } from "../components/LessonActions";
import { LessonContentEditor } from '../components/LessonContentEditor';
import { LessonPreview, LessonContentTools } from "../components/LessonPreview";
import {
  statusLabel,
  type Lesson,
  type LessonWrite,
  type MediaAsset,
  type Page,
} from "../types";

const blank: LessonWrite = {
  title: "",
  topic: "",
  level: "basic",
  duration_minutes: 15,
  order_index: 0,
  description: "",
  content_markdown: "",
  cover_media_id: null,
};
export function LessonEditor() {
  const { id } = useParams();
  const { api } = useAuth();
  const { stats, refresh } = useDashboard();
  const navigate = useNavigate();
  const toast = useToast();
  const [confirmPublish, setConfirmPublish] = useState(false);
  const [savedForm, setSavedForm] = useState<LessonWrite>(blank);
  const [form, setForm] = useState<LessonWrite>(blank);
  const [currentStatus, setCurrentStatus] = useState("draft");
  const [media, setMedia] = useState<MediaAsset[]>([]);
  const [mediaPage, setMediaPage] = useState(1);
  const [mediaTotal, setMediaTotal] = useState(0);
  const [mediaLoading, setMediaLoading] = useState(false);
  const [mediaError, setMediaError] = useState<unknown>(null);
  const [mediaRevision, setMediaRevision] = useState(0);
  const [loading, setLoading] = useState(!!id);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<unknown>(null);
  const [loadError, setLoadError] = useState<unknown>(null);
  const [message, setMessage] = useState("");
  const [revision, setRevision] = useState(0);
  const [preview, setPreview] = useState(false);
  const savedId = useRef(id ?? null);
  const inFlight = useRef(false);
  const allowSavedNavigation = useRef(false);
  const dirty = JSON.stringify(form) !== JSON.stringify(savedForm);
  const blocker = useBlocker(({ currentLocation, nextLocation }) =>
    !allowSavedNavigation.current && (dirty || busy) &&
    currentLocation.pathname !== nextLocation.pathname);
  useEffect(() => {
    if (!dirty && !busy) return;
    const warn = (event: BeforeUnloadEvent) => { event.preventDefault(); event.returnValue = ''; };
    window.addEventListener('beforeunload', warn);
    return () => window.removeEventListener('beforeunload', warn);
  }, [dirty, busy]);
  const alive = useRef(true);
  useEffect(() => {
    alive.current = true;
    return () => {
      alive.current = false;
    };
  }, []);
  useEffect(() => {
    let active = true;
    savedId.current = id ?? null;
    setLoadError(null);
    setLoading(!!id);
    if (!id) {
      setForm(blank);
      setSavedForm(blank);
      setCurrentStatus("draft");
      return;
    }
    api
      .request<{ data: Lesson }>(
        `/api/v1/admin/lessons/${encodeURIComponent(id)}`,
      )
      .then(({ data }) => {
        if (!active) return;
        const loaded = {
          title: data.title,
          topic: data.topic,
          level: data.level,
          duration_minutes: data.duration_minutes,
          order_index: data.order_index,
          description: data.description,
          content_markdown: data.content_markdown ?? "",
          cover_media_id: data.cover_media_id,
          ...(data.content === undefined ? {} : { content: data.content }),
        };
        setForm(loaded); setSavedForm(loaded);
        setCurrentStatus(data.status);
      })
      .catch((value: unknown) => {
        if (active) setLoadError(value);
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, [api, id, revision]);
  useEffect(() => {
    let active = true;
    setMediaLoading(true); setMediaError(null);
    api
      .request<Page<MediaAsset>>(`/api/v1/admin/media?page=${mediaPage}&page_size=50`)
      .then((value) => {
        if (active) {
          setMedia(items => mediaPage === 1 ? value.data : [...new Map([...items, ...value.data].map(item => [item.id, item])).values()]);
          setMediaTotal(value.meta.total);
        }
      })
      .catch((value: unknown) => {
        if (active) setMediaError(value);
      }).finally(() => { if (active) setMediaLoading(false); });
    return () => {
      active = false;
    };
  }, [api, mediaPage, mediaRevision]);
  const change = <K extends keyof LessonWrite>(key: K, value: LessonWrite[K]) =>
    setForm((current) => ({ ...current, [key]: value }));
  async function save(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (inFlight.current) return;
    const publish =
      ((event.nativeEvent as SubmitEvent).submitter as HTMLButtonElement | null)
        ?.value === "publish";
    try { lessonPayload(form); } catch (value) { setError(value); toast(value, 'error'); return; }
    if (publish) { setError(null); setConfirmPublish(true); return; }
    await persist(false);
  }
  async function persist(publish: boolean) {
    if (inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError(null);
    setMessage("");
    try {
      const existing = savedId.current;
      const result = await api.request<{ data: Lesson }>(
        existing
          ? `/api/v1/admin/lessons/${existing}`
          : "/api/v1/admin/lessons",
        existing ? "PATCH" : "POST",
        lessonPayload(form),
      );
      savedId.current = result.data.id;
      if (alive.current) {
        const saved = { ...form, content_markdown: result.data.content_markdown ?? form.content_markdown,
          ...(result.data.content === undefined ? {} : { content: result.data.content }) };
        setCurrentStatus(result.data.status); setForm(saved); setSavedForm(saved);
      }
      if (publish)
        await api.request(
          `/api/v1/admin/lessons/${result.data.id}/publish`,
          "POST",
        );
      if (!alive.current) return;
      setCurrentStatus(publish ? "published" : result.data.status);
      setConfirmPublish(false);
      toast(publish ? "Đã xuất bản bài học." : "Đã lưu bài học.", "success");
      setMessage(publish ? "Đã xuất bản bài học." : "Đã lưu bài học.");
      refresh();
      if (!id) {
        allowSavedNavigation.current = true;
        navigate(`/lessons/${result.data.id}`, { replace: true });
        allowSavedNavigation.current = false;
      }
    } catch (value) {
      if (alive.current) { setError(value); toast(value, "error"); }
    } finally {
      inFlight.current = false;
      if (alive.current) setBusy(false);
    }
  }
  async function upload(file: File | undefined) {
    if (!file || inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError(null);
    setMessage("");
    try {
      const invalid = imageFileError(file);
      if (invalid) throw new ApiError(invalid);
      const body = new FormData();
      body.append("file", file);
      const result = await api.request<{ data: MediaAsset }>(
        "/api/v1/admin/media",
        "POST",
        body,
      );
      if (alive.current) {
        setMedia((items) => [result.data, ...items]);
        setMediaTotal(total => total + 1);
        change("cover_media_id", result.data.id);
        setMessage("Đã upload ảnh. Hãy lưu bài để gắn ảnh.");
      }
    } catch (value) {
      if (alive.current) setError(value);
    } finally {
      inFlight.current = false;
      if (alive.current) setBusy(false);
    }
  }
  if (loading) return <Loading />;
  if (loadError)
    return (
      <ErrorNotice
        error={loadError}
        retry={() => setRevision((value) => value + 1)}
      />
    );
  const disabled = busy || !stats?.writes_enabled;
  return (
    <>
      {blocker.state === 'blocked' && <ConfirmDialog title="Rời trang khi chưa lưu?" busy={busy}
        onCancel={() => blocker.reset()} onConfirm={() => blocker.proceed()}>
        <p>Những thay đổi chưa lưu sẽ bị bỏ. Bài học trên máy chủ được giữ nguyên.</p>
      </ConfirmDialog>}
      <div className="page-heading">
        <div>
          <p className="eyebrow">BIÊN TẬP NỘI DUNG</p>
          <h1>{id ? "Chỉnh sửa bài học" : "Soạn bài học mới"}</h1>
          <span className={`badge ${currentStatus}`}>
            {statusLabel[currentStatus as keyof typeof statusLabel]}
          </span>
        </div>
        <Link className="button" to="/lessons">
          ← Danh sách
        </Link>
      </div>
      {confirmPublish && <ConfirmDialog title="Lưu và xuất bản bài học?" busy={busy} onCancel={() => setConfirmPublish(false)} onConfirm={() => { void persist(true); }}>
        <p>Người học sẽ thấy phiên bản nội dung hiện tại sau khi lưu và xuất bản.</p>
        {!!error && <ErrorNotice error={error} />}
      </ConfirmDialog>}
      {id && <section className="panel form-panel lesson-state-panel">
        <LessonActions lesson={{ id, title: form.title, status: currentStatus as Lesson['status'] }} disabled={busy || dirty} onChanged={row => { setCurrentStatus(row.status); }} />
        {dirty && <p className="muted small">Lưu thay đổi trước khi chuyển trạng thái bài học.</p>}
      </section>}
      {error && !confirmPublish && <ErrorNotice error={error} />}{" "}
      {message && (
        <div className="notice success" role="status">
          {message}
        </div>
      )}
      <div className={`editor-save-state notice ${dirty ? '' : 'success'}`} role="status">
        {busy ? 'Đang xử lý, vui lòng chờ…' : dirty ? 'Có thay đổi chưa lưu. Chỉ gửi nội dung khi bạn bấm lưu.' : 'Nội dung đang khớp bản đã tải hoặc đã lưu.'}
      </div>
      <button type="button" onClick={() => setPreview((v) => !v)}>
        {preview ? "Đóng xem trước" : "Xem trước bài học"}
      </button>
      {preview && <LessonPreview lesson={form} />}
      <form
        onSubmit={(event) => {
          void save(event);
        }}
      >
        <fieldset disabled={disabled}>
          <div className="editor-grid">
            <section className="panel form-panel">
              <label>
                Tiêu đề
                <input
                  required
                  maxLength={200}
                  value={form.title}
                  onChange={(event) => change("title", event.target.value)}
                  placeholder="Ví dụ: Làm quen với hợp âm Đô trưởng"
                />
              </label>
              <div className="two-columns">
                <label>
                  Chủ đề
                  <input
                    required
                    maxLength={100}
                    value={form.topic}
                    onChange={(event) => change("topic", event.target.value)}
                  />
                </label>
                <label>
                  Cấp độ
                  <input
                    required
                    maxLength={50}
                    value={form.level}
                    onChange={(event) => change("level", event.target.value)}
                  />
                </label>
              </div>
              <div className="two-columns">
                <label>
                  Thời lượng (phút)
                  <input
                    required
                    type="number"
                    min={1}
                    max={600}
                    value={form.duration_minutes}
                    onChange={(event) =>
                      change("duration_minutes", Number(event.target.value))
                    }
                  />
                </label>
                <label>
                  Thứ tự hiển thị
                  <input
                    required
                    type="number"
                    min={0}
                    max={1000000}
                    value={form.order_index}
                    onChange={(event) =>
                      change("order_index", Number(event.target.value))
                    }
                  />
                </label>
              </div>
              <label>
                Mô tả ngắn
                <textarea
                  rows={3}
                  maxLength={2000}
                  value={form.description}
                  onChange={(event) =>
                    change("description", event.target.value)
                  }
                />
              </label>
              {!form.content && <><label>
                Nội dung hướng dẫn
                <textarea
                  className="instructions"
                  required
                  rows={14}
                  maxLength={50000}
                  value={form.content_markdown}
                  onChange={(event) =>
                    change("content_markdown", event.target.value)
                  }
                  placeholder="Tư thế, thế bấm, cách luyện tập…"
                />
              </label>
              <LessonContentTools
                value={form.content_markdown}
                onChange={(value) => change("content_markdown", value)}
              />
              </>}
              <p className="muted small">
                Dùng tiêu đề ## để chia bước học. Flutter lưu bước hiện tại và
                cho người học tiếp tục.
              </p>
              <p className="muted small">
                Lưu thay đổi giữ nguyên trạng thái hiện tại. Bài lưu trữ cần được khôi phục trước khi xuất bản.
              </p>
            </section>
            <aside className="panel form-panel">
              <h2>Ảnh minh họa</h2>
              <PrivateImage id={form.cover_media_id} />
              <label>
                Chọn từ thư viện
                <select
                  value={form.cover_media_id ?? ""}
                  onChange={(event) =>
                    change("cover_media_id", event.target.value || null)
                  }
                >
                  <option value="">Không có ảnh</option>
                  {form.cover_media_id &&
                    !media.some((item) => item.id === form.cover_media_id) && (
                      <option value={form.cover_media_id}>Ảnh hiện tại</option>
                    )}
                  {media.map((item) => (
                    <option key={item.id} value={item.id}>
                      {item.file_name}
                    </option>
                  ))}
                </select>
              </label>
              {mediaLoading && <p role="status">Đang tải thư viện ảnh…</p>}
              {!!mediaError && <ErrorNotice error={mediaError} retry={() => setMediaRevision(v => v + 1)} />}
              {media.length < mediaTotal && <button type="button" disabled={mediaLoading}
                onClick={() => setMediaPage(v => v + 1)}>Tải thêm ảnh ({media.length}/{mediaTotal})</button>}
              <label className="upload-zone">
                Upload ảnh mới
                <input
                  type="file"
                  accept="image/jpeg,image/png,image/webp"
                  onChange={(event) => {
                    void upload(event.target.files?.[0]);
                    event.target.value = "";
                  }}
                />
                <small>JPEG, PNG, WebP · tối đa {imageLimitLabel}</small>
              </label>
              <p className="muted small">
                Ảnh nháp được lưu riêng tư. Chỉ bài đã xuất bản mới hiển thị cho
                người học.
              </p>
            </aside>
          </div>
          <LessonContentEditor value={form.content} legacy={form.content_markdown} media={media}
            onChange={value => change('content', value === null && savedForm.content === undefined ? undefined : value)} />
          <div className="form-actions">
            <span className="muted">
              {busy ? "Đang xử lý…" : "Sẵn sàng lưu thay đổi"}
            </span>
            <div>
              <button type="submit" value="draft">
                {id ? "Lưu thay đổi" : "Lưu bản nháp"}
              </button>
              <button className="primary" type="submit" value="publish" disabled={currentStatus === "archived"}>
                Lưu & xuất bản
              </button>
            </div>
          </div>
        </fieldset>
      </form>
    </>
  );
}
