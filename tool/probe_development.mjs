// Read-only network diagnostics. Never signs in, calls RPCs, or writes data.
// Prints no key, token, user row, Auth setting value, or raw upstream error.
import { readFile } from 'node:fs/promises';
import { createRequire } from 'node:module';

const root = new URL('../', import.meta.url);
const require = createRequire(new URL('backend/package.json', root));
const { parse } = require('dotenv');
async function env(path) {
  try { return parse(await readFile(new URL(path, root))); }
  catch (e) { if (e.code === 'ENOENT') return {}; throw e; }
}
const backend = await env('backend/.env');
const flutter = await env('.env');
const admin = { ...await env('admin/.env'), ...await env('admin/.env.local') };
const report = {
  scope: 'READ ONLY; public API connectivity/metadata, not database identity or JWT/RLS acceptance',
  project_ref: null,
  configuration: {
    same_project: false,
    admin_secret_configured: Boolean(backend.SUPABASE_ADMIN_KEY),
    access_source: backend.ACCESS_SOURCE ?? 'disabled',
    read_enabled: backend.STAGE3_READ_ENABLED ?? 'false',
    write_enabled: backend.STAGE3_WRITE_ENABLED ?? 'false',
    stage3_approved: backend.STAGE3_SCHEMA_APPROVED ?? 'false',
    mvp_approved: backend.MVP_SCHEMA_APPROVED ?? 'false',
  },
  checks: [],
};
try {
  const base = new URL(backend.SUPABASE_URL);
  if (base.protocol !== 'https:' || !/^[a-z0-9]{20}\.supabase\.co$/.test(base.hostname)
    || base.username || base.password || base.search || base.hash || base.pathname !== '/') {
    throw new Error('CONFIG');
  }
  const key = backend.SUPABASE_PUBLIC_KEY;
  const legacyAnon = (() => {
    try { return JSON.parse(Buffer.from(key.split('.')[1], 'base64url')).role === 'anon'; }
    catch { return false; }
  })();
  if (!(key?.startsWith('sb_publishable_') || legacyAnon)) throw new Error('CONFIG');
  report.project_ref = base.hostname.split('.')[0];
  report.configuration.same_project = [flutter.SUPABASE_URL, admin.VITE_SUPABASE_URL]
    .every(value => { try { return new URL(value).origin === base.origin; } catch { return false; } });
  const headers = { apikey: key, ...(legacyAnon ? { Authorization: `Bearer ${key}` } : {}) };
  for (const [name, path, accept] of [
    ['auth_settings', '/auth/v1/settings', 'application/json'],
    ['public_openapi', '/rest/v1/', 'application/openapi+json'],
  ]) {
    try {
      const response = await fetch(new URL(path, base), {
        headers: { ...headers, Accept: accept, 'Accept-Profile': 'public' },
        redirect: 'error', signal: AbortSignal.timeout(15000),
      });
      const check = { name, status: response.status, result: response.ok ? 'PASS' : 'FAIL' };
      if (name === 'public_openapi' && response.ok) {
        const json = await response.json();
        check.visible_columns = Object.fromEntries([
          'profiles', 'reminders', 'lessons', 'user_access', 'media_assets',
          'exercises', 'exercise_attempts', 'practice_sessions', 'user_lesson_progress', 'favorites',
        ].map(table => [table, Object.keys(json.definitions?.[table]?.properties ?? {})]));
        check.note = 'Anon-visible schema only. Missing definitions do not prove missing tables; use SQL Editor metadata.';
      } else if (!response.ok) {
        const error = await response.json().catch(() => ({}));
        if (typeof error.code === 'string' && /^[A-Za-z0-9_]{1,40}$/.test(error.code))
          check.upstream_code = error.code;
        const known = {
          PGRST301: 'JWT verification failed (including expired or invalid token).',
          PGRST302: 'Anonymous access is disabled or a user JWT is required.',
          PGRST303: 'JWT claims validation failed.',
          '42501': 'Database role lacks access; SQL Editor metadata is required.',
        };
        check.note = known[error.code] ?? 'No upstream message printed; inspect SQL Editor metadata before changing credentials or grants.';
      } else { await response.body?.cancel(); }
      report.checks.push(check);
    } catch {
      report.checks.push({ name, result: 'FAIL', reason: 'NETWORK_OR_RESPONSE_ERROR (details omitted to protect credentials)' });
    }
  }
} catch {
  report.checks.push({ name: 'local_configuration', result: 'FAIL', reason: 'Missing or unsupported project URL/public key; no network request sent.' });
}
console.log(JSON.stringify(report, null, 2));
if (!report.configuration.same_project || report.checks.some(c => c.result !== 'PASS')) process.exitCode = 1;
