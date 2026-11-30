import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { AuthProvider } from './auth/AuthProvider';
import { realAuth } from './lib/auth';
import { AdminApp } from './App';
import { validateApiBase } from './lib/api';
import './styles.css';

const root = createRoot(document.getElementById('root')!);
try {
  const base = String(import.meta.env.VITE_API_BASE_URL ?? '');
  validateApiBase(base);
  const port = realAuth(
    String(import.meta.env.VITE_SUPABASE_URL ?? ''),
    String(import.meta.env.VITE_SUPABASE_PUBLIC_KEY ?? ''),
  );
  root.render(
    <StrictMode>
      <AuthProvider base={base} port={port}>
        <AdminApp />
      </AuthProvider>
    </StrictMode>,
  );
} catch {
  root.render(
    <main className="access-denied panel">
      <h1>Chưa cấu hình Admin</h1>
      <p>
        Kiểm tra URL API và cấu hình Supabase công khai trong admin/.env. Không dùng
        secret/service_role key.
      </p>
    </main>,
  );
}
