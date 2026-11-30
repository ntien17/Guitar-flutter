# Guitar Learning Backend

REST API xây dựng bằng **Express 5 + TypeScript + Zod + Sharp + Supabase JS**, phục vụ cho cả **Flutter App** và **React Admin**.

---

## Yêu cầu & Chạy cục bộ

- **Node.js 24 LTS** và `npm`.

```powershell
cd backend
npm ci
Copy-Item .env.example .env
# Điền cấu hình Supabase vào backend/.env
npm run dev
```

---

## Biến môi trường (`backend/.env`)

| Biến | Mặc định / Mô tả |
| --- | --- |
| `NODE_ENV` | `development`, `test` hoặc `production` |
| `HOST`, `PORT` | Mặc định `127.0.0.1:3000` (dùng `0.0.0.0` khi deploy container/truy cập LAN) |
| `CORS_ORIGINS` | Danh sách origin hợp lệ phân tách bởi dấu phẩy (ví dụ `http://localhost:5173,http://localhost:8080`) |
| `SUPABASE_URL` | URL dự án Supabase (bắt buộc HTTPS ở production) |
| `SUPABASE_PUBLIC_KEY` | Publishable key hoặc legacy anon key |
| `SUPABASE_ADMIN_KEY` | Secret key hoặc legacy `service_role` key (chỉ dùng phía server cho thao tác Admin) |
| `SUPABASE_TIMEOUT_MS` | Timeout gọi Supabase, mặc định `5000` ms |
| `ACCESS_SOURCE` | Mặc định `user_access` (kiểm tra `role`/`status` tài khoản) |
| `STAGE3_READ_ENABLED` | Bật/tắt API đọc Lessons/Media (`true`/`false`) |
| `STAGE3_WRITE_ENABLED` | Bật/tắt API ghi Lessons/Media (`true`/`false`) |
| `STAGE3_SCHEMA_APPROVED` | Xác nhận schema Stage 3 đã sẵn sàng (`true`/`false`) |
| `MVP_SCHEMA_APPROVED` | Xác nhận schema MVP (bài hát, hợp âm, luyện tập...) đã sẵn sàng (`true`/`false`) |

> **Bảo mật:** Không commit `backend/.env` lên Git và không chia sẻ `SUPABASE_ADMIN_KEY` ra client.

---

## Cấu trúc mã nguồn

```text
src/
  config/env.ts      Nạp và kiểm tra biến môi trường khi khởi động
  routes/            Định tuyến /health và các namespace /api/v1
  controllers/       Chuyển kết quả service thành HTTP response
  services/          Xử lý nghiệp vụ Auth, Library, Lessons, Media, Practice...
  middleware/        Xác thực JWT (supabase.auth.getUser), phân quyền Admin, validate, xử lý lỗi
  modules/           Routes & schema validation theo từng module
  lib/               Supabase client factories và ApiError
  app.ts             Khởi tạo Express app (hỗ trợ DI cho test)
  server.ts          Entrypoint lắng nghe HTTP & graceful shutdown
tests/               Unit & HTTP integration tests (Vitest/tsx)
docs/api.md          Tài liệu hợp đồng API
```

---

## Lệnh Kiểm thử & Deploy Production

```powershell
npm test          # Chạy test trong tests/*.test.ts
npm run typecheck # Kiểm tra kiểu TypeScript (tsc --noEmit)
npm run build     # Biên dịch TypeScript vào dist/
npm run check     # Chạy typecheck + test + build
npm start         # Khởi chạy server production (node dist/server.js)
```

### Lưu ý khi Deploy Production

1. Chạy `npm ci --omit=dev` (hoặc build trước bằng `npm run check`) và khởi chạy bằng `npm start` (`node dist/server.js`).
2. Đặt `NODE_ENV=production`, `HOST=0.0.0.0`, `PORT` theo nền tảng deploy (Render, Railway, Fly.io, VPS/Docker).
3. Cấu hình `CORS_ORIGINS` đúng với domain HTTPS của Admin/Flutter Web và đặt reverse proxy HTTPS phía trước.
