import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';
import { parseEnv } from './config/env.js';
import { createApp } from './app.js';

// Resolve backend/.env for both src/server.ts and dist/server.js. Do not load
// the Flutter root .env, and do not read .env when importing app.ts in tests.
if (process.env.NODE_ENV !== 'production') {
  dotenv.config({ path: fileURLToPath(new URL('../.env', import.meta.url)), quiet: true });
}
try {
  const config = parseEnv(process.env);
  const server = createApp(config).listen(config.port, config.host);
  server.once('listening', () => {
    console.info(`Guitar Learning API listening on ${config.host}:${config.port}; access source: ${config.accessSource}; learning writes: ${config.stage3WriteEnabled}`);
  });
  server.on('error', (error: NodeJS.ErrnoException) => {
    console.error(error.code === 'EADDRINUSE'
      ? `Backend port ${config.port} is already in use. Use the existing Backend or stop its original terminal with Ctrl+C before restarting.`
      : `Backend could not listen on ${config.host}:${config.port} (${error.code ?? 'UNKNOWN'}). Check HOST/PORT.`);
    process.exitCode = 1;
  });
  for (const signal of ['SIGINT', 'SIGTERM'] as const) {
    process.once(signal, () => {
      server.close(() => { process.exitCode = 0; });
      setTimeout(() => process.exit(1), 10000).unref();
    });
  }
} catch (error) {
  // parseEnv deliberately includes variable names only, never their values.
  console.error(error instanceof Error && error.message.startsWith('Invalid environment:')
    ? error.message : 'Backend startup failed.');
  process.exitCode = 1;
}
