import type { IncomingMessage, ServerResponse } from 'node:http';
import { parseEnv } from '../src/config/env.js';
import { createApp } from '../src/app.js';

let cachedHandler: ((req: IncomingMessage, res: ServerResponse) => unknown) | null = null;
let initErrorMessage: string | null = null;

try {
  const config = parseEnv(process.env);
  cachedHandler = createApp(config);
} catch (err) {
  initErrorMessage =
    err instanceof Error && err.message.startsWith('Invalid environment:')
      ? err.message
      : 'Backend initialization failed.';
  console.error('[vercel-init]', err);
}

export default function handler(req: IncomingMessage, res: ServerResponse) {
  if (cachedHandler) {
    return cachedHandler(req, res);
  }
  res.statusCode = 500;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.end(JSON.stringify({ ok: false, error: initErrorMessage }));
}
