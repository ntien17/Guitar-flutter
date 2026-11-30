// Explicit in-memory development/test transport. Never imported by server.ts.
// Unknown URLs throw; this transport cannot reach a real Supabase project.
import { randomUUID } from 'node:crypto';
import sharp from 'sharp';
import { parseEnv } from '../config/env.js';
import { SupabaseClientFactory } from '../lib/supabase.js';

export const mockIds = {
  admin: '11111111-1111-4111-8111-111111111111',
  user: '22222222-2222-4222-8222-222222222222',
  blocked: '33333333-3333-4333-8333-333333333333',
  other: '44444444-4444-4444-8444-444444444444',
};
export const mockToken = (kind: keyof typeof mockIds) =>
  `e30.${Buffer.from(JSON.stringify({ sub: mockIds[kind], exp: 4_000_000_000 })).toString('base64url')}.mock_only_signature`;
export const mockConfig = (overrides: NodeJS.ProcessEnv = {}) =>
  parseEnv({
    NODE_ENV: 'test',
    HOST: '127.0.0.1',
    PORT: '3001',
    CORS_ORIGINS: 'http://localhost:5173,http://localhost:7357',
    SUPABASE_URL: 'https://mock.invalid',
    SUPABASE_PUBLIC_KEY: 'sb_publishable_mock_only',
    SUPABASE_ADMIN_KEY: 'sb_secret_mock_only',
    ACCESS_SOURCE: 'user_access',
    STAGE3_READ_ENABLED: 'true',
    STAGE3_WRITE_ENABLED: 'true',
    STAGE3_SCHEMA_APPROVED: 'true',
    ...overrides,
  });
export type MockRow = Record<string, unknown>;
export async function createMockSupabase(overrides: NodeJS.ProcessEnv = {}) {
  const config = mockConfig(overrides);
  const lessonId = '55555555-5555-4555-8555-555555555555';
  const draftId = '66666666-6666-4666-8666-666666666666';
  const mediaId = '77777777-7777-4777-8777-777777777777';
  const draftMediaId = '88888888-8888-4888-8888-888888888888';
  const png = await sharp({
    create: { width: 400, height: 240, channels: 3, background: '#1f5544' },
  })
    .png()
    .toBuffer();
  const lessons = new Map<string, MockRow>();
  const media = new Map<string, MockRow>();
  const objects = new Map<string, Buffer>();
  const calls: { path: string; method: string; actor: string; body: unknown }[] = [];
  const base = {
    topic: 'Hợp âm',
    level: 'basic',
    duration_minutes: 15,
    order_index: 1,
    thumbnail_url: null,
    video_url: null,
    content_markdown:
      'Đặt ngón tay lên dây đàn, gảy từng dây chậm và kiểm tra âm thanh.\n\nLuyện chuyển hợp âm trong 5 phút.',
    is_locked_by_default: false,
    created_at: '2026-11-13T00:00:00Z',
    description: 'Làm quen với hợp âm và tư thế bấm đàn.',
  };
  lessons.set(lessonId, {
    ...base,
    id: lessonId,
    title: 'Hợp âm đầu tiên của bạn',
    status: 'published',
    cover_media_id: mediaId,
  });
  lessons.set(draftId, {
    ...base,
    id: draftId,
    title: 'Bản nháp luyện chuyển hợp âm',
    status: 'draft',
    cover_media_id: draftMediaId,
  });
  for (const id of [mediaId, draftMediaId]) {
    const object_path = `lessons/${id}.png`;
    objects.set(object_path, png);
    media.set(id, {
      id,
      bucket_id: 'lesson-images',
      object_path,
      file_name: 'guitar-practice.png',
      mime_type: 'image/png',
      size_bytes: png.length,
      created_by: mockIds.admin,
      created_at: '2026-11-13T00:00:00Z',
    });
  }
  const access = new Map<string, MockRow>(
    Object.entries(mockIds).map(([key, id]) => [
      id,
      {
        user_id: id,
        role: key === 'admin' ? 'admin' : 'user',
        status: key === 'blocked' ? 'blocked' : 'active',
      },
    ]),
  );
  const failures = {
    missingAccess: false,
    missingSchema: false,
    metadataInsert: '',
    metadataCommitUncertain: false,
    cleanup: false,
    storageUpload: false,
    bucketPublic: false,
  };
  const json = (body: unknown, status = 200, total?: number) =>
    new Response(JSON.stringify(body), {
      status,
      headers: {
        'Content-Type': 'application/json',
        'X-Supabase-Api-Version': '2024-01-01',
        ...(total === undefined ? {} : { 'Content-Range': `0-${Math.max(0, total - 1)}/${total}` }),
      },
    });
  const transport: typeof fetch = async (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input));
    if (url.origin !== config.supabaseUrl) throw new Error('Mock forbids external network');
    const headers = new Headers(init?.headers);
    const method = init?.method ?? 'GET';
    const auth = headers.get('Authorization');
    const key = Object.keys(mockIds).find(
      (kind) => auth === `Bearer ${mockToken(kind as keyof typeof mockIds)}`,
    ) as keyof typeof mockIds | undefined;
    const service = headers.get('apikey') === config.supabaseAdminKey;
    const userId = key ? mockIds[key] : '';
    const role = access.get(userId);
    const active = role?.status === 'active';
    const admin = active && role?.role === 'admin';
    let body: unknown = null;
    if (typeof init?.body === 'string') {
      try {
        body = JSON.parse(init.body);
      } catch {
        body = init.body;
      }
    }
    calls.push({
      path: url.pathname,
      method,
      actor: service ? 'service' : (key ?? 'invalid'),
      body,
    });
    if (url.pathname === '/auth/v1/user')
      return key
        ? json({ id: userId, email: `${key}@mock.invalid`, user_metadata: { role: 'admin' } })
        : json({ code: 'bad_jwt' }, 401);
    if (!key && !service) return json({ code: '42501' }, 403);
    if (url.pathname === '/storage/v1/bucket/lesson-images')
      return json({
        id: 'lesson-images',
        name: 'lesson-images',
        public: failures.bucketPublic,
        file_size_limit: 10485760,
        allowed_mime_types: ['image/jpeg', 'image/png', 'image/webp'],
      });
    if (url.pathname.startsWith('/storage/v1/object')) {
      if (method === 'DELETE') {
        if (!service) return json({ error: 'denied' }, 403);
        if (failures.cleanup) return json({ error: 'unavailable' }, 500);
        const prefixes = (body as { prefixes: string[] }).prefixes;
        prefixes.forEach((path) => objects.delete(path));
        return json(prefixes.map((name) => ({ name })));
      }
      const marker = '/lesson-images/';
      const path = decodeURIComponent(
        url.pathname.slice(url.pathname.indexOf(marker) + marker.length),
      );
      if (method === 'POST') {
        if (!service) return json({ error: 'denied' }, 403);
        if (failures.storageUpload) return json({ error: 'unavailable' }, 500);
        if (objects.has(path)) return json({ error: 'duplicate' }, 409);
        objects.set(path, Buffer.from(init?.body as Uint8Array));
        return json({ Key: `lesson-images/${path}`, Id: randomUUID() });
      }
      const row = [...media.values()].find((item) => item.object_path === path);
      const visible =
        service ||
        admin ||
        (active &&
          row &&
          [...lessons.values()].some((item) => item.status === 'published' && (item.cover_media_id === row.id ||
            (item.content as {blocks?:{type:string;data:{media_id?:string}}[]}|undefined)?.blocks?.some(b => b.type==='image' && b.data.media_id === row.id))));
      if (!visible || !objects.has(path)) return json({ error: 'not found' }, 404);
      return new Response(new Uint8Array(objects.get(path)!), {
        headers: { 'Content-Type': String(row?.mime_type ?? 'image/png') },
      });
    }
    if (!url.pathname.startsWith('/rest/v1/')) throw new Error('Unexpected mock route');
    const table = url.pathname.split('/').at(-1)!;
    if (table === 'user_access' && failures.missingAccess)
      return json({ code: '42P01', message: 'PRIVATE schema detail' }, 404);
    if (failures.missingSchema && table !== 'user_access') return json({ code: '42703' }, 400);
    const contentRefs = new Map<string, MockRow>();
    for (const l of lessons.values()) {
      const doc = l.content as { blocks?: {type: string; data: {media_id?: string}}[] } | undefined;
      for (const b of doc?.blocks ?? []) if (b.type === 'image' && b.data.media_id)
        contentRefs.set(`${l.id}:${b.data.media_id}`, { lesson_id: l.id, media_id: b.data.media_id });
    }
    const data =
      table === 'lessons'
        ? lessons
        : table === 'media_assets'
          ? media
          : table === 'user_access'
            ? access
            : table === 'lesson_content_media' ? contentRefs
            : undefined;
    if (!data) throw new Error(`Unexpected mock table ${table}`);
    const visible = (row: MockRow) =>
      service ||
      (table === 'user_access'
        ? row.user_id === userId
        : admin ||
          (active &&
            (table === 'lesson_content_media' ? lessons.get(String(row.lesson_id))?.status === 'published' : table === 'lessons'
              ? row.status === 'published'
              : [...lessons.values()].some((lesson) => lesson.status === 'published' && (lesson.cover_media_id === row.id ||
                (lesson.content as {blocks?:{type:string;data:{media_id?:string}}[]}|undefined)?.blocks?.some(b => b.type==='image' && b.data.media_id === row.id))))));
    const matches = (row: MockRow) =>
      [...url.searchParams].every(([field, condition]) => {
        if (['select', 'order', 'limit', 'offset'].includes(field)) return true;
        if (condition === 'is.null') return row[field] == null;
        if (condition.startsWith('eq.')) return (typeof row[field] === 'object' ? JSON.stringify(row[field]) : String(row[field])) === condition.slice(3);
        if (condition.startsWith('ilike.')) {
          const term = condition
            .slice(6)
            .replace(/^%|%$/g, '')
            .replace(/\\([%_\\])/g, '$1');
          return String(row[field]).toLocaleLowerCase().includes(term.toLocaleLowerCase());
        }
        throw new Error(`Unexpected mock filter ${condition}`);
      });
    let rows = [...data.values()].filter((row) => visible(row) && matches(row));
    if (method === 'POST') {
      if (!service) return json({ code: '42501' }, 403);
      if (table === 'media_assets' && failures.metadataInsert)
        return json(
          { code: failures.metadataInsert },
          failures.metadataInsert === '42501' ? 403 : 400,
        );
      const row = {
        ...(table === 'lessons' ? { ...base, status: 'draft', cover_media_id: null } : {}),
        ...(body as MockRow),
        id: (body as MockRow).id ?? randomUUID(),
        created_at: new Date().toISOString(),
      };
      if (row.cover_media_id && !media.has(String(row.cover_media_id)))
        return json({ code: '23503' }, 409);
      data.set(String(row.id), row);
      rows = [row];
      if (table === 'media_assets' && failures.metadataCommitUncertain)
        return json({ code: '08006' }, 400);
    } else if (method === 'PATCH') {
      if (!service) return json({ code: '42501' }, 403);
      if ((body as MockRow).cover_media_id && !media.has(String((body as MockRow).cover_media_id)))
        return json({ code: '23503' }, 409);
      rows = rows.map((row) => ({ ...row, ...(body as MockRow) }));
      rows.forEach((row) => data.set(String(row.id), row));
    } else if (method === 'DELETE') {
      if (!service) return json({ code: '42501' }, 403);
      if (
        table === 'media_assets' &&
        rows.some((row) => [...lessons.values()].some((lesson) => lesson.cover_media_id === row.id ||
          (lesson.content as {blocks?:{type:string;data:{media_id?:string}}[]}|undefined)?.blocks?.some(b => b.type==='image' && b.data.media_id === row.id)))
      )
        return json({ code: '23503' }, 409);
      rows.forEach((row) => data.delete(String(row.id)));
    }
    const total = rows.length;
    const offset = Number(url.searchParams.get('offset') ?? 0);
    const limit = Number(url.searchParams.get('limit') ?? rows.length);
    rows = rows.slice(offset, offset + limit);
    const select = url.searchParams.get('select');
    if (select)
      rows = rows.map((row) =>
        Object.fromEntries(select.split(',').map((field) => [field, row[field] ?? null])),
      );
    if (method === 'HEAD')
      return new Response(null, { headers: { 'Content-Range': `0-0/${total}` } });
    if (headers.get('Accept')?.includes('vnd.pgrst.object')) {
      if (rows.length === 1) return json(rows[0]);
      if (rows.length === 0) return json([]);
      return json({ code: 'PGRST116' }, 406);
    }
    return json(rows, 200, total);
  };
  return {
    config,
    clients: new SupabaseClientFactory(config, transport),
    transport,
    lessons,
    media,
    objects,
    access,
    failures,
    calls,
    lessonId,
    draftId,
    mediaId,
    draftMediaId,
    png,
  };
}
