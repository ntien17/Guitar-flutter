import { useState, type FormEvent } from 'react';
import { useAuth } from '../auth/AuthProvider';
export function Login() {
  const { port } = useAuth();
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const data = new FormData(event.currentTarget);
    setBusy(true);
    setError('');
    try {
      await port.signIn(String(data.get('email')), String(data.get('password')));
    } catch {
      setError('Không thể đăng nhập. Hãy kiểm tra tài khoản, mật khẩu và kết nối.');
    } finally {
      setBusy(false);
    }
  }
  return (
    <div className="login-page">
      <section className="login-story">
        <span className="eyebrow">GUITAR LEARNING</span>
        <h1>
          Mỗi bài học,
          <br />
          một bước tiến.
        </h1>
        <p>Không gian quản trị nội dung dành cho người đồng hành cùng hành trình học guitar.</p>
        <span className="large-mark" aria-hidden="true">
          ♬
        </span>
      </section>
      <main className="login-card">
        <div className="brand-mark">G</div>
        <h2>Chào mừng trở lại</h2>
        <p className="muted">Đăng nhập bằng tài khoản quản trị của bạn.</p>
        <form onSubmit={submit}>
          <label>
            Email
            <input name="email" type="email" autoComplete="username" required disabled={busy} />
          </label>
          <label>
            Mật khẩu
            <input
              name="password"
              type="password"
              autoComplete="current-password"
              required
              disabled={busy}
            />
          </label>
          {error && (
            <p role="alert" className="error-text">
              {error}
            </p>
          )}
          <button className="primary full" disabled={busy}>
            {busy ? 'Đang đăng nhập…' : 'Đăng nhập'}
          </button>
        </form>
        <p className="muted small">Quyền truy cập được xác nhận bởi backend.</p>
      </main>
    </div>
  );
}
