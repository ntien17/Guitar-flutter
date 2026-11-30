import { useEffect, useState } from "react";
import { useAuth } from "../auth/AuthProvider";
import { ErrorNotice, Loading } from "../components/common";
type User = {
  user_id: string;
  email: string | null;
  role: string | null;
  status: string | null;
  created_at: string;
  total_count: number;
};
export function UsersPage() {
  const { api } = useAuth();
  const [rows, setRows] = useState<User[]>([]),
    [query, setQuery] = useState(""),
    [page, setPage] = useState(1),
    [revision, setRevision] = useState(0);
  const [loading, setLoading] = useState(true),
    [busy, setBusy] = useState(false),
    [error, setError] = useState<unknown>(null),
    [message, setMessage] = useState("");
  useEffect(() => {
    const abort = new AbortController();
    setLoading(true);
    setError(null);
    api
      .request<{ data: User[] }>(
        `/api/v1/admin/users?page=${page}&page_size=20&q=${encodeURIComponent(query)}`,
        "GET",
        undefined,
        abort.signal,
      )
      .then((r) => {
        if (!abort.signal.aborted) setRows(r.data);
      })
      .catch((e) => {
        if (!abort.signal.aborted) setError(e);
      })
      .finally(() => {
        if (!abort.signal.aborted) setLoading(false);
      });
    return () => abort.abort();
  }, [api, page, query, revision]);
  async function status(user: User) {
    const next = user.status === "active" ? "blocked" : "active";
    if (
      !window.confirm(
        `${next === "blocked" ? "Khóa" : "Mở khóa"} tài khoản ${user.email ?? user.user_id}?`,
      )
    )
      return;
    setBusy(true);
    setError(null);
    try {
      await api.request(`/api/v1/admin/users/${user.user_id}/status`, "PATCH", {
        status: next,
      });
      setMessage("Đã cập nhật quyền truy cập.");
      setRevision((r) => r + 1);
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
          <span className="eyebrow">QUẢN LÝ TRUY CẬP</span>
          <h1>Tài khoản</h1>
          <p>
            Khóa tài khoản sẽ từ chối API nghiệp vụ ở yêu cầu tiếp theo. Cấp
            Admin chỉ thực hiện theo quy trình thủ công.
          </p>
        </div>
      </div>
      {message && (
        <p role="status" className="notice">
          {message}
        </p>
      )}
      {error != null && (
        <ErrorNotice error={error} retry={() => setRevision((r) => r + 1)} />
      )}
      <div className="toolbar">
        <input
          aria-label="Tìm tài khoản"
          placeholder="Tìm email hoặc mã tài khoản…"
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
        <div className="panel empty">Không có tài khoản phù hợp.</div>
      ) : (
        <div className="panel table-wrap">
          <table>
            <thead>
              <tr>
                <th>Tài khoản</th>
                <th>Quyền</th>
                <th>Trạng thái</th>
                <th>Thao tác</th>
              </tr>
            </thead>
            <tbody>
              {rows.map((u) => (
                <tr key={u.user_id}>
                  <td>
                    {u.email ?? "Không có email"}
                    <small className="muted">{u.user_id}</small>
                  </td>
                  <td>{u.role ?? "Chưa cấp"}</td>
                  <td>{u.status ?? "Chưa cấp"}</td>
                  <td>
                    {u.role === "user" ? (
                      <button disabled={busy} onClick={() => void status(u)}>
                        {u.status === "blocked" ? "Mở khóa" : "Khóa"}
                      </button>
                    ) : (
                      <span className="muted">Cần quản trị trực tiếp</span>
                    )}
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
          Trang {page} · {rows[0]?.total_count ?? 0} tài khoản
        </span>
        <button
          disabled={page * 20 >= Number(rows[0]?.total_count ?? 0) || loading}
          onClick={() => setPage((p) => p + 1)}
        >
          Trang sau
        </button>
      </div>
    </main>
  );
}
