# Guitar Learning Admin

Ứng dụng quản trị web xây dựng bằng **React 19 + TypeScript + Vite**. Sử dụng **Supabase Auth SDK** để đăng nhập/làm mới phiên và gọi **Express Backend REST API** cho toàn bộ nghiệp vụ quản trị.

---

## Tính năng chính

- **Dashboard:** Thống kê tổng quan bài học (tổng số, draft, published, archived) và danh sách bài học mới nhất.
- **Quản lý bài học:** Tìm kiếm, lọc trạng thái, phân trang, tạo/chỉnh sửa bài học, xuất bản, lưu trữ (`archive`) và khôi phục (`restore`).
- **Quản lý bài hát:** Tự động sinh `slug` theo tên bài hát (vẫn cho phép chỉnh sửa thủ công), preview hợp âm theo tone/capo, cảnh báo validate trường nhập liệu rõ ràng.
- **Quản lý hợp âm & hàng chờ duyệt:** Chỉnh sửa thế bấm trên cần đàn trực quan, tạo thế bấm thay thế, duyệt nhanh và xuất bản trực tiếp lên app Flutter.
- **Media Library:** Upload và quản lý ảnh bài học qua bucket private `lesson-images` (hỗ trợ JPEG/PNG/WebP tối đa **10 MiB**).

---

## Yêu cầu & Cấu hình môi trường

- **Node.js 24 LTS** và `npm`.
- Sao chép `admin/.env.example` thành `admin/.env`:

```powershell
cd admin
npm ci
Copy-Item .env.example .env
```

| Biến | Mô tả |
| --- | --- |
| `VITE_API_BASE_URL` | Origin của Backend API (ví dụ `http://localhost:3000` hoặc `https://api.example.com`, **không** kèm `/api/v1`) |
| `VITE_SUPABASE_URL` | URL dự án Supabase |
| `VITE_SUPABASE_PUBLIC_KEY` | Publishable key hoặc legacy anon key |

> **Bảo mật:** Không đặt `service_role` / `SUPABASE_ADMIN_KEY` vào frontend. Tài khoản Admin được xác thực qua Supabase Auth và kiểm tra quyền (`role = admin`, `status = active`) ở Backend trên mọi request.

---

## Lệnh Development, Kiểm thử & Deploy

```powershell
npm run dev       # Chạy Vite dev server tại http://127.0.0.1:5173 (--strictPort)
npm test          # Chạy test (Vitest + React Testing Library)
npm run typecheck # Kiểm tra kiểu TypeScript
npm run build     # Typecheck + build production vào dist/
npm run check     # Chạy toàn bộ test + typecheck + build
npm run preview   # Xem trước bản build production tại http://127.0.0.1
```

### Lưu ý khi Deploy Production

1. Đặt `VITE_API_BASE_URL` sang domain HTTPS của Backend và bổ sung domain Admin vào biến `CORS_ORIGINS` của Backend.
2. Chạy `npm run check` và deploy thư mục `admin/dist/` lên static hosting (Vercel, Netlify, Cloudflare Pages, Nginx...).
3. Ứng dụng sử dụng `HashRouter` nên hoạt động trực tiếp trên mọi static host mà không cần cấu hình rewrite URL phức tạp.
