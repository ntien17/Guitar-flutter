import { defineConfig } from 'vitest/config';
import { loadEnv } from 'vite';
import react from '@vitejs/plugin-react';
import { validatePublicKey } from './src/lib/auth.ts';

export default defineConfig(({ command, mode, isPreview }) => {
  if (command === 'build' && !isPreview && mode === 'production') {
    const env = loadEnv(mode, '.', 'VITE_');
    for (const field of ['VITE_API_BASE_URL', 'VITE_SUPABASE_URL']) {
      let url: URL;
      try { url = new URL(env[field] ?? ''); }
      catch { throw new Error(`Missing or invalid Production ${field}`); }
      if (url.protocol !== 'https:' || url.username || url.password || url.search || url.hash ||
          url.pathname !== '/' || ['localhost', '127.0.0.1', '[::1]', 'tegpwgotenoqisbwigqv.supabase.co'].includes(url.hostname)) {
        throw new Error(`Configure a Production HTTPS origin for ${field}`);
      }
    }
    if (!validatePublicKey(env.VITE_SUPABASE_PUBLIC_KEY ?? '')) throw new Error('Configure VITE_SUPABASE_PUBLIC_KEY for Production');
  }
  return {
    plugins: [react()],
    test: { environment: 'jsdom', setupFiles: ['./tests/setup.ts'] },
  };
});
