import {
  createContext,
  useContext,
  useEffect,
  useState,
  Suspense,
  useCallback,
} from "react";
import { NavLink, Outlet, useLocation } from "react-router-dom";
import { useAuth } from "../auth/AuthProvider";
import type { Dashboard } from "../types";
import { ErrorNotice, Loading } from "./common";
import { errorMessage } from '../lib/api';

const ToastContext = createContext<(value: unknown, kind: 'success' | 'error') => void>(() => {});
export const useToast = () => useContext(ToastContext);

const DashboardContext = createContext<{
  stats: Dashboard | null;
  loading: boolean;
  refresh(): void;
}>({ stats: null, loading: true, refresh() {} });
export const useDashboard = () => useContext(DashboardContext);
export function AdminShell() {
  const { api, viewer, port } = useAuth();
  const location = useLocation();
  const [stats, setStats] = useState<Dashboard | null>(null);
  const [error, setError] = useState<unknown>(null);
  const [revision, setRevision] = useState(0);
  const [loading, setLoading] = useState(true);
  const [toast, setToast] = useState<{ message: string; kind: 'success' | 'error' } | null>(null);
  const notify = useCallback((value: unknown, kind: 'success' | 'error') => {
    setToast({ message: kind === 'success' ? String(value) : errorMessage(value), kind });
  }, []);
  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 8000);
    return () => window.clearTimeout(timer);
  }, [toast]);
  useEffect(() => {
    let alive = true;
    setError(null);
    setLoading(true);
    api
      .request<{ data: Dashboard }>("/api/v1/admin/dashboard")
      .then((result) => {
        if (alive) setStats(result.data);
      })
      .catch((error: unknown) => {
        if (alive) {
          setStats(null);
          setError(error);
        }
      })
      .finally(() => {
        if (alive) setLoading(false);
      });
    return () => {
      alive = false;
    };
  }, [api, location.pathname, revision]);
  return (
    <ToastContext.Provider value={notify}>
    <DashboardContext.Provider
      value={{
        stats,
        loading,
        refresh: () => setRevision((value) => value + 1),
      }}
    >
      <div className="admin-layout">
        <a className="skip-link" href="#main-content" onClick={event => {
          event.preventDefault();
          document.getElementById('main-content')?.focus();
        }}>Đến nội dung chính</a>
        {toast && <div className={`toast notice ${toast.kind}`} role={toast.kind === 'error' ? 'alert' : 'status'}>
          <span>{toast.message}</span><button type="button" aria-label="Đóng thông báo" onClick={() => setToast(null)}>×</button>
        </div>}
        <aside className="sidebar">
          <div className="wordmark">
            <span className="brand-mark">G</span>
            <span>
              Guitar Learning<small>QUẢN TRỊ NỘI DUNG</small>
            </span>
          </div>
          <nav aria-label="Quản trị">
            <NavLink to="/" end>
              Tổng quan
            </NavLink>
            <NavLink to="/lessons">Bài học</NavLink>
            <NavLink to="/media">Thư viện ảnh</NavLink>
            <NavLink to="/chords">Hợp âm</NavLink>
            <NavLink to="/songs">Bài hát</NavLink>
            <NavLink to="/exercises">Bài tập</NavLink>
            <NavLink to="/curriculum">Giáo trình mẫu</NavLink>
            <NavLink to="/users">Tài khoản</NavLink>
          </nav>
          <div className="sidebar-foot">
            Nội dung rõ ràng.
            <br />
            Hành trình vững vàng.
          </div>
        </aside>
        <div className="workspace">
          <header>
            <span className="muted">
              Không gian biên tập{" "}
            </span>
            <div className="header-user">
              <span>{viewer?.email ?? "Admin"}</span>
              <button
                onClick={() => {
                  void port.signOut().catch(setError);
                }}
              >
                Đăng xuất
              </button>
            </div>
          </header>
          <main id="main-content" tabIndex={-1} className="main-content">
            {!!error && (
              <ErrorNotice
                error={error}
                retry={() => setRevision((value) => value + 1)}
              />
            )}
            {stats && !stats.writes_enabled && (
              <div className="notice">
                Chế độ chỉ đọc · API ghi đang chờ phê duyệt schema và quyền
                Development.
              </div>
            )}
            <Suspense fallback={<Loading />}>
              <Outlet />
            </Suspense>
          </main>
        </div>
      </div>
    </DashboardContext.Provider>
    </ToastContext.Provider>
  );
}
