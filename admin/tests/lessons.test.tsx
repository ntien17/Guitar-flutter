// Component/HTTP boundary tests with intercepted requests, not live Supabase.
import { it, expect, vi } from 'vitest';
import { fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { AdminApp } from '../src/App';
import { imageFileError } from '../src/lib/media-limits';
import { AuthProvider } from '../src/auth/AuthProvider';
import { AdminApi, ApiError, errorMessage } from '../src/lib/api';
import { lessonPayload } from '../src/lib/lesson-validation';
import { imageLimit } from '../src/lib/media-limits';
import type { AuthPort } from '../src/lib/auth';
import type { Lesson, LessonWrite } from '../src/types';

const id = '55555555-5555-4555-8555-555555555555';
const uid = '11111111-1111-4111-8111-111111111111';
const row: Lesson = { id, title: 'Hợp âm C', topic: 'Hợp âm', level: 'basic', duration_minutes: 15, order_index: 0, description: 'Học hợp âm', content_markdown: '## Bước 1\nBấm dây thật chậm.', cover_media_id: null, status: 'draft', created_at: '2026-11-14T00:00:00Z', is_locked_by_default: false };
const viewer = { id: uid, email: 'admin@example.invalid', role: 'admin', roleSource: 'trusted_server', accountStatus: 'active', adminEnabled: true };
const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { 'Content-Type': 'application/json' } });
function fixture(path = '/lessons', rows = [structuredClone(row)]) {
  const calls: { path: string; method: string; body: Record<string, unknown> | null }[] = [];
  const transport = vi.fn<typeof fetch>(async (input, init) => {
    const url = new URL(String(input));
    const method = init?.method ?? 'GET';
    const body = init?.body ? JSON.parse(String(init.body)) as Record<string, unknown> : null;
    calls.push({ path: url.pathname + url.search, method, body });
    expect(new Headers(init?.headers).get('Authorization')).toBe('Bearer test-session');
    if (url.pathname.endsWith('/auth/me')) return json({ data: viewer });
    if (url.pathname.endsWith('/dashboard')) return json({ data: { lessons: { draft: 2, published: 3, archived: 1 }, writes_enabled: true } });
    if (url.pathname.endsWith('/media')) return json({ data: [], meta: { total: 0, page: 1, page_size: 50 } });
    const base = '/api/v1/admin/lessons';
    if (url.pathname === base && method === 'GET') {
      let found = rows.filter(lesson => lesson.title.includes(url.searchParams.get('q') ?? ''));
      const status = url.searchParams.get('status');
      if (status) found = found.filter(lesson => lesson.status === status);
      if (url.searchParams.get('sort') === 'newest') found.sort((a, b) => (b.created_at ?? '').localeCompare(a.created_at ?? '') || a.id.localeCompare(b.id));
      const page = Number(url.searchParams.get('page') ?? 1), size = Number(url.searchParams.get('page_size') ?? 12);
      return json({ data: found.slice((page - 1) * size, page * size), meta: { total: found.length, page, page_size: size } });
    }
    if (url.pathname === base && method === 'POST') { const created = { ...row, ...body, status: 'draft' } as Lesson; rows.push(created); return json({ data: created }, 201); }
    const item = rows.find(lesson => lesson.id === url.pathname.split('/')[5]);
    if (item) {
      if (method === 'PATCH') Object.assign(item, body);
      if (method === 'POST') item.status = url.pathname.endsWith('/publish') ? 'published' : url.pathname.endsWith('/archive') ? 'archived' : 'draft';
      return json({ data: item });
    }
    throw new Error(`Unexpected test route ${url.pathname}`);
  });
  const auth: AuthPort = { async getSession() { return { access_token: 'test-session', user_id: uid }; }, subscribe() { return () => {}; }, async signIn() {}, async signOut() {} };
  function open(fetcher: typeof fetch = transport) {
    vi.stubGlobal('fetch', fetcher); window.location.hash = `#${path}`;
    return render(<AuthProvider port={auth} base="https://api.example.invalid"><AdminApp /></AuthProvider>);
  }
  return { open, transport, calls, rows };
}

it('Dashboard renders API KPIs and newest lessons across summary pages', async () => {
  const rows = Array.from({ length: 51 }, (_, i) => ({ ...row, id: String(i), title: `Bài ${i}`, created_at: i === 50 ? '2026-11-15T00:00:00Z' : '2026-01-01T00:00:00Z' }));
  const f = fixture('/', rows); f.open();
  await screen.findByText('Tổng số bài học');
  expect(screen.getByText('6', { selector: 'strong' })).toBeInTheDocument();
  const newest = await screen.findByRole('link', { name: 'Bài 50' });
  expect(newest.closest('ul')?.firstElementChild).toContainElement(newest);
  expect(f.calls.filter(call => call.path.startsWith('/api/v1/admin/lessons?')).map(call => call.path)).toEqual(['/api/v1/admin/lessons?sort=newest&page_size=5']);
});

it('Lesson table searches, filters and paginates with the Backend query contract', async () => {
  const rows = Array.from({ length: 13 }, (_, i) => ({ ...row, id: String(i), title: `Bài ${i}`, status: i === 12 ? 'published' as const : 'draft' as const }));
  const f = fixture('/lessons', rows); f.open(); const user = userEvent.setup();
  await screen.findByRole('link', { name: 'Bài 0' });
  await user.click(screen.getByRole('button', { name: 'Sau' }));
  await screen.findByRole('link', { name: 'Bài 12' });
  await user.selectOptions(screen.getByLabelText('Trạng thái'), 'published');
  await waitFor(() => expect(screen.getByText(/Trang 1/)).toBeInTheDocument());
  await user.type(screen.getByLabelText('Tìm theo tiêu đề'), 'không có');
  await screen.findByRole('heading', { name: 'Chưa có bài học phù hợp' });
  expect(f.calls.some(call => call.path.includes('status=published'))).toBe(true);
  expect(f.calls.some(call => call.path.includes('page=2&'))).toBe(true);
});

it('State actions confirm, cancel, publish, archive and restore using POST only', async () => {
  const f = fixture(); f.open(); const user = userEvent.setup();
  const publish = await screen.findByRole('button', { name: 'Xuất bản' });
  await waitFor(() => expect(publish).toBeEnabled());
  await user.click(publish);
  const dialog = await screen.findByRole('dialog');
  expect(within(dialog).getByRole('button', { name: 'Hủy' })).toHaveFocus();
  await user.keyboard('{Escape}');
  expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  expect(publish).toHaveFocus();
  expect(f.calls.some(call => call.method === 'POST')).toBe(false);
  for (const [label, action] of [['Xuất bản', 'publish'], ['Lưu trữ', 'archive'], ['Khôi phục bản nháp', 'restore']]) {
    const button = await screen.findByRole('button', { name: label });
    await waitFor(() => expect(button).toBeEnabled());
    await user.click(button);
    await user.click(within(await screen.findByRole('dialog')).getByRole('button', { name: 'Xác nhận' }));
    await waitFor(() => expect(screen.queryByRole('dialog')).not.toBeInTheDocument());
    expect(f.calls.some(call => call.path.endsWith(`/${action}`) && call.method === 'POST' && call.body === null)).toBe(true);
  }
  expect(f.rows[0]?.status).toBe('draft');
  expect(f.calls.some(call => call.method === 'DELETE')).toBe(false);
});

it('Detail uses the Admin endpoint and shows raw lesson preview plus edit navigation', async () => {
  const f = fixture(`/lessons/${id}/view`); f.open();
  await screen.findByRole('heading', { name: 'Hợp âm C', level: 1 });
  expect(screen.getByRole('link', { name: 'Chỉnh sửa' })).toHaveAttribute('href', `#/lessons/${id}`);
  expect(screen.getByText('Bấm dây thật chậm.')).toBeInTheDocument();
  expect(f.calls.some(call => call.path === `/api/v1/admin/lessons/${id}`)).toBe(true);
});

it('Editing a published lesson sends only allowlisted columns and keeps its status', async () => {
  const f = fixture(`/lessons/${id}`, [{ ...row, status: 'published' }]); f.open();
  const title = await screen.findByLabelText('Tiêu đề'); const user = userEvent.setup();
  await waitFor(() => expect(title).toBeEnabled());
  await user.clear(title); await user.type(title, 'Tên đã sửa');
  await user.click(screen.getByRole('button', { name: 'Lưu thay đổi' }));
  await waitFor(() => expect(f.calls.some(call => call.method === 'PATCH')).toBe(true));
  const payload = f.calls.find(call => call.method === 'PATCH')!.body!;
  expect(payload.title).toBe('Tên đã sửa');
  expect(Object.keys(payload).sort()).toEqual(['title', 'topic', 'level', 'duration_minutes', 'order_index', 'description', 'content_markdown', 'cover_media_id'].sort());
  expect(f.rows[0]?.status).toBe('published');
});

it('Unsaved editor blocks navigation and tab close; cancel preserves fields and discard sends no write', async () => {
  const f = fixture(`/lessons/${id}`); f.open(); const user = userEvent.setup();
  const title = await screen.findByLabelText('Tiêu đề');
  await waitFor(() => expect(title).toBeEnabled());
  await user.type(title, ' chưa lưu');
  const closing = new Event('beforeunload', { cancelable: true });
  window.dispatchEvent(closing); expect(closing.defaultPrevented).toBe(true);
  await user.click(screen.getByRole('link', { name: 'Thư viện ảnh' }));
  await screen.findByRole('dialog', { name: 'Rời trang khi chưa lưu?' });
  await user.click(screen.getByRole('button', { name: 'Hủy' }));
  expect(title).toHaveValue('Hợp âm C chưa lưu');
  await user.click(screen.getByRole('link', { name: 'Thư viện ảnh' }));
  await user.click(within(await screen.findByRole('dialog')).getByRole('button', { name: 'Xác nhận' }));
  await screen.findByRole('heading', { name: 'Thư viện ảnh' });
  expect(f.calls.every(call => call.method === 'GET')).toBe(true);
});

it('Browser Back is blocked for dirty content and cancel keeps the editor', async () => {
  const f = fixture(); f.open(); const user = userEvent.setup();
  await user.click(await screen.findByRole('link', { name: 'Chỉnh sửa' }));
  const title = await screen.findByLabelText('Tiêu đề');
  await waitFor(() => expect(title).toBeEnabled());
  await user.type(title, ' chưa lưu');
  window.history.back();
  await screen.findByRole('dialog', { name: 'Rời trang khi chưa lưu?' });
  await user.click(screen.getByRole('button', { name: 'Hủy' }));
  expect(screen.getByLabelText('Tiêu đề')).toHaveValue('Hợp âm C chưa lưu');
});

it('Failed save keeps edited fields and simultaneous submits send one PATCH', async () => {
  const f = fixture(`/lessons/${id}`); let count = 0;
  let finish!: (response: Response) => void;
  const pending = new Promise<Response>(resolve => { finish = resolve; });
  f.open((url, init) => {
    if (init?.method === 'PATCH') { count++; return pending; }
    return f.transport(url, init);
  });
  const title = await screen.findByLabelText('Tiêu đề'); const user = userEvent.setup();
  await waitFor(() => expect(title).toBeEnabled()); await user.type(title, ' giữ lại');
  const form = screen.getByRole('button', { name: 'Lưu thay đổi' }).closest('form')!;
  fireEvent.submit(form); fireEvent.submit(form);
  await waitFor(() => expect(count).toBe(1));
  finish(json({ error: { code: 'STAGE3_DISABLED' } }, 503));
  await waitFor(() => expect(screen.getByRole('button', { name: 'Lưu thay đổi' })).toBeEnabled());
  expect(title).toHaveValue('Hợp âm C giữ lại');
  expect(screen.queryByText('Đã lưu bài học.')).not.toBeInTheDocument();
});

it('Editor can select media beyond the first page without resetting unsaved title', async () => {
  const f = fixture(`/lessons/${id}`);
  const images = Array.from({ length: 51 }, (_, i) => ({ id: `88888888-8888-4888-8888-${String(i).padStart(12, '0')}`, file_name: `Ảnh ${i}`, mime_type: 'image/png', size_bytes: 100 }));
  f.open((url, init) => {
    const target = new URL(String(url));
    if (target.pathname === '/api/v1/admin/media') {
      const page = Number(target.searchParams.get('page') ?? 1);
      return Promise.resolve(json({ data: images.slice((page-1)*50, page*50), meta: { total: 51, page, page_size: 50 } }));
    }
    return f.transport(url, init);
  });
  const title = await screen.findByLabelText('Tiêu đề'); const user = userEvent.setup();
  await waitFor(() => expect(title).toBeEnabled()); await user.type(title, ' giữ lại');
  await user.click(await screen.findByRole('button', { name: 'Tải thêm ảnh (50/51)' }));
  await screen.findByRole('option', { name: 'Ảnh 50' });
  expect(title).toHaveValue('Hợp âm C giữ lại');
});

it('Media client accepts supported images through 10 MiB and rejects oversize/unsupported/empty files', () => {
  for (const type of ['image/jpeg', 'image/png', 'image/webp']) expect(imageFileError({ type, size: imageLimit })).toBeNull();
  expect(imageFileError({ type: 'image/png', size: imageLimit + 1 })).toBe('IMAGE_TOO_LARGE');
  expect(imageFileError({ type: 'application/pdf', size: 100 })).toBe('UNSUPPORTED_IMAGE_TYPE');
  expect(imageFileError({ type: 'image/png', size: 0 })).toBe('INVALID_IMAGE');
});

it('Media deletion keeps confirmation open when Backend protects an in-use image', async () => {
  const f = fixture('/media');
  f.open((url, init) => {
    const path = new URL(String(url)).pathname;
    if (init?.method === 'DELETE') return Promise.resolve(json({ error: { code: 'MEDIA_IN_USE' } }, 409));
    if (path === '/api/v1/admin/media') return Promise.resolve(json({ data: [{ id, file_name: 'protected.png', mime_type: 'image/png', size_bytes: 100 }], meta: { total: 1, page: 1, page_size: 12 } }));
    if (path.endsWith('/content')) return Promise.resolve(json({ error: { code: 'MEDIA_NOT_FOUND' } }, 404));
    return f.transport(url, init);
  });
  const user = userEvent.setup();
  const remove = await screen.findByRole('button', { name: 'Xóa nếu chưa dùng' });
  await waitFor(() => expect(remove).toBeEnabled()); await user.click(remove);
  await user.click(within(await screen.findByRole('dialog')).getByRole('button', { name: 'Xác nhận' }));
  await waitFor(() => expect(within(screen.getByRole('dialog')).getByText(/Ảnh đang được bài học sử dụng/)).toBeInTheDocument());
  expect(screen.getByText('protected.png', { selector: 'strong' })).toBeInTheDocument();
});

it.each([
  [401, 'INVALID_TOKEN', 'Phiên đăng nhập đã hết hạn'],
  [403, 'ACCOUNT_BLOCKED', 'Tài khoản đã bị khóa'],
  [409, 'DATA_CONFLICT', 'Dữ liệu vừa thay đổi'],
  [503, 'STAGE3_DISABLED', 'Chức năng đang chờ phê duyệt Development'],
])('Action handles HTTP %s safely and retains the confirmation for recovery', async (status, code, message) => {
  const f = fixture();
  f.open(async (url, init) => init?.method === 'POST'
    ? json({ error: { code, message: 'PRIVATE raw error' }, requestId: 'test-request' }, status)
    : f.transport(url, init));
  const user = userEvent.setup(); const button = await screen.findByRole('button', { name: 'Xuất bản' });
  await waitFor(() => expect(button).toBeEnabled()); await user.click(button);
  await user.click(within(await screen.findByRole('dialog')).getByRole('button', { name: 'Xác nhận' }));
  await waitFor(() => expect(within(screen.getByRole('dialog')).getByText(new RegExp(message))).toBeInTheDocument());
  expect(screen.queryByText(/PRIVATE/)).not.toBeInTheDocument();
  expect(f.rows[0]?.status).toBe('draft');
});

it('Client validation rejects whitespace/invalid numbers and strips non-allowlisted values', () => {
  const valid: LessonWrite = { ...row, content_markdown: row.content_markdown! };
  expect(lessonPayload(valid)).not.toHaveProperty('status');
  expect(lessonPayload(valid)).not.toHaveProperty('id');
  expect(() => lessonPayload({ ...valid, title: '  ' })).toThrow(ApiError);
  expect(() => lessonPayload({ ...valid, duration_minutes: 1.5 })).toThrow(ApiError);
  expect(() => lessonPayload({ ...valid, order_index: -1 })).toThrow(ApiError);
});

it('AdminApi retains validation field paths and requestId without using server raw messages', async () => {
  const api = new AdminApi('https://api.example.invalid', () => 'token', async () => json({ error: { code: 'VALIDATION_ERROR', message: 'PRIVATE', fields: [{ path: 'body.title', code: 'too_small' }] }, requestId: 'validation-id' }, 422));
  const error = await api.request('/api/v1/admin/lessons').catch(value => value) as ApiError;
  expect(error.fields).toEqual([{ path: 'body.title', code: 'too_small' }]);
  expect(error.requestId).toBe('validation-id');
  expect(errorMessage(error)).not.toContain('PRIVATE');
});

it('AdminApi invokes fetch without binding its instance as the native fetch receiver', async () => {
  const transport = function (this: unknown): Promise<Response> {
    expect(this).toBeUndefined();
    return Promise.resolve(json({ data: [] }));
  } as typeof fetch;
  const api = new AdminApi('https://api.example.invalid', () => 'token', transport);
  await expect(api.request('/api/v1/admin/lessons')).resolves.toEqual({ data: [] });
});

it('Image readers accept 6 MiB and reject more than 10 MiB, with distinct missing-bucket messaging', async () => {
  expect(imageLimit).toBe(10485760);
  const api = (size: number) => new AdminApi('https://api.example.invalid', () => 'token', async () => new Response(new Uint8Array(size), { headers: { 'Content-Type': 'image/png' } }));
  expect((await api(6 * 1024 * 1024).image(id)).size).toBe(6 * 1024 * 1024);
  await expect(api(imageLimit + 1).image(id)).rejects.toMatchObject({ code: 'INVALID_IMAGE' });
  expect(errorMessage(new ApiError('IMAGE_TOO_LARGE'))).toContain('10 MiB');
  expect(errorMessage(new ApiError('MEDIA_BUCKET_NOT_FOUND'))).toContain('Chưa có bucket');
});

it('Private cover displays permission errors and retries safely through the JWT API', async () => {
  const OriginalURL = URL;
  const revoke = vi.fn();
  vi.stubGlobal('URL', class extends OriginalURL {
    static createObjectURL() { return 'blob:test-private-cover'; }
    static revokeObjectURL = revoke;
  });
  const f = fixture(`/lessons/${id}/view`, [{ ...row, cover_media_id: '77777777-7777-4777-8777-777777777777' }]);
  let attempts = 0;
  f.open(async (url, init) => {
    if (String(url).includes('/media/') && String(url).endsWith('/content')) {
      attempts++;
      return attempts === 1 ? json({ error: { code: 'MEDIA_ACCESS_DENIED' } }, 403)
        : new Response(new Uint8Array([1, 2, 3]), { headers: { 'Content-Type': 'image/png' } });
    }
    return f.transport(url, init);
  });
  await screen.findByText(/Chưa có quyền đọc\/ghi ảnh private/);
  await userEvent.setup().click(screen.getByRole('button', { name: 'Thử tải lại ảnh' }));
  expect(await screen.findByAltText('Ảnh minh họa bài học')).toHaveAttribute('src', 'blob:test-private-cover');
  expect(attempts).toBe(2);
});
